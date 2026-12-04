import type { Firestore, Transaction } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { collection, docRef } from "../data/collections";
import { createDoc, type Doc, readDoc, readDocs, readQuery, writeDoc } from "../data/docs";
import { checkOutgoing } from "../dispatch/outgoing_guard";
import { smsSegments } from "../dispatch/gsm7";
import { assignedPush, assignedSms, escalationPush, escalationSms, type OfferTextFacts } from "../dispatch/texts";
import { buildEscalation, type RankedCandidate } from "../domain/escalation_package";
import { planEscalationAlerts } from "../domain/escalation_alerts";
import { adminTaskId, decisionId, escalationId, manualAssignmentId } from "../domain/ids";
import { internalAlternatives } from "../domain/internal_alternatives";
import { ASSIGNABLE, decideManualAssignment } from "../domain/manual_assignment";
import { firstDispatchAt, maySendAt } from "../domain/quiet_hours";
import type {
  ManualAssignmentRefusal,
  AdminTask,
  AssignManuallyResponse,
  Escalation,
  EscalationResolution,
  Message,
  School,
  SchoolConfig,
  SendNewWaveResponse,
  Shift,
  Staff,
} from "../generated/types";
import { match, MatchingConfigError, schoolReason, urgencyOf } from "../matching";
import { type DispatchDeps, guardFacts, messageId, openTask, sendOnce, task } from "./dispatch";
import { loadMatchingInput } from "./load_matching_input";
import { asDevices, devicesOf } from "./push_tokens";
import { runMatching } from "./run_matching";
import { transitionOffer, transitionShift } from "./transition";

// Escalation to a person (plan 7.7, step 8B, decisions/0014).
//
//   escalateShift      the tick, at the deadline: offering -> escalated, the
//                      open offers close, and the decision package and an
//                      adminTask of kind escalation are written, all in one
//                      transaction
//   alertEscalations   the tick, every minute: push to the admins, SMS after
//                      two minutes (domain/escalation_alerts.ts)
//   assignManually     admin: a substitute she has talked to. Since step
//                      11B also before escalation, and after "solved
//                      inside the school" (decisions/0021)
//   sendNewWave        admin: a new, wider wave
//   resolveEscalation  admin: solved inside the school
//   closeEscalations   withdrawAbsence: the absence was withdrawn
//
// Every action closes the escalation and its task in the same transaction
// as the change of the shift, so the inbox never shows something done.

export type EscalationDeps = DispatchDeps;

/** The admin acting, from the callable's claims. */
export interface AdminActor {
  staffId: string;
}

/** How many candidates get a reason written. Five are shown, the rest is margin for those filtered out. */
const RANKED = 10;

// ---------------------------------------------------------------------------
// At the deadline

