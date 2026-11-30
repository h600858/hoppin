import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/v2/firestore";
import { onCall } from "firebase-functions/v2/https";
import { handleClaimShift, handleDeclineOffer, handleUndoClaim } from "./callables/answers";
import { handleHello } from "./callables/hello";
import { handleLinkAccount } from "./callables/link_account";
import { handleRunMatchingNow } from "./callables/run_matching_now";
import { handleWithdrawAbsence } from "./callables/withdraw_absence";
import { REGION } from "./config";
import { firebaseAuthAdmin } from "./data/auth_admin";
import { defaultDb } from "./data/firestore";
import { systemClock } from "./domain/clock";
import { buildShiftsForAbsence } from "./services/build_shifts";
import { personFrom, syncClaims } from "./services/sync_claims";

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

export const linkAccount = onCall<unknown>((request) =>
  handleLinkAccount(request.data, request.auth, { ...deps(), auth: firebaseAuthAdmin() }),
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
