import type { Firestore } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { createDoc, readDoc, readQuery } from "../data/docs";
import { checkOutgoing } from "../dispatch/outgoing_guard";
import { planAbsenceReport } from "../domain/absence_report";
import type { Clock } from "../domain/clock";
import { reportedAbsenceId } from "../domain/ids";
import { firstDispatchAt } from "../domain/quiet_hours";
import type { Absence, Instant, ReportAbsenceRequest, ReportAbsenceResponse } from "../generated/types";
import { urgencyOf } from "../matching/urgency";
import { buildShiftsForAbsence } from "./build_shifts";

// reportAbsence: a staff member reports their own absence in the app
// (step 10A, decisions/0018). Before this the app wrote the absence straight
// into Firestore, and the rules checked it. Now the server does it, so it can
// answer with a receipt: the shifts and when the first requests go out.
//
//   1. read the staff member, the school (time zone) and its config
//   2. ask planAbsenceReport (domain/absence_report.ts) for the period, and
//      check the note with the rule 11 guard: the substitute will read it, so
//      it must not name the person or say why they are away
//   3. create the absence, with an ID made from the caller and the key, so a
//      second call with the same key finds the first absence instead of
//      making a copy
//   4. build the shifts now, so the receipt can list them. The trigger
//      onAbsenceCreated runs too, and finds them already there
//   5. answer with the shifts and the first dispatch time
//
// Who is away comes from the login, never from the request. An admin can
// also report for a staff member at her school (createAbsence, step 11A):
// then the callable checks the school, and reporter says who reported and
// carries the comment for the school.

export interface AbsenceReportDeps {
  db: Firestore;
  clock: Clock;
}

export interface StaffCaller {
  tenantId: string;
  staffId: string;
}

/** Who reported: the staff member in the app, or an admin in admin web (step 11A). */
export interface Reporter {
  /** The staffId of the one who reported. The absence ID is made from it and the key. */
  by: string;
  source: Absence["source"];
  /** For the school only. The app never sends one. */
  comment: string | null;
}

/** The staff member is missing, inactive or in another tenant. */
export class NotStaffError extends Error {
  constructor() {
    super("No active staff member for this login");
    this.name = "NotStaffError";
  }
}

/** The key was used before for a different absence. */
export class AbsenceKeyReusedError extends Error {
  constructor() {
    super("The idempotency key was used for another absence");
    this.name = "AbsenceKeyReusedError";
  }
}

/** An empty or blank note is no note. */
export function cleanNote(note: string | null): string | null {
  const trimmed = note?.trim() ?? "";
  return trimmed === "" ? null : trimmed;
}

export async function reportAbsence(
  deps: AbsenceReportDeps,
  caller: StaffCaller,
  request: ReportAbsenceRequest,
  reporter: Reporter = { by: caller.staffId, source: "staff", comment: null },
): Promise<ReportAbsenceResponse> {
  const { db, clock } = deps;
  const now = clock.now().toISOString();

  const staff = await readDoc("staff", docRef(db, "staff", caller.staffId));
  if (staff === null || !staff.data.active || staff.data.tenantId !== caller.tenantId) {
    throw new NotStaffError();
  }
  const schoolId = staff.data.schoolId;
  const [school, config] = await Promise.all([
    readDoc("school", docRef(db, "school", schoolId)),
    readDoc("schoolConfig", docRef(db, "schoolConfig", schoolId)),
  ]);
  if (school === null || config === null) {
    throw new Error(`School ${schoolId} or its configuration is missing`);
  }
  const timeZone = school.data.timeZone;

  const plan = planAbsenceReport(request, timeZone, now);
  if (!plan.ok) {
    return { ok: false, refusal: plan.refusal, absenceId: null, shiftIds: [], firstDispatchAt: null };
  }

  const note = cleanNote(request.substituteNote);
  if (note !== null && !checkOutgoing([note], { names: [staff.data.name], phrases: [] }).ok) {
    return { ok: false, refusal: "note_sensitive", absenceId: null, shiftIds: [], firstDispatchAt: null };
  }

  const absenceId = reportedAbsenceId(reporter.by, request.idempotencyKey);
  const absence: Absence = {
    tenantId: caller.tenantId,
    schoolId,
    staffId: caller.staffId,
    startsAt: plan.startsAt,
    endsAt: plan.endsAt,
    comment: cleanNote(reporter.comment),
    substituteNote: note,
    source: reporter.source,
    status: "active",
    reportedAt: now,
    reportedBy: reporter.by,
  };

  const ref = docRef(db, "absence", absenceId);
  await db.runTransaction(async (tx) => {
    const existing = await readDoc("absence", ref, tx);
    if (existing === null) {
      createDoc(tx, "absence", ref, absence);
      return;
    }
    // The same key again: the same absence, or someone reused the key.
    const same =
      existing.data.staffId === absence.staffId &&
      existing.data.startsAt === absence.startsAt &&
      existing.data.endsAt === absence.endsAt &&
      existing.data.substituteNote === absence.substituteNote &&
      existing.data.comment === absence.comment;
    if (!same) {
      throw new AbsenceKeyReusedError();
    }
  });

  await buildShiftsForAbsence(deps, absenceId);

  const shifts = await readQuery("shift", collection(db, "shift").where("absenceId", "==", absenceId));
  const open = shifts.filter((s) => s.data.status !== "withdrawn" && s.data.status !== "cancelled");
  const firstAt = open
    .map((s) =>
      firstDispatchAt(now, urgencyOf(s.data.startsAt, now, config.data.waves), config.data.quietHours, timeZone),
    )
    .reduce<Instant | null>((earliest, at) => (earliest === null || at < earliest ? at : earliest), null);

  return {
    ok: true,
    refusal: null,
    absenceId,
    shiftIds: shifts.map((s) => s.id).sort(),
    firstDispatchAt: firstAt,
  };
}
