import { setGlobalOptions } from "firebase-functions/v2";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/v2/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { onCall, onRequest } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { handleReportAbsence } from "./callables/absence_report";
import {
  handleCloseAdminTask,
  handleCreateAbsence,
  handleSetSubstituteStatus,
  handleSubstituteFigures,
  handleUpdateSchoolConfig,
  handleUpsertSubstitute,
} from "./callables/admin";
import { handleAnswerPage } from "./callables/answer_page";
import { handleClaimShift, handleDeclineOffer, handleUndoClaim } from "./callables/answers";
import { handleDeliveryReport } from "./callables/delivery_report";
import { handleAssignManually, handleResolveEscalation, handleSendNewWave } from "./callables/escalation";
import { handleHello } from "./callables/hello";
import { handleLinkAccount } from "./callables/link_account";
import { handleRegisterPushToken } from "./callables/register_push_token";
import {
  handleMarkOfferOpened,
  handleMyData,
  handleRemoveUnavailable,
  handleSetUnavailable,
  handleUpdatePreferences,
} from "./callables/substitute_self";
import { handleRunMatchingNow } from "./callables/run_matching_now";
import { handleWithdrawAbsence } from "./callables/withdraw_absence";
import { REGION, SHORT_LINK_BASE } from "./config";
import { firebaseAuthAdmin } from "./data/auth_admin";
import { decode } from "./data/codec";
import { loadClock } from "./data/dev_clock";
import { defaultDb } from "./data/firestore";
import { fcmSender, type Gateways, selectGateways } from "./dispatch/gateways";
import { buildShiftsForAbsence } from "./services/build_shifts";
import { notifyCovered, notifyOfferClosed } from "./services/dispatch";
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

/**
 * The ways out, chosen once per instance from the project and the
 * environment (dispatch/gateways.ts). In demo- projects nothing leaves: both
 * go to the log. Outside prod, SMS only reaches SMS_WHITELIST (rule 7).
 */
let gateways: Gateways | undefined;
const dispatchDeps = async () => {
  gateways ??= selectGateways(
    {
      projectId: process.env.GCLOUD_PROJECT,
      innhoppEnv: process.env.INNHOPP_ENV,
      smsWhitelist: process.env.SMS_WHITELIST,
    },
    () => fcmSender(getMessaging()),
  );
  return { ...(await deps()), gateways, linkBase: SHORT_LINK_BASE };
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

// A staff member reports their own absence (step 10A). Builds the shifts at
// once, so the answer can be the receipt.
export const reportAbsence = onCall<unknown>(async (request) =>
  handleReportAbsence(request.data, request.auth, await deps()),
);

export const withdrawAbsence = onCall<unknown>(async (request) =>
  handleWithdrawAbsence(request.data, request.auth, await deps()),
);

export const registerPushToken = onCall<unknown>(async (request) =>
  handleRegisterPushToken(request.data, request.auth, await deps()),
);

// The substitute's own actions in the app (step 9).
export const markOfferOpened = onCall<unknown>(async (request) =>
  handleMarkOfferOpened(request.data, request.auth, await deps()),
);

export const updatePreferences = onCall<unknown>(async (request) =>
  handleUpdatePreferences(request.data, request.auth, await deps()),
);

export const setUnavailable = onCall<unknown>(async (request) =>
  handleSetUnavailable(request.data, request.auth, await deps()),
);

export const removeUnavailable = onCall<unknown>(async (request) =>
  handleRemoveUnavailable(request.data, request.auth, await deps()),
);

export const myData = onCall<unknown>(async (request) => handleMyData(request.data, request.auth, await deps()));

// The admin's answers to an escalation (plan 7.7, step 8B).
export const assignManually = onCall<unknown>(async (request) =>
  handleAssignManually(request.data, request.auth, await dispatchDeps()),
);

export const sendNewWave = onCall<unknown>(async (request) =>
  handleSendNewWave(request.data, request.auth, await dispatchDeps()),
);

export const resolveEscalation = onCall<unknown>(async (request) =>
  handleResolveEscalation(request.data, request.auth, await dispatchDeps()),
);

// The rest of admin web (step 11A): rules, absences, the register and the inbox.
export const updateSchoolConfig = onCall<unknown>(async (request) =>
  handleUpdateSchoolConfig(request.data, request.auth, await deps()),
);

export const createAbsence = onCall<unknown>(async (request) =>
  handleCreateAbsence(request.data, request.auth, await deps()),
);

export const upsertSubstitute = onCall<unknown>(async (request) =>
  handleUpsertSubstitute(request.data, request.auth, await deps()),
);

export const setSubstituteStatus = onCall<unknown>(async (request) =>
  handleSetSubstituteStatus(request.data, request.auth, await deps()),
);

export const substituteFigures = onCall<unknown>(async (request) =>
  handleSubstituteFigures(request.data, request.auth, await deps()),
);

export const closeAdminTask = onCall<unknown>(async (request) =>
  handleCloseAdminTask(request.data, request.auth, await deps()),
);

// Delivery reports from the SMS provider (plan 8.4). SMS_WEBHOOK_KEY is the shared secret.
export const smsDeliveryReport = onRequest(async (req, res) => {
  const d = await dispatchDeps();
  const key = typeof req.query.key === "string" ? req.query.key : undefined;
  const response = await handleDeliveryReport(
    { method: req.method, key, body: req.body },
    { ...d, sms: d.gateways.sms, webhookKey: process.env.SMS_WEBHOOK_KEY },
  );
  res.status(response.status).send(response.body);
});

// The answer page behind the SMS link (plan 8.3). Hosting sends /s/** here.
export const answerPage = onRequest(async (req, res) => {
  const response = await handleAnswerPage({ method: req.method, path: req.path, body: req.body }, await deps());
  res.status(response.status).set(response.headers).send(response.body);
});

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

// An offer closed after it was sent: tell the substitute by push, never SMS (plan 8.1 step 5).
export const onOfferWritten = onDocumentWritten("offers/{offerId}", async (event) => {
  const { offerId } = event.params;
  const before = event.data?.before;
  const after = event.data?.after;
  await notifyOfferClosed(
    await dispatchDeps(),
    offerId,
    before?.exists ? decode("offer", before.ref.path, before.data()) : null,
    after?.exists ? decode("offer", after.ref.path, after.data()) : null,
  );
});

// A shift changed: when every lesson of the absence is covered, tell the
// person who is away, once, by push (step 10A).
export const onShiftWritten = onDocumentWritten("shifts/{shiftId}", async (event) => {
  const { shiftId } = event.params;
  const before = event.data?.before;
  const after = event.data?.after;
  await notifyCovered(
    await dispatchDeps(),
    shiftId,
    before?.exists ? decode("shift", before.ref.path, before.data()) : null,
    after?.exists ? decode("shift", after.ref.path, after.data()) : null,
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

// Once a minute: waves, confirmations, escalations and sending for every
// school (decisions/0012, 0013). In the emulator, run one with npm run tick.
export const tick = onSchedule({ schedule: "every 1 minutes", timeZone: "Europe/Oslo" }, async () => {
  await tickAll(await dispatchDeps());
});

// Every night at 02:00: tidy up. The learning job (substitute statistics) joins later.
export const nightly = onSchedule({ schedule: "0 2 * * *", timeZone: "Europe/Oslo" }, async () => {
  await cleanupCallResults(await deps());
});
