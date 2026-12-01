import type { Firestore } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { createDoc, readDoc, readDocs, readQuery } from "../data/docs";
import type { Clock } from "../domain/clock";
import { adminTaskId } from "../domain/ids";
import { type BuildResult, planShiftsForAbsence } from "../domain/shift_builder";
import { createShift } from "./transition";

// From absence to shifts (plan 5.2 step 2). Started by the trigger
// onAbsenceCreated in index.ts. Matching is not started here: until the batch
// window in step 7, an admin starts it with runMatchingNow.
//
// Everything happens in one transaction:
//   1. read the absence, the school (time zone) and the person's timetable
//   2. ask the pure builder (domain/shift_builder.ts)
//   3. create the shifts that do not exist yet, or the long_absence task
//
// Reading the absence in the transaction is what makes the race with
// withdrawAbsence safe: if the absence is withdrawn first, the builder sees
// "withdrawn" and builds nothing. If the builder is first, withdrawAbsence
// sees the shifts and withdraws them.
//
// Triggers can run more than once. The IDs are fixed, and only missing
// documents are created, so a second run changes nothing.

export interface BuildShiftsDeps {
  db: Firestore;
  clock: Clock;
}

export interface BuildShiftsSummary {
  result: BuildResult["kind"] | "missing";
  /** IDs of the shifts created by this run. Empty if they already existed. */
  created: string[];
}

export async function buildShiftsForAbsence(deps: BuildShiftsDeps, absenceId: string): Promise<BuildShiftsSummary> {
  const { db, clock } = deps;

  return db.runTransaction(async (tx) => {
    const now = clock.now().toISOString();

    const absence = await readDoc("absence", docRef(db, "absence", absenceId), tx);
    if (absence === null) {
      return { result: "missing", created: [] };
    }
    const school = await readDoc("school", docRef(db, "school", absence.data.schoolId), tx);
    if (school === null) {
      throw new Error(`School ${absence.data.schoolId} for absence ${absenceId} is missing`);
    }
    const timetable =
      absence.data.staffId === null
        ? []
        : await readQuery(
            "timetableEntry",
            collection(db, "timetableEntry")
              .where("schoolId", "==", absence.data.schoolId)
              .where("staffId", "==", absence.data.staffId),
            tx,
          );

    const plan = planShiftsForAbsence({
      absenceId,
      absence: absence.data,
      timetable,
      timeZone: school.data.timeZone,
      now,
    });

    if (plan.kind === "shifts") {
      const existing = await readDocs(db, "shift", plan.shifts.map((s) => docRef(db, "shift", s.id)), tx);
      const missing = plan.shifts.filter((s) => !existing.some((e) => e.id === s.id));
      for (const planned of missing) {
        createShift(
          tx,
          db,
          { id: planned.id, data: planned.shift },
          { actor: "system", actorId: null, cause: "absence_reported" },
          now,
        );
      }
      return { result: plan.kind, created: missing.map((s) => s.id) };
    }

    if (plan.kind === "long_absence") {
      const ref = docRef(db, "adminTask", adminTaskId(absenceId, "long_absence"));
      if ((await readDoc("adminTask", ref, tx)) === null) {
        createDoc(tx, "adminTask", ref, {
          tenantId: absence.data.tenantId,
          schoolId: absence.data.schoolId,
          kind: "long_absence",
          status: "open",
          absenceId,
          shiftId: null,
          staffId: null,
          substituteId: null,
          escalationId: null,
          createdAt: now,
          resolvedAt: null,
          resolvedBy: null,
        });
      }
    }
    return { result: plan.kind, created: [] };
  });
}
