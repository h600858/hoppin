import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { isoToTimestamp } from "../data/codec";
import { collection, docRef } from "../data/collections";
import { type Doc, readDoc, readDocs, readQuery, readQueryTolerant } from "../data/docs";
import type { SchoolConfig, Shift } from "../generated/types";
import type { BusyPeriod, Candidate, MatchingInput, ShiftToFill } from "../matching";
import type { SchemaTypes } from "../schema/validate";

// Reads everything match() needs for one school. The engine is pure (rule 1),
// so this is where Firestore meets matching. The reads happen outside a
// transaction: the input is a snapshot, and runMatching guards the write
// (see run_matching.ts).
//
// Which shifts:     pending and offering at the school, not yet ended, and
//                   not past their deadline (those wait for escalation, step 8).
// Which wave:       one more than the highest decision for the shift.
// Which candidates: substitutes at the school, or the whole tenant when the
//                   school shares its pool (decisions/0008 leaves this to us).
//                   Inactive ones are included on purpose: the engine excludes
//                   them and the decision shows why. A substitute document
//                   that breaks the schema is left out and logged.

/** Firestore allows at most 30 values in an "in" filter. */
const IN_LIMIT = 30;

export interface LoadedRun {
  input: MatchingInput;
  /** Not part of the engine's input, but needed for the deadlines. */
  quietHours: SchoolConfig["quietHours"];
  /** Everyone who has had an offer on each shift, in any status. A new offer to one of them needs its own ID (reofferId). */
  previouslyOffered: Record<string, string[]>;
}

/** For the escalation work in step 8B. The tick and runMatchingNow use the defaults. */
export interface LoadOptions {
  /**
   * Read the given shifts whatever their status and deadline: the escalation
   * package ranks candidates for a shift past its deadline, and a manual
   * assignment checks one for an escalated shift. Needs onlyShiftIds.
   */
  anyStatus?: boolean;
  /**
   * Who the already_asked filter keeps out. everyone (default): every offer.
   * declined: only those who said no or undid a yes, so a new wave from an
   * escalation asks again those who never answered. nobody: a manual
   * assignment, where a phone call overrules it.
   */
  alreadyAsked?: "everyone" | "declined" | "nobody";
}

const SAID_NO: readonly string[] = ["declined", "undone"];

/**
 * @param onlyShiftIds  When given, only these shifts get a wave. The tick
 *   passes the shifts that are due, so a shift whose interval has not passed
 *   does not get a wave too early. runMatchingNow passes nothing: every open
 *   shift.
 */