/** Returns the escalation ID, or null when the shift was no longer offering. */
export async function escalateShift(deps: EscalationDeps, shiftId: string): Promise<string | null> {
  const { db, clock } = deps;
  const before = await readDoc("shift", docRef(db, "shift", shiftId));
  if (before === null || before.data.status !== "offering") {
    return null;
  }
  const { schoolId } = before.data;
  const now = clock.now().toISOString();

  // Outside the transaction: the ranking, the internal alternatives and who to notify.
  const school = (await readDoc("school", docRef(db, "school", schoolId)))!;
  const decisions = await readQuery("decision", collection(db, "decision").where("shiftId", "==", shiftId));
  const lastWave = Math.max(0, ...decisions.map((d) => d.data.wave));
  const id = escalationId(decisionId(shiftId, lastWave));
  const ranked = await rankRemaining(db, schoolId, shiftId, now);
  const staff = await readQuery("staff", collection(db, "staff").where("schoolId", "==", schoolId));
  const alternatives = internalAlternatives({
    shift: before.data,
    timeZone: school.data.timeZone,
    staff,
    timetable: (await readQuery("timetableEntry", collection(db, "timetableEntry").where("schoolId", "==", schoolId))).map(
      (t) => t.data,
    ),
    awayStaffIds: await awayOn(db, schoolId, before.data),
  });
  const notified = school.data.escalationStaffIds.length > 0
    ? school.data.escalationStaffIds
    : staff.filter((s) => s.data.isSchoolAdmin && s.data.active).map((s) => s.id);

  return db.runTransaction(async (tx) => {
    const at = clock.now().toISOString();
    const shift = await readDoc("shift", docRef(db, "shift", shiftId), tx);
    if (shift === null || shift.data.status !== "offering") {
      return null;
    }
    const offers = await readQuery("offer", collection(db, "offer").where("shiftId", "==", shiftId), tx);
    const escalationRef = docRef(db, "escalation", id);
    const taskRef = docRef(db, "adminTask", adminTaskId(id, "escalation"));
    const exists = (await tx.get(escalationRef)).exists;

    transitionShift(tx, db, shift, { to: "escalated", actor: "system", actorId: null, offerId: null, cause: "deadline" }, at);
    const closed = offers.map((offer) => {
      if (offer.data.status !== "queued" && offer.data.status !== "sent") {
        return offer.data;
      }
      const to = offer.data.status === "sent" ? "expired" : "withdrawn";
      transitionOffer(tx, db, offer, { to });
      return { ...offer.data, status: to } as const;
    });

    if (!exists) {
      const { asked, suggestions } = buildEscalation({ offers: closed, ranked });
      const escalation: Escalation = {
        tenantId: shift.data.tenantId,
        schoolId,
        shiftId,
        decisionId: decisionId(shiftId, lastWave),
        notifiedStaffIds: [...new Set(notified)],
        asked,
        suggestions,
        alternatives,
        createdAt: at,
        resolvedAt: null,
        resolvedBy: null,
        resolution: null,
      };
      createDoc(tx, "escalation", escalationRef, escalation);
      createDoc(tx, "adminTask", taskRef, {
        ...task(shift.data.tenantId, schoolId, "escalation", at),
        absenceId: shift.data.absenceId,
        shiftId,
        escalationId: id,
      });
    }
    return id;
  });
}

/** The candidates the engine scores for the shift now, best first, with a reason each. Those already asked are out. */
async function rankRemaining(db: Firestore, schoolId: string, shiftId: string, now: string): Promise<RankedCandidate[]> {
  const loaded = await loadMatchingInput(db, schoolId, now, [shiftId], { anyStatus: true });
  if (loaded === null) {
    return [];
  }
  let result;
  try {
    result = match(loaded.input).shifts[0];
  } catch (error) {
    if (!(error instanceof MatchingConfigError)) throw error;
    logger.error("Escalation without suggestions: invalid configuration", { schoolId, error: error.message });
    return [];
  }
  if (result === undefined) {
    return [];
  }
  const shift = loaded.input.shifts[0]!.shift;
  return result.candidates
    .filter((c) => c.score !== null && c.components !== null)
    .slice(0, RANKED)
    .map((c) => ({
      substituteId: c.substituteId,
      score: c.score!,
      reason: schoolReason(
        loaded.input.candidates.find((x) => x.id === c.substituteId)!,
        shift,
        { excludedBy: null, components: c.components },
        loaded.input.timeZone,
      ),
    }));
}

/** Staff away on the shift's day: the person it covers, and anyone else with an absence that day. */
async function awayOn(db: Firestore, schoolId: string, shift: Shift): Promise<string[]> {
  const absences = await readQuery(
    "absence",
    collection(db, "absence").where("schoolId", "==", schoolId).where("status", "==", "active"),
  );
  return absences
    .filter(
      (a) =>
        a.data.staffId !== null &&
        Date.parse(a.data.startsAt) < Date.parse(shift.endsAt) &&
        Date.parse(shift.startsAt) < Date.parse(a.data.endsAt),
    )
    .map((a) => a.data.staffId!);
}

// ---------------------------------------------------------------------------
// Alerts

export interface AlertSummary {
  push: number;
  sms: number;
}

