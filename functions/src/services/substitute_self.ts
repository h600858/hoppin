import type { Firestore } from "firebase-admin/firestore";
import { Timestamp } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { createDoc, type Doc, readDoc, readDocs, readQuery, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import { whyNotAsked } from "../domain/not_asked";
import { checkPeriod, planUnavailable } from "../domain/unavailable_plan";
import type {
  MyDataResponse,
  MyDataShift,
  School,
  SetUnavailableResponse,
  Shift,
  SubstitutePreferences,
  UpdatePreferencesResponse,
} from "../generated/types";
import { DeclineRefusedError, declineOffer, type SubstituteCaller } from "./answers";
import { messageId } from "./dispatch";
import { transitionOffer } from "./transition";

// What the substitute does for herself in the app (step 9): open an offer,
// change when she wants to work, mark herself unavailable, and see what the
// system stores about her. Every write goes through here, not straight to
// Firestore from the app, so the rules can stay closed and the schemas check
// everything (decisions/0015).

export interface SelfDeps {
  db: Firestore;
  clock: Clock;
}

// ---------------------------------------------------------------------------
// markOfferOpened

/**
 * Sets openedAt on the push for the offer. That stops the SMS fallback
 * (planDispatch). Quietly does nothing for an offer that is not hers, or
 * that has no push, so the answer never tells whether an offer exists.
 */
export async function markOfferOpened(deps: SelfDeps, caller: SubstituteCaller, offerId: string): Promise<void> {
  const { db, clock } = deps;
  const ref = docRef(db, "message", messageId(offerId, "offer", "push"));
  await db.runTransaction(async (tx) => {
    const offer = await readDoc("offer", docRef(db, "offer", offerId), tx);
    const push = await readDoc("message", ref, tx);
    if (offer === null || offer.data.substituteId !== caller.substituteId || push === null || push.data.openedAt !== null) {
      return;
    }
    writeDoc(tx, "message", ref, { ...push.data, openedAt: clock.now().toISOString() });
  });
}

// ---------------------------------------------------------------------------
// updatePreferences

export async function updatePreferences(
  deps: SelfDeps,
  caller: SubstituteCaller,
  preferences: SubstitutePreferences,
): Promise<UpdatePreferencesResponse> {
  if (preferences.weekdays.length === 0) {
    return { ok: false, refusal: "no_weekdays" };
  }
  // "08:00" < "15:30" as text, since both are HH:mm.
  if (preferences.earliestStart >= preferences.latestEnd) {
    return { ok: false, refusal: "earliest_after_latest" };
  }
  const { db } = deps;
  const ref = docRef(db, "substitute", caller.substituteId);
  await db.runTransaction(async (tx) => {
    const substitute = await readDoc("substitute", ref, tx);
    if (substitute === null || substitute.data.tenantId !== caller.tenantId) {
      throw new Error("Substitute not found");
    }
    writeDoc(tx, "substitute", ref, {
      ...substitute.data,
      preferences: { ...preferences, weekdays: [...preferences.weekdays].sort() },
    });
  });
  return { ok: true, refusal: null };
}

// ---------------------------------------------------------------------------
// setUnavailable and removeUnavailable

/** One period per substitute, start and end: the same request twice lands on the same document. */
export function unavailableId(substituteId: string, startsAt: string, endsAt: string): string {
  return `${substituteId}_${Date.parse(startsAt)}_${Date.parse(endsAt)}`;
}

export async function setUnavailable(
  deps: SelfDeps,
  caller: SubstituteCaller,
  period: { startsAt: string; endsAt: string },
): Promise<SetUnavailableResponse> {
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const refusal = checkPeriod(period.startsAt, period.endsAt, now);
  if (refusal !== null) {
    return { ok: false, refusal, availabilityId: null, declinedOfferIds: [], conflictingShiftIds: [] };
  }
  const id = unavailableId(caller.substituteId, period.startsAt, period.endsAt);

  // Her open offers and the shifts she has, with their times.
  const openOffers = await readQuery(
    "offer",
    collection(db, "offer").where("substituteId", "==", caller.substituteId).where("status", "in", ["queued", "sent"]),
  );
  const accepted = await readQuery(
    "offer",
    collection(db, "offer").where("substituteId", "==", caller.substituteId).where("status", "==", "accepted"),
  );
  const assignments = (
    await readQuery("assignment", collection(db, "assignment").where("substituteId", "==", caller.substituteId))
  ).filter((a) => a.data.cancelledAt === null && Date.parse(a.data.endsAt) > Date.parse(now));
  const shifts = await shiftsById(db, [...openOffers, ...accepted].map((o) => o.data.shiftId));
  const held = [
    ...accepted
      .map((o) => shifts.get(o.data.shiftId))
      .filter((s): s is Doc<Shift> => s !== undefined && s.data.status === "claimed" && s.data.assignedSubstituteId === caller.substituteId)
      .map((s) => ({ shiftId: s.id, startsAt: s.data.startsAt, endsAt: s.data.endsAt })),
    ...assignments.map((a) => ({ shiftId: a.data.shiftId, startsAt: a.data.startsAt, endsAt: a.data.endsAt })),
  ];
  const plan = planUnavailable({
    ...period,
    openOffers: openOffers
      .filter((o) => shifts.has(o.data.shiftId))
      .map((o) => ({
        offerId: o.id,
        status: o.data.status as "queued" | "sent",
        startsAt: shifts.get(o.data.shiftId)!.data.startsAt,
        endsAt: shifts.get(o.data.shiftId)!.data.endsAt,
      })),
    heldShifts: held,
  });

  // The period itself, and the queued offers she was never asked about.
  await db.runTransaction(async (tx) => {
    const ref = docRef(db, "availability", id);
    const existing = await tx.get(ref);
    const queued = await readDocs(db, "offer", plan.withdraw.map((offerId) => docRef(db, "offer", offerId)), tx);
    if (!existing.exists) {
      createDoc(tx, "availability", ref, {
        tenantId: caller.tenantId,
        substituteId: caller.substituteId,
        kind: "unavailable",
        startsAt: period.startsAt,
        endsAt: period.endsAt,
        source: "substitute",
        createdAt: now,
      });
    }
    for (const offer of queued.filter((o) => o.data.status === "queued")) {
      transitionOffer(tx, db, offer, { to: "withdrawn" });
    }
  });

  // The sent ones, with the same rules as a no in the app.
  const declined: string[] = [];
  for (const offerId of plan.decline) {
    try {
      await declineOffer(deps, caller, { offerId, reason: "kan_ikke" });
      declined.push(offerId);
    } catch (error) {
      if (!(error instanceof DeclineRefusedError)) throw error;
    }
  }
  return { ok: true, refusal: null, availabilityId: id, declinedOfferIds: declined, conflictingShiftIds: plan.conflicts };
}

/** Only a period she set herself. One the school set stays. */
export async function removeUnavailable(deps: SelfDeps, caller: SubstituteCaller, availabilityId: string): Promise<boolean> {
  const { db } = deps;
  const ref = docRef(db, "availability", availabilityId);
  return db.runTransaction(async (tx) => {
    const period = await readDoc("availability", ref, tx);
    if (period === null || period.data.substituteId !== caller.substituteId || period.data.source !== "substitute") {
      return false;
    }
    tx.delete(ref);
    return true;
  });
}

// ---------------------------------------------------------------------------
// myData

/** How far back "why was I not asked" looks. */
const NOT_ASKED_DAYS = 30;
const LIMIT = 100;

export async function myData(deps: SelfDeps, caller: SubstituteCaller): Promise<MyDataResponse> {
  const { db, clock } = deps;
  const now = clock.now();
  const substitute = await readDoc("substitute", docRef(db, "substitute", caller.substituteId));
  if (substitute === null || substitute.data.tenantId !== caller.tenantId) {
    throw new Error("Substitute not found");
  }
  const stats = await readDoc("substituteStats", docRef(db, "substituteStats", caller.substituteId));

  const offers = await readQuery(
    "offer",
    collection(db, "offer").where("substituteId", "==", caller.substituteId).orderBy("createdAt", "desc").limit(LIMIT),
  );
  const assignments = await readQuery(
    "assignment",
    collection(db, "assignment").where("substituteId", "==", caller.substituteId).orderBy("startsAt", "desc").limit(LIMIT),
  );
  const availability = await readQuery(
    "availability",
    collection(db, "availability").where("substituteId", "==", caller.substituteId),
  );
  const messages = await readQuery(
    "message",
    collection(db, "message")
      .where("recipientKind", "==", "substitute")
      .where("recipientId", "==", caller.substituteId)
      .orderBy("createdAt", "desc")
      .limit(LIMIT),
  );
  const since = Timestamp.fromMillis(now.getTime() - NOT_ASKED_DAYS * 24 * 3600_000);
  const schoolIds = substitute.data.schoolIds.slice(0, 30);
  const decisions =
    schoolIds.length === 0
      ? []
      : await readQuery(
          "decision",
          collection(db, "decision").where("schoolId", "in", schoolIds).where("createdAt", ">=", since),
        );
  const notAsked = whyNotAsked(
    decisions.map((d) => d.data),
    caller.substituteId,
    new Set(offers.map((o) => o.data.shiftId)),
  ).slice(0, 50);

  const shifts = await shiftsById(db, [
    ...offers.map((o) => o.data.shiftId),
    ...assignments.map((a) => a.data.shiftId),
    ...notAsked.map((n) => n.shiftId),
  ]);
  const schools = new Map(
    (
      await readDocs(
        db,
        "school",
        [...new Set([...shifts.values()].map((s) => s.data.schoolId))].map((id) => docRef(db, "school", id)),
      )
    ).map((s) => [s.id, s.data]),
  );
  const view = (shiftId: string): MyDataShift | null => {
    const shift = shifts.get(shiftId);
    const school = shift && schools.get(shift.data.schoolId);
    return shift === undefined || school === undefined ? null : shiftView(shift, school);
  };

  return {
    profile: substitute.data,
    stats: stats?.data ?? null,
    offers: offers.flatMap((o) => {
      const shift = view(o.data.shiftId);
      return shift === null
        ? []
        : [
            {
              offerId: o.id,
              shift,
              wave: o.data.wave,
              status: o.data.status,
              sentAt: o.data.sentAt,
              respondedAt: o.data.respondedAt,
              reasons: o.data.reasons,
            },
          ];
    }),
    assignments: assignments.flatMap((a) => {
      const shift = view(a.data.shiftId);
      return shift === null
        ? []
        : [
            {
              assignmentId: a.id,
              shift,
              source: a.data.source,
              confirmedAt: a.data.confirmedAt,
              cancelledAt: a.data.cancelledAt,
              attended: a.data.attended,
            },
          ];
    }),
    availability: availability
      .sort((a, b) => Date.parse(b.data.startsAt) - Date.parse(a.data.startsAt))
      .map((a) => ({
        availabilityId: a.id,
        kind: a.data.kind,
        startsAt: a.data.startsAt,
        endsAt: a.data.endsAt,
        source: a.data.source,
      })),
    messages: messages.map((m) => ({
      kind: m.data.kind,
      channel: m.data.channel,
      status: m.data.status,
      title: m.data.title,
      body: m.data.body,
      createdAt: m.data.createdAt,
      deliveredAt: m.data.deliveredAt,
    })),
    notAsked: notAsked.flatMap((n) => {
      const shift = view(n.shiftId);
      return shift === null ? [] : [{ shift, why: n.why }];
    }),
  };
}

/** When, where and what. Never who is away, or why. */
function shiftView(shift: Doc<Shift>, school: School): MyDataShift {
  const distinct = <T>(values: (T | null)[]) => [...new Set(values.filter((v): v is T => v !== null))];
  return {
    shiftId: shift.id,
    schoolName: school.name,
    role: shift.data.role,
    startsAt: shift.data.startsAt,
    endsAt: shift.data.endsAt,
    classNames: distinct(shift.data.lessons.map((l) => l.className)),
    subjects: distinct(shift.data.lessons.map((l) => l.subject)),
  };
}

async function shiftsById(db: Firestore, ids: readonly string[]): Promise<Map<string, Doc<Shift>>> {
  const unique = [...new Set(ids)];
  const docs = await readDocs(db, "shift", unique.map((id) => docRef(db, "shift", id)));
  return new Map(docs.map((d) => [d.id, d]));
}