export async function loadMatchingInput(
  db: Firestore,
  schoolId: string,
  now: string,
  onlyShiftIds?: readonly string[],
  options: LoadOptions = {},
): Promise<LoadedRun | null> {
  const school = await readDoc("school", docRef(db, "school", schoolId));
  const config = await readDoc("schoolConfig", docRef(db, "schoolConfig", schoolId));
  if (school === null || config === null) {
    throw new Error(`School ${schoolId} or its configuration is missing`);
  }
  const tenantId = school.data.tenantId;

  // 1. Shifts to fill.
  const shifts =
    options.anyStatus === true && onlyShiftIds !== undefined
      ? (await readDocs(db, "shift", onlyShiftIds.map((id) => docRef(db, "shift", id)))).filter(
          (s) => s.data.schoolId === schoolId,
        )
      : (
          await readQuery(
            "shift",
            collection(db, "shift").where("schoolId", "==", schoolId).where("status", "in", ["pending", "offering"]),
          )
        ).filter(
          (s) => isOpenForMatching(s.data, now) && (onlyShiftIds === undefined || onlyShiftIds.includes(s.id)),
        );
  if (shifts.length === 0) {
    return null;
  }
  const shiftIds = shifts.map((s) => s.id);

  // 2. Earlier waves and earlier offers on those shifts.
  const decisions = await queryIn(db, "decision", "shiftId", shiftIds);
  const offersOnShifts = await queryIn(db, "offer", "shiftId", shiftIds);

  const offersOn = (shiftId: string) => offersOnShifts.filter((o) => o.data.shiftId === shiftId);
  const keptOut = (shiftId: string): string[] => {
    switch (options.alreadyAsked ?? "everyone") {
      case "everyone":
        return unique(offersOn(shiftId).map((o) => o.data.substituteId));
      case "declined":
        return unique(offersOn(shiftId).filter((o) => SAID_NO.includes(o.data.status)).map((o) => o.data.substituteId));
      case "nobody":
        return [];
    }
  };
  const toFill: ShiftToFill[] = shifts.map((s) => ({
    id: s.id,
    shift: s.data,
    wave: 1 + Math.max(0, ...decisions.filter((d) => d.data.shiftId === s.id).map((d) => d.data.wave)),
    alreadyAskedSubstituteIds: keptOut(s.id),
  }));

  // 3. The candidate pool and their history.
  const poolQuery = school.data.sharesSubstitutePool
    ? collection(db, "substitute").where("tenantId", "==", tenantId)
    : collection(db, "substitute").where("schoolIds", "array-contains", schoolId);
  // One broken substitute document must not stop the morning for a whole
  // school. It is left out of the pool and logged, so it can be fixed.
  const pool = await readQueryTolerant("substitute", poolQuery);
  for (const error of pool.invalid) {
    logger.warn("Substitute left out of matching: invalid document", { path: error.path, errors: error.errors });
  }
  const substitutes = pool.docs;
  const stats = await readDocs(
    db,
    "substituteStats",
    substitutes.map((s) => docRef(db, "substituteStats", s.id)),
  );

  // 4. Busy time: confirmed assignments, claimed shifts not yet confirmed,
  //    and periods the substitute marked as unavailable. Only what has not
  //    ended yet can collide with a shift.
  const notEnded = isoToTimestamp(now);
  const assignments = await readQuery(
    "assignment",
    collection(db, "assignment").where("tenantId", "==", tenantId).where("endsAt", ">", notEnded),
  );
  const claimed = await readQuery(
    "shift",
    collection(db, "shift").where("tenantId", "==", tenantId).where("status", "==", "claimed"),
  );
  const unavailable = await readQuery(
    "availability",
    collection(db, "availability").where("tenantId", "==", tenantId).where("endsAt", ">", notEnded),
  );

  // 5. Unanswered offers anywhere in the tenant (the open_offer filter).
  const openOffers = await readQuery(
    "offer",
    collection(db, "offer").where("tenantId", "==", tenantId).where("status", "in", ["queued", "sent"]),
  );

  const candidates: Candidate[] = substitutes.map((s) => {
    const busy: BusyPeriod[] = [
      ...assignments
        .filter((a) => a.data.substituteId === s.id && a.data.cancelledAt === null)
        .map((a) => ({ kind: "assignment" as const, startsAt: a.data.startsAt, endsAt: a.data.endsAt })),
      ...claimed
        .filter((c) => c.data.assignedSubstituteId === s.id)
        .map((c) => ({ kind: "assignment" as const, startsAt: c.data.startsAt, endsAt: c.data.endsAt })),
      ...unavailable
        .filter((u) => u.data.substituteId === s.id && u.data.kind === "unavailable")
        .map((u) => ({ kind: "unavailable" as const, startsAt: u.data.startsAt, endsAt: u.data.endsAt })),
    ];
    return {
      id: s.id,
      substitute: s.data,
      stats: stats.find((st) => st.id === s.id)?.data ?? null,
      busy: sortBusy(busy),
      openOfferShiftIds: unique(openOffers.filter((o) => o.data.substituteId === s.id).map((o) => o.data.shiftId)),
    };
  });

  return {
    input: {
      now,
      timeZone: school.data.timeZone,
      config: {
        version: config.data.version,
        weights: config.data.weights,
        filters: config.data.filters,
        waves: config.data.waves,
      },
      shifts: toFill,
      candidates,
    },
    quietHours: config.data.quietHours,
    previouslyOffered: Object.fromEntries(shifts.map((s) => [s.id, unique(offersOn(s.id).map((o) => o.data.substituteId))])),
  };
}

/** A shift is matched while it has not ended and, once offering, until its deadline. */
export function isOpenForMatching(shift: Shift, now: string): boolean {
  if (Date.parse(shift.endsAt) <= Date.parse(now)) {
    return false;
  }
  if (shift.status === "offering" && shift.deadlineAt !== null) {
    return Date.parse(shift.deadlineAt) > Date.parse(now);
  }
  return shift.status === "pending" || shift.status === "offering";
}

async function queryIn<K extends "decision" | "offer">(
  db: Firestore,
  name: K,
  field: string,
  values: string[],
): Promise<Doc<SchemaTypes[K]>[]> {
  const result: Doc<SchemaTypes[K]>[] = [];
  for (let i = 0; i < values.length; i += IN_LIMIT) {
    const chunk = values.slice(i, i + IN_LIMIT);
    result.push(...(await readQuery(name, collection(db, name).where(field, "in", chunk))));
  }
  return result;
}

function unique(values: string[]): string[] {
  return [...new Set(values)].sort();
}

function sortBusy(busy: BusyPeriod[]): BusyPeriod[] {
  return busy.sort((a, b) => a.startsAt.localeCompare(b.startsAt) || a.kind.localeCompare(b.kind));
}