/** Push to the admins of every open escalation, then SMS when it is not opened (plan 7.7). */
export async function alertEscalations(
  deps: EscalationDeps,
  school: Doc<School>,
  config: Doc<SchoolConfig>,
): Promise<AlertSummary> {
  const summary: AlertSummary = { push: 0, sms: 0 };
  if (!config.data.dispatchEnabled) {
    return summary;
  }
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const open = await readQuery(
    "escalation",
    collection(db, "escalation").where("schoolId", "==", school.id).where("resolvedAt", "==", null),
  );
  for (const escalation of open) {
    const shift = await readDoc("shift", docRef(db, "shift", escalation.data.shiftId));
    if (shift === null || escalation.data.notifiedStaffIds.length === 0) {
      continue;
    }
    const staffIds = escalation.data.notifiedStaffIds;
    const staff = await readDocs(db, "staff", staffIds.map((id) => docRef(db, "staff", id)));
    const devices = await devicesOf(db, "staff", staffIds);
    const subject = (staffId: string) => `${escalation.id}_${staffId}`;
    const messages = await readDocs(
      db,
      "message",
      staffIds.flatMap((staffId) => [
        docRef(db, "message", messageId(subject(staffId), "escalation", "push")),
        docRef(db, "message", messageId(subject(staffId), "escalation", "sms")),
      ]),
    );
    const find = (staffId: string, channel: "push" | "sms") =>
      messages.find((m) => m.id === messageId(subject(staffId), "escalation", channel))?.data;

    const plan = planEscalationAlerts({
      now,
      timeZone: school.data.timeZone,
      config: config.data,
      urgency: urgencyOf(shift.data.startsAt, now, config.data.waves),
      shiftEndsAt: shift.data.endsAt,
      recipients: staff
        .filter((s) => s.data.active)
        .map((s) => {
          const push = find(s.id, "push");
          return {
            staffId: s.id,
            hasApp: (devices.get(s.id) ?? []).length > 0,
            pushSentAt: push?.createdAt ?? null,
            pushFailed: push?.status === "failed",
            pushOpened: push?.openedAt != null,
            smsSent: find(s.id, "sms") !== undefined,
          };
        }),
    });

    const facts = textFacts(school.data, shift.data);
    const counts = { asked: escalation.data.asked.length, suggestions: escalation.data.suggestions.length };
    const forbidden = await guardFacts(db, shift.data);
    const send = async (person: Doc<Staff>, channel: "push" | "sms") => {
      const push = escalationPush(facts, counts);
      const sms = escalationSms(facts, counts);
      const texts = channel === "push" ? [push.title, push.body] : [sms];
      if (!checkOutgoing(texts, forbidden).ok) {
        await blocked(db, shift, escalation.id, now);
        return false;
      }
      const message: Message = {
        ...messageBase(shift, "escalation", channel, now),
        recipientKind: "staff",
        recipientId: person.id,
        to: channel === "sms" ? person.data.phone : null,
        title: channel === "push" ? push.title : null,
        body: channel === "push" ? push.body : sms,
        segments: channel === "sms" ? smsSegments(sms) : null,
        gateway: channel === "push" ? deps.gateways.push.name : deps.gateways.sms.name,
      };
      return sendOnce(
        deps,
        { id: messageId(subject(person.id), "escalation", channel), data: message },
        asDevices(devices.get(person.id) ?? []),
      );
    };
    for (const staffId of plan.push) {
      if (await send(staff.find((s) => s.id === staffId)!, "push")) summary.push += 1;
    }
    for (const staffId of plan.sms) {
      if (await send(staff.find((s) => s.id === staffId)!, "sms")) summary.sms += 1;
    }
  }
  return summary;
}

// ---------------------------------------------------------------------------
// The admin's actions

/** The open escalation of a shift, read in the transaction. */
async function openEscalationOf(db: Firestore, tx: Transaction, shiftId: string): Promise<Doc<Escalation> | null> {
  const open = await readQuery(
    "escalation",
    collection(db, "escalation").where("shiftId", "==", shiftId).where("resolvedAt", "==", null),
    tx,
  );
  return open[0] ?? null;
}

