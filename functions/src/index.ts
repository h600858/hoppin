import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { onCall } from "firebase-functions/v2/https";
import { handleClaimShift, handleDeclineOffer, handleUndoClaim } from "./callables/answers";
import { handleHello } from "./callables/hello";
import { handleRunMatchingNow } from "./callables/run_matching_now";
import { handleWithdrawAbsence } from "./callables/withdraw_absence";
import { REGION } from "./config";
import { defaultDb } from "./data/firestore";
import { systemClock } from "./domain/clock";
import { buildShiftsForAbsence } from "./services/build_shifts";

// Thin wrappers only. Every handler is a plain function that gets its
// dependencies (database, clock) passed in, so it is tested without the
// Functions emulator. Contract: shared/schema/callables.json.

setGlobalOptions({ region: REGION, maxInstances: 10 });

const deps = () => ({ db: defaultDb(), clock: systemClock });

export const hello = onCall<unknown>((request) =>
  handleHello(request.data, { clock: systemClock }),
);

export const claimShift = onCall<unknown>((request) =>
  handleClaimShift(request.data, request.auth, deps()),
);

export const undoClaim = onCall<unknown>((request) =>
  handleUndoClaim(request.data, request.auth, deps()),
);

export const declineOffer = onCall<unknown>((request) =>
  handleDeclineOffer(request.data, request.auth, deps()),
);

export const runMatchingNow = onCall<unknown>((request) =>
  handleRunMatchingNow(request.data, request.auth, deps()),
);

export const withdrawAbsence = onCall<unknown>((request) =>
  handleWithdrawAbsence(request.data, request.auth, deps()),
);

// A new absence: build its shifts from the timetable (plan 5.2 step 2).
export const onAbsenceCreated = onDocumentCreated("absences/{absenceId}", async (event) => {
  await buildShiftsForAbsence(deps(), event.params.absenceId);
});
