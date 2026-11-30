import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/v2/firestore";
import { onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { handleClaimShift, handleDeclineOffer, handleUndoClaim } from "./callables/answers";
import { handleHello } from "./callables/hello";
import { handleLinkAccount } from "./callables/link_account";
import { handleRunMatchingNow } from "./callables/run_matching_now";
import { handleWithdrawAbsence } from "./callables/withdraw_absence";
import { REGION } from "./config";
import { firebaseAuthAdmin } from "./data/auth_admin";
import { loadClock } from "./data/dev_clock";
import { defaultDb } from "./data/firestore";
import { buildShiftsForAbsence } from "./services/build_shifts";
import { personFrom, syncClaims } from "./services/sync_claims";
import { cleanupCallResults, tickAll } from "./services/tick";

// Thin wrappers only. Every handler is a plain function that gets its
// dependencies (database, clock) passed in, so it is tested without the
// Functions emulator. Contract: shared/schema/callables.json.

setGlobalOptions({ region: REGION, maxInstances: 10 });

/**
 * The database and the clock for one call. The clock is read per call, so
 * time travel in the emulator (npm run clock) applies at once. In the real
 * project it is the system clock (data/dev_clock.ts).
 */
const deps = async () => {
  const db = defaultDb();
  return { db, clock: await loadClock(db, process.env.GCLOUD_PROJECT) };
};

export const hello = onCall<unknown>(async (request) =>
  handleHello(request.data, { clock: (await deps()).clock }),
);

export const claimShift = onCall<unknown>(async (request) =>
  handleClaimShift(request.data, request.auth, await deps()),
);

export const undoClaim = onCall<unknown>(async (request) =>
  handleUndoClaim(request.data, request.auth, await deps()),
);

export const declineOffer = onCall<unknown>(async (request) =>
  handleDeclineOffer(request.data, request.auth, await deps()),
);

export const linkAccount = onCall<unknown>(async (request) =>
  handleLinkAccount(request.data, request.auth, { ...(await deps()), auth: firebaseAuthAdmin() }),
);

export const runMatchingNow = onCall<unknown>(async (request) =>
  handleRunMatchingNow(request.data, request.auth, await deps()),
);

export const withdrawAbsence = onCall<unknown>(async (request) =>
  handleWithdrawAbsence(request.data, request.auth, await deps()),
);

// A new absence: build its shifts from the timetable (plan 5.2 step 2).
export const onAbsenceCreated = onDocumentCreated("absences/{absenceId}", async (event) => {
  await buildShiftsForAbsence(await deps(), event.params.absenceId);
});

// A staff member or substitute changed: keep their login's claims in step (decisions/0011).
export const onStaffWritten = onDocumentWritten("staff/{staffId}", async (event) => {
  const { staffId } = event.params;
  await syncClaims(
    firebaseAuthAdmin(),
    personFrom("staff", staffId, event.data?.before),
    personFrom("staff", staffId, event.data?.after),
  );
});

export const onSubstituteWritten = onDocumentWritten("substitutes/{substituteId}", async (event) => {
  const { substituteId } = event.params;
  await syncClaims(
    firebaseAuthAdmin(),
    personFrom("substitute", substituteId, event.data?.before),
    personFrom("substitute", substituteId, event.data?.after),
  );
});

// Once a minute: waves, confirmations and escalations for every school
// (decisions/0012). In the emulator, run one with npm run tick.
export const tick = onSchedule({ schedule: "every 1 minutes", timeZone: "Europe/Oslo" }, async () => {
  await tickAll(await deps());
});

// Every night at 02:00: tidy up. The learning job (substitute statistics) joins later.
export const nightly = onSchedule({ schedule: "0 2 * * *", timeZone: "Europe/Oslo" }, async () => {
  await cleanupCallResults(await deps());
});