/**
 * Closes the escalation and its task. Reads first (the task), so call it
 * before any write in the transaction, and run the returned write after.
 */
async function prepareClose(
  db: Firestore,
  tx: Transaction,
  escalation: Doc<Escalation> | null,
): Promise<(resolution: EscalationResolution, by: string, now: string) => void> {
  if (escalation === null) {
    return () => undefined;
  }
  const taskRef = docRef(db, "adminTask", adminTaskId(escalation.id, "escalation"));
  const existingTask = await readDoc("adminTask", taskRef, tx);
  return (resolution, by, now) => {
    writeDoc(tx, "escalation", docRef(db, "escalation", escalation.id), {
      ...escalation.data,
      resolution,
      resolvedAt: now,
      resolvedBy: by,
    });
    if (existingTask !== null && existingTask.data.status === "open") {
      writeDoc(tx, "adminTask", taskRef, { ...existingTask.data, status: "done", resolvedAt: now, resolvedBy: by });
    }
  };
}

export async function assignManually(
  deps: EscalationDeps,
  admin: AdminActor,
  request: { shiftId: string; substituteId: string },
): Promise<AssignManuallyResponse> {
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const shift = await readDoc("shift", docRef(db, "shift", request.shiftId));
  if (shift === null) {
    return { assigned: false, refusal: "not_open" };
  }

  // The engine, with "already asked" off: which hard filter would stop her?
  const loaded = await loadMatchingInput(db, shift.data.schoolId, now, [shift.id], {
    anyStatus: true,
    alreadyAsked: "nobody",
  });
  const candidate = loaded?.input.candidates.find((c) => c.id === request.substituteId) ?? null;
  const excludedBy =
    loaded !== null && candidate !== null
      ? (match({ ...loaded.input, candidates: [candidate] }).shifts[0]?.candidates[0]?.excludedBy ?? null)
      : null;
  const substitute = candidate?.substitute ?? (await readDoc("substitute", docRef(db, "substitute", request.substituteId)))?.data;
  const decision = decideManualAssignment({
    shiftStatus: shift.data.status,
    shiftDate: shift.data.date,
    shiftEndsAt: shift.data.endsAt,
    now,
    inPool: candidate !== null,
    policeCertificateExpiresOn: substitute?.qualifications.policeCertificate?.expiresOn ?? null,
    excludedBy,
  });
  if (!decision.ok) {
    return { assigned: false, refusal: decision.refusal };
  }

  const refusal = await db.runTransaction(async (tx): Promise<ManualAssignmentRefusal | null> => {
    const at = clock.now().toISOString();
    const current = await readDoc("shift", docRef(db, "shift", shift.id), tx);
    const escalation = await openEscalationOf(db, tx, shift.id);
    const close = await prepareClose(db, tx, escalation);
    const offers = await readQuery("offer", collection(db, "offer").where("shiftId", "==", shift.id), tx);
    // The status again, inside the transaction: a substitute may have taken
    // it since the check above.
    if (current === null) {
      return "not_open";
    }
    if (current.data.status === "claimed") {
      return "claimed";
    }
    if (!ASSIGNABLE.includes(current.data.status)) {
      return "not_open";
    }
    // Open offers close without a message: the offer is simply gone from
    // the app (decisions/0021). Sent ones are superseded, as when someone
    // else takes it; queued ones never went out.
    for (const offer of offers) {
      if (offer.data.status === "sent") {
        transitionOffer(tx, db, offer, { to: "superseded" });
      } else if (offer.data.status === "queued") {
        transitionOffer(tx, db, offer, { to: "withdrawn" });
      }
    }
    transitionShift(
      tx,
      db,
      current,
      {
        to: "manually_assigned",
        actor: "admin",
        actorId: admin.staffId,
        offerId: null,
        cause: "manual_assignment",
        set: { assignedSubstituteId: request.substituteId, assignedAt: at },
      },
      at,
    );
    createDoc(tx, "assignment", docRef(db, "assignment", manualAssignmentId(shift.id, request.substituteId)), {
      tenantId: current.data.tenantId,
      schoolId: current.data.schoolId,
      shiftId: shift.id,
      substituteId: request.substituteId,
      offerId: null,
      source: "manual",
      startsAt: current.data.startsAt,
      endsAt: current.data.endsAt,
      confirmedAt: at,
      cancelledAt: null,
      attended: null,
      feedback: null,
    });
    close("manual_assignment", admin.staffId, at);
    return null;
  });
  if (refusal !== null) {
    return { assigned: false, refusal };
  }
  await notifyAssigned(deps, shift, request.substituteId);
  return { assigned: true, refusal: null };
}

/**
 * A confirmation to the substitute the admin assigned: push when she has the
 * app, else SMS. Not with the kill switch off, and not in quiet hours: the
 * admin has talked to her already.
 */
async function notifyAssigned(deps: EscalationDeps, shiftDoc: Doc<Shift>, substituteId: string): Promise<void> {
  const { db, clock } = deps;
  const shift = shiftDoc.data;
  const now = clock.now().toISOString();
  const [school, config, substitute] = await Promise.all([
    readDoc("school", docRef(db, "school", shift.schoolId)),
    readDoc("schoolConfig", docRef(db, "schoolConfig", shift.schoolId)),
    readDoc("substitute", docRef(db, "substitute", substituteId)),
  ]);
  if (school === null || config === null || substitute === null || !config.data.dispatchEnabled) {
    return;
  }
  if (!maySendAt(now, urgencyOf(shift.startsAt, now, config.data.waves), config.data.quietHours, school.data.timeZone)) {
    return;
  }
  const devices = (await devicesOf(db, "substitute", [substituteId])).get(substituteId) ?? [];
  const channel = devices.length > 0 ? "push" : "sms";
  const facts = textFacts(school.data, shift);
  const push = assignedPush(facts);
  const sms = assignedSms(facts);
  if (!checkOutgoing(channel === "push" ? [push.title, push.body] : [sms], await guardFacts(db, shift)).ok) {
    logger.error("Assignment notice stopped by rule 11", { shiftId: shiftDoc.id });
    return;
  }
  const subject = manualAssignmentId(shiftDoc.id, substituteId);
  await sendOnce(
    deps,
    {
      id: messageId(subject, "assigned", channel),
      data: {
        ...messageBase(shiftDoc, "assigned", channel, now),
        recipientKind: "substitute",
        recipientId: substituteId,
        to: channel === "sms" ? substitute.data.phone : null,
        title: channel === "push" ? push.title : null,
        body: channel === "push" ? push.body : sms,
        segments: channel === "sms" ? smsSegments(sms) : null,
        gateway: channel === "push" ? deps.gateways.push.name : deps.gateways.sms.name,
      },
    },
    asDevices(devices),
  );
}

/** The wider wave asks twice as many as the wave table says (plan 7.7, open-questions 25). */
export const NEW_WAVE_FACTOR = 2;

export async function sendNewWave(
  deps: EscalationDeps,
  admin: AdminActor,
  request: { shiftId: string },
): Promise<SendNewWaveResponse> {
  const { db, clock } = deps;
  const shift = await readDoc("shift", docRef(db, "shift", request.shiftId));
  if (shift === null) {
    return { sent: false, offers: 0 };
  }
  const [school, config] = await Promise.all([
    readDoc("school", docRef(db, "school", shift.data.schoolId)),
    readDoc("schoolConfig", docRef(db, "schoolConfig", shift.data.schoolId)),
  ]);
  if (school === null || config === null) {
    throw new Error(`School ${shift.data.schoolId} or its configuration is missing`);
  }

  const reopened = await db.runTransaction(async (tx) => {
    const at = clock.now().toISOString();
    const current = await readDoc("shift", docRef(db, "shift", shift.id), tx);
    const close = await prepareClose(db, tx, await openEscalationOf(db, tx, shift.id));
    if (current === null || current.data.status !== "escalated" || Date.parse(current.data.endsAt) <= Date.parse(at)) {
      return false;
    }
    // A new deadline after the same rule as the first wave, from now.
    const urgency = urgencyOf(current.data.startsAt, at, config.data.waves);
    const from = firstDispatchAt(at, urgency, config.data.quietHours, school.data.timeZone);
    const deadlineAt = new Date(Date.parse(from) + config.data.waves[urgency].deadlineMinutes * 60_000).toISOString();
    transitionShift(
      tx,
      db,
      current,
      { to: "offering", actor: "admin", actorId: admin.staffId, offerId: null, cause: "new_wave", set: { deadlineAt } },
      at,
    );
    close("new_wave", admin.staffId, at);
    return true;
  });
  if (!reopened) {
    return { sent: false, offers: 0 };
  }

  // Those who said no stay out. Those who never answered may be asked again.
  const run = await runMatching(
    deps,
    shift.data.schoolId,
    { actor: "admin", actorId: admin.staffId },
    [shift.id],
    { alreadyAsked: "declined", waveSizeFactor: NEW_WAVE_FACTOR },
  );
  return { sent: true, offers: run.shifts.find((s) => s.shiftId === shift.id)?.offers ?? 0 };
}

export async function resolveEscalation(
  deps: EscalationDeps,
  admin: AdminActor,
  request: { shiftId: string; resolution: "internal_staff" | "merged_groups" | "other_internal" },
): Promise<boolean> {
  const { db, clock } = deps;
  return db.runTransaction(async (tx) => {
    const at = clock.now().toISOString();
    const shift = await readDoc("shift", docRef(db, "shift", request.shiftId), tx);
    const close = await prepareClose(db, tx, await openEscalationOf(db, tx, request.shiftId));
    if (shift === null || shift.data.status !== "escalated") {
      return false;
    }
    transitionShift(
      tx,
      db,
      shift,
      { to: "unfilled", actor: "admin", actorId: admin.staffId, offerId: null, cause: request.resolution },
      at,
    );
    close(request.resolution, admin.staffId, at);
    return true;
  });
}

/**
 * For withdrawAbsence: the open escalations of the shifts being withdrawn.
 * Reads in the transaction, so call it with the other reads. The returned
 * function writes, so call it with the other writes.
 */
export async function prepareWithdrawEscalations(
  db: Firestore,
  tx: Transaction,
  shiftIds: readonly string[],
): Promise<(by: string | null, now: string) => void> {
  const closers: ((resolution: EscalationResolution, by: string, now: string) => void)[] = [];
  for (const shiftId of shiftIds) {
    closers.push(await prepareClose(db, tx, await openEscalationOf(db, tx, shiftId)));
  }
  return (by, now) => {
    for (const close of closers) {
      close("withdrawn", by ?? "system", now);
    }
  };
}

// ---------------------------------------------------------------------------

function textFacts(school: School, shift: Shift): OfferTextFacts {
  return {
    schoolName: school.name,
    timeZone: school.timeZone,
    role: shift.role,
    startsAt: shift.startsAt,
    endsAt: shift.endsAt,
    lessons: shift.lessons,
  };
}

function messageBase(shift: Doc<Shift>, kind: Message["kind"], channel: Message["channel"], now: string) {
  return {
    tenantId: shift.data.tenantId,
    schoolId: shift.data.schoolId,
    kind,
    channel,
    offerId: null,
    shiftId: shift.id,
    providerMessageId: null,
    error: null,
    status: "pending" as const,
    createdAt: now,
    sentAt: null,
    deliveredAt: null,
    openedAt: null,
  };
}

async function blocked(db: Firestore, shift: Doc<Shift>, subjectId: string, now: string): Promise<void> {
  logger.error("Escalation alert stopped by rule 11", { escalationId: subjectId });
  const data: AdminTask = { ...task(shift.data.tenantId, shift.data.schoolId, "message_blocked", now), shiftId: shift.id };
  await openTask(db, { id: adminTaskId(subjectId, "message_blocked"), task: data });
}
