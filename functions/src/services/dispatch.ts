import { type Firestore, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { encode } from "../data/codec";
import { collection, docRef } from "../data/collections";
import { createDoc, type Doc, readDoc, readDocs, readQuery } from "../data/docs";
import { checkOutgoing } from "../dispatch/outgoing_guard";
import type { Gateways, PushDevice } from "../dispatch/gateways";
import { smsSegments } from "../dispatch/gsm7";
import { offerSms } from "../dispatch/offer_sms";
import { newShortCode } from "../dispatch/short_code";
import { coveredPush, offerClosedPush, offerPush, type OfferTextFacts } from "../dispatch/texts";
import type { Clock } from "../domain/clock";
import { closedReason } from "../domain/closed_notice";
import { isNewlyCovered } from "../domain/covered";
import { type DispatchOffer, planDispatch } from "../domain/dispatch_plan";
import { adminTaskId } from "../domain/ids";
import { localDateOf, localDayBounds } from "../domain/local_day";
import { maySendAt } from "../domain/quiet_hours";
import type {
  AdminTask,
  Channel,
  Message,
  Offer,
  PushToken,
  School,
  SchoolConfig,
  Shift,
  Substitute,
} from "../generated/types";
import { urgencyOf } from "../matching";
import { asDevices, devicesOf, removeDevices } from "./push_tokens";
import { transitionOffer } from "./transition";

// The dispatcher (step 8): offers out by push and SMS. The tick calls
// dispatchSchool after the waves, so a new wave goes out in the same minute.
//
// For each school:
//   1. read the open offers on offering shifts, the substitutes, their
//      devices, the messages already sent, and today's SMS count
//   2. ask planDispatch (domain/dispatch_plan.ts) what goes out now
//   3. per offer, in a transaction: queued -> sent, and the message documents
//      (status pending) and the short link. The message ID is
//      {offerId}_{kind}_{channel}, so a retried tick never sends twice.
//   4. after the transaction, call the gateways and store what they said
//
// A crash between 3 and 4 leaves a message pending, which is never retried:
// for SMS, one lost message is better than two, and the deadline escalates
// to a person anyway. The pending message shows exactly what happened.
//
// Before anything is written, the texts are checked against rule 11
// (outgoing_guard.ts). A text that fails is never sent, and the school gets
// a task (message_blocked).

export interface DispatchDeps {
  db: Firestore;
  clock: Clock;
  gateways: Gateways;
  /** "innhopp.no/s/", the start of every answer link. */
  linkBase: string;
}

export interface DispatchSummary {
  /** Offers sent now. */
  sent: string[];
  /** Sent offers that got the SMS fallback now. */
  fallback: string[];
  /** Offers stopped by the rule 11 check. */
  blocked: string[];
  smsCapReached: boolean;
}

/** Firestore allows at most 30 values in an "in" filter. */
const IN_LIMIT = 30;

const EMPTY: DispatchSummary = { sent: [], fallback: [], blocked: [], smsCapReached: false };

/** {subject}_{kind}_{channel}: the subject is the offer, the assignment, or {escalationId}_{staffId}. */
export function messageId(subjectId: string, kind: Message["kind"], channel: Channel): string {
  return `${subjectId}_${kind}_${channel}`;
}

/** Everything dispatch knows about one open offer. */
interface OpenOffer {
  offer: Doc<Offer>;
  shift: Doc<Shift>;
  substitute: Doc<Substitute>;
  devices: Doc<PushToken>[];
  messages: Message[];
}

export async function dispatchSchool(
  deps: DispatchDeps,
  school: Doc<School>,
  config: Doc<SchoolConfig>,
): Promise<DispatchSummary> {
  if (!config.data.dispatchEnabled) {
    return { ...EMPTY };
  }
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const { timeZone } = school.data;

  const open = await loadOpenOffers(db, school.id, now);
  const plan = planDispatch({
    now,
    timeZone,
    config: config.data,
    offers: open.map((o) => toDispatchOffer(o, now, config.data)),
    smsSentToday: await smsSentToday(db, school.id, now, timeZone),
  });

  const summary: DispatchSummary = { ...EMPTY, sent: [], fallback: [], blocked: [], smsCapReached: plan.smsCapReached };
  const byId = new Map(open.map((o) => [o.offer.id, o]));
  for (const { offerId, channels } of plan.send) {
    const result = await sendOffer(deps, school.data, byId.get(offerId)!, channels);
    if (result === "sent") summary.sent.push(offerId);
    if (result === "blocked") summary.blocked.push(offerId);
  }
  for (const offerId of plan.fallback) {
    const result = await sendFallback(deps, school.data, byId.get(offerId)!);
    if (result === "sent") summary.fallback.push(offerId);
    if (result === "blocked") summary.blocked.push(offerId);
  }
  if (plan.smsCapReached) {
    await openTask(db, {
      id: adminTaskId(`${school.id}-${localDateOf(now, timeZone)}`, "sms_cap_reached"),
      task: task(school.data.tenantId, school.id, "sms_cap_reached", now),
    });
  }
  return summary;
}

// ---------------------------------------------------------------------------
// Reading

async function loadOpenOffers(db: Firestore, schoolId: string, now: string): Promise<OpenOffer[]> {
  const offers = (
    await readQuery(
      "offer",
      collection(db, "offer").where("schoolId", "==", schoolId).where("status", "in", ["queued", "sent"]),
    )
  ).filter((o) => Date.parse(o.data.expiresAt) > Date.parse(now));
  if (offers.length === 0) {
    return [];
  }

  const shifts = await readDocs(
    db,
    "shift",
    [...new Set(offers.map((o) => o.data.shiftId))].map((id) => docRef(db, "shift", id)),
  );
  const offering = new Map(shifts.filter((s) => s.data.status === "offering").map((s) => [s.id, s]));
  const live = offers.filter((o) => offering.has(o.data.shiftId));

  const substitutes = new Map(
    (
      await readDocs(
        db,
        "substitute",
        [...new Set(live.map((o) => o.data.substituteId))].map((id) => docRef(db, "substitute", id)),
      )
    ).map((s) => [s.id, s]),
  );
  const devices = await devicesOf(db, "substitute", [...substitutes.keys()]);
  const messages = await messagesFor(db, live.map((o) => o.id));

  return live
    .filter((o) => substitutes.has(o.data.substituteId))
    .map((offer) => ({
      offer,
      shift: offering.get(offer.data.shiftId)!,
      substitute: substitutes.get(offer.data.substituteId)!,
      devices: devices.get(offer.data.substituteId) ?? [],
      messages: messages.get(offer.id) ?? [],
    }))
    .sort(byPriority);
}

/** The earliest shift first. Within a shift, the best candidate first, so a scarce SMS goes to her. */
function byPriority(a: OpenOffer, b: OpenOffer): number {
  return (
    Date.parse(a.shift.data.startsAt) - Date.parse(b.shift.data.startsAt) ||
    b.offer.data.score - a.offer.data.score ||
    (a.offer.id < b.offer.id ? -1 : a.offer.id > b.offer.id ? 1 : 0)
  );
}

async function messagesFor(db: Firestore, offerIds: readonly string[]): Promise<Map<string, Message[]>> {
  const result = new Map<string, Message[]>();
  for (let i = 0; i < offerIds.length; i += IN_LIMIT) {
    const chunk = offerIds.slice(i, i + IN_LIMIT);
    for (const { data } of await readQuery("message", collection(db, "message").where("offerId", "in", chunk))) {
      result.set(data.offerId!, [...(result.get(data.offerId!) ?? []), data]);
    }
  }
  return result;
}

/** SMS the school has sent since local midnight. Every SMS counts, also logged and blocked ones, as the cap guards against loops. */
async function smsSentToday(db: Firestore, schoolId: string, now: string, timeZone: string): Promise<number> {
  const { startsAt } = localDayBounds(localDateOf(now, timeZone), timeZone);
  const today = await collection(db, "message")
    .where("schoolId", "==", schoolId)
    .where("channel", "==", "sms")
    .where("createdAt", ">=", Timestamp.fromDate(new Date(startsAt)))
    .get();
  return today.size;
}

function toDispatchOffer(open: OpenOffer, now: string, config: SchoolConfig): DispatchOffer {
  const push = open.messages.find((m) => m.kind === "offer" && m.channel === "push");
  return {
    id: open.offer.id,
    status: open.offer.data.status as DispatchOffer["status"],
    sentAt: open.offer.data.sentAt,
    urgency: urgencyOf(open.shift.data.startsAt, now, config.waves),
    hasApp: open.devices.length > 0,
    preference: open.substitute.data.preferences.notificationChannel,
    pushSent: push !== undefined,
    pushFailed: push?.status === "failed",
    smsSent: open.messages.some((m) => m.kind === "offer" && m.channel === "sms"),
    pushOpened: push?.openedAt != null,
  };
}

// ---------------------------------------------------------------------------
// Texts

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

/**
 * What rule 11 forbids for this shift: the absent person's name, the absence
 * comment, and the note to the substitute, which is for the app only.
 */
export async function guardFacts(db: Firestore, shift: Shift): Promise<{ names: string[]; phrases: (string | null)[] }> {
  const absence = await readDoc("absence", docRef(db, "absence", shift.absenceId));
  const staff =
    absence?.data.staffId != null ? await readDoc("staff", docRef(db, "staff", absence.data.staffId)) : null;
  return {
    names: staff === null ? [] : [staff.data.name],
    phrases: [absence?.data.comment ?? null, absence?.data.substituteNote ?? null],
  };
}

/** The messages to write for an offer, or null when rule 11 stops them. */
async function composeOffer(
  deps: DispatchDeps,
  school: School,
  open: OpenOffer,
  channels: readonly Channel[],
  now: string,
): Promise<{ messages: { id: string; data: Message }[]; code: string | null } | null> {
  const facts = textFacts(school, open.shift.data);
  const code = channels.includes("sms") ? newShortCode() : null;
  const messages = channels.map((channel) => {
    const base = {
      tenantId: open.offer.data.tenantId,
      schoolId: open.offer.data.schoolId,
      kind: "offer" as const,
      channel,
      offerId: open.offer.id,
      shiftId: open.shift.id,
      recipientKind: "substitute" as const,
      recipientId: open.substitute.id,
      providerMessageId: null,
      error: null,
      status: "pending" as const,
      createdAt: now,
      sentAt: null,
      deliveredAt: null,
      openedAt: null,
    };
    if (channel === "sms") {
      const body = offerSms(facts, `${deps.linkBase}${code}`);
      const data: Message = {
        ...base,
        to: open.substitute.data.phone,
        title: null,
        body,
        segments: smsSegments(body),
        gateway: deps.gateways.sms.name,
      };
      return { id: messageId(open.offer.id, "offer", "sms"), data };
    }
    const push = offerPush(facts);
    const data: Message = { ...base, to: null, title: push.title, body: push.body, segments: null, gateway: deps.gateways.push.name };
    return { id: messageId(open.offer.id, "offer", "push"), data };
  });

  const guard = checkOutgoing(
    messages.flatMap((m) => [m.data.title ?? "", m.data.body]),
    await guardFacts(deps.db, open.shift.data),
  );
  if (!guard.ok) {
    logger.error("Outgoing message stopped by rule 11", { offerId: open.offer.id, problem: guard.problem });
    await openTask(deps.db, {
      id: adminTaskId(open.offer.id, "message_blocked"),
      task: {
        ...task(open.offer.data.tenantId, open.offer.data.schoolId, "message_blocked", now),
        shiftId: open.shift.id,
        substituteId: open.substitute.id,
      },
    });
    return null;
  }
  return { messages, code };
}

// ---------------------------------------------------------------------------
// Sending

type SendResult = "sent" | "skipped" | "blocked";

async function sendOffer(
  deps: DispatchDeps,
  school: School,
  open: OpenOffer,
  channels: readonly Channel[],
): Promise<SendResult> {
  const { db, clock } = deps;
  const composed = await composeOffer(deps, school, open, channels, clock.now().toISOString());
  if (composed === null) {
    return "blocked";
  }

  const written = await db.runTransaction(async (tx) => {
    const now = clock.now().toISOString();
    const offer = await readDoc("offer", docRef(db, "offer", open.offer.id), tx);
    const shift = await readDoc("shift", docRef(db, "shift", open.shift.id), tx);
    const refs = composed.messages.map((m) => docRef(db, "message", m.id));
    const existing = await Promise.all(refs.map((ref) => tx.get(ref)));
    const linkRef = composed.code === null ? null : docRef(db, "shortLink", composed.code);
    const linkTaken = linkRef !== null && (await tx.get(linkRef)).exists;
    if (
      offer === null ||
      offer.data.status !== "queued" ||
      shift === null ||
      shift.data.status !== "offering" ||
      existing.some((snap) => snap.exists)
    ) {
      return null;
    }
    if (linkTaken) {
      // Two equal random codes: about 1 in 10^13. The next tick tries a new one.
      throw new Error("Short code already in use");
    }

    transitionOffer(tx, db, offer, { to: "sent", set: { sentAt: now, channel: channels[0]! } });
    const messages = composed.messages.map((m) => ({ ...m, data: { ...m.data, createdAt: now } }));
    messages.forEach((m, i) => createDoc(tx, "message", refs[i]!, m.data));
    if (linkRef !== null) {
      createDoc(tx, "shortLink", linkRef, {
        tenantId: offer.data.tenantId,
        schoolId: offer.data.schoolId,
        offerId: offer.id,
        substituteId: offer.data.substituteId,
        createdAt: now,
        expiresAt: shift.data.endsAt,
        usedAt: null,
      });
    }
    return messages;
  });
  if (written === null) {
    return "skipped";
  }
  for (const message of written) {
    await deliver(deps, message, asDevices(open.devices));
  }
  return "sent";
}

/** The SMS after a push that was not opened (plan 8.1 step 2). */
async function sendFallback(deps: DispatchDeps, school: School, open: OpenOffer): Promise<SendResult> {
  const { db, clock } = deps;
  const composed = await composeOffer(deps, school, open, ["sms"], clock.now().toISOString());
  if (composed === null) {
    return "blocked";
  }
  const [sms] = composed.messages;
  const written = await db.runTransaction(async (tx) => {
    const now = clock.now().toISOString();
    const offer = await readDoc("offer", docRef(db, "offer", open.offer.id), tx);
    const ref = docRef(db, "message", sms!.id);
    const existing = await tx.get(ref);
    const linkRef = docRef(db, "shortLink", composed.code!);
    const linkTaken = (await tx.get(linkRef)).exists;
    if (offer === null || offer.data.status !== "sent" || existing.exists) {
      return null;
    }
    if (linkTaken) {
      throw new Error("Short code already in use");
    }
    const message = { ...sms!, data: { ...sms!.data, createdAt: now } };
    createDoc(tx, "message", ref, message.data);
    createDoc(tx, "shortLink", linkRef, {
      tenantId: offer.data.tenantId,
      schoolId: offer.data.schoolId,
      offerId: offer.id,
      substituteId: offer.data.substituteId,
      createdAt: now,
      expiresAt: open.shift.data.endsAt,
      usedAt: null,
    });
    return message;
  });
  if (written === null) {
    return "skipped";
  }
  await deliver(deps, written, []);
  return "sent";
}

/** Calls the gateway for a pending message and stores what it said. Gateway errors never escape. */
async function deliver(deps: DispatchDeps, message: { id: string; data: Message }, devices: PushDevice[]): Promise<void> {
  const { db, clock, gateways } = deps;
  const { data } = message;
  let outcome;
  try {
    if (data.channel === "sms") {
      outcome = await gateways.sms.send({ to: data.to!, text: data.body, reference: message.id });
    } else {
      const result = await gateways.push.send({
        devices,
        title: data.title!,
        body: data.body,
        data: { kind: data.kind, offerId: data.offerId ?? "", shiftId: data.shiftId ?? "" },
        reference: message.id,
      });
      outcome = result.outcome;
      if (result.invalid.length > 0) {
        await removeDevices(db, result.invalid);
      }
    }
  } catch (error) {
    // Only the kind of error, never anything that could hold the text.
    outcome = { status: "failed" as const, error: (error instanceof Error ? error.name : "unknown").slice(0, 300) };
    logger.error("Gateway failed", { reference: message.id, channel: data.channel, error: String(error) });
  }
  const at = clock.now().toISOString();
  const updated: Message =
    outcome.status === "failed"
      ? { ...data, status: "failed", error: outcome.error }
      : { ...data, status: outcome.status, providerMessageId: outcome.providerMessageId, sentAt: at };
  const ref = docRef(db, "message", message.id);
  await ref.set(encode("message", updated, ref.path));
}

// ---------------------------------------------------------------------------
// Closed offers (plan 8.1 step 5)

/**
 * Called by onOfferWritten. When a sent offer is superseded (someone else
 * took the shift) or withdrawn (the absence was withdrawn), the substitute
 * gets a push. Never an SMS, and nothing if she has no app, dispatch is off
 * or it is quiet hours: the answer page and the app show the status anyway.
 */
export async function notifyOfferClosed(
  deps: DispatchDeps,
  offerId: string,
  before: Offer | null,
  after: Offer | null,
): Promise<boolean> {
  const reason = closedReason(before?.status ?? null, after?.status ?? null);
  if (reason === null || after === null) {
    return false;
  }
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const [school, config, shift] = await Promise.all([
    readDoc("school", docRef(db, "school", after.schoolId)),
    readDoc("schoolConfig", docRef(db, "schoolConfig", after.schoolId)),
    readDoc("shift", docRef(db, "shift", after.shiftId)),
  ]);
  if (school === null || config === null || shift === null || !config.data.dispatchEnabled) {
    return false;
  }
  if (!maySendAt(now, "normal", config.data.quietHours, school.data.timeZone)) {
    return false;
  }
  const devices = (await devicesOf(db, "substitute", [after.substituteId])).get(after.substituteId) ?? [];
  if (devices.length === 0) {
    return false;
  }

  const text = offerClosedPush({ startsAt: shift.data.startsAt, timeZone: school.data.timeZone }, reason);
  const id = messageId(offerId, "offer_closed", "push");
  const message: Message = {
    tenantId: after.tenantId,
    schoolId: after.schoolId,
    kind: "offer_closed",
    channel: "push",
    offerId,
    shiftId: after.shiftId,
    recipientKind: "substitute",
    recipientId: after.substituteId,
    to: null,
    title: text.title,
    body: text.body,
    segments: null,
    gateway: deps.gateways.push.name,
    status: "pending",
    providerMessageId: null,
    error: null,
    createdAt: now,
    sentAt: null,
    deliveredAt: null,
    openedAt: null,
  };
  return sendOnce(deps, { id, data: message }, asDevices(devices));
}

/**
 * Called by onShiftWritten (step 10A). When the change made every lesson of
 * the absence covered, the person who is away gets one push: "Alle timene
 * dine tor 19.11 har vikar." Push only, never SMS, and nothing if they have
 * no app, dispatch is off or it is quiet hours: the app shows the status.
 * The message ID {absenceId}_covered_push makes it once per absence.
 */
export async function notifyCovered(deps: DispatchDeps, shiftId: string, before: Shift | null, after: Shift | null): Promise<boolean> {
  if (after === null || before?.status === after.status) {
    return false;
  }
  const { db, clock } = deps;
  const now = clock.now().toISOString();

  // The other shifts of the absence as they are now, and this one before and after.
  const shifts = await readQuery("shift", collection(db, "shift").where("absenceId", "==", after.absenceId));
  const others = shifts.filter((s) => s.id !== shiftId).map((s) => s.data);
  const statusesBefore = [...others.map((s) => s.status), ...(before === null ? [] : [before.status])];
  const statusesAfter = [...others.map((s) => s.status), after.status];
  if (!isNewlyCovered(statusesBefore, statusesAfter)) {
    return false;
  }

  const [absence, school, config] = await Promise.all([
    readDoc("absence", docRef(db, "absence", after.absenceId)),
    readDoc("school", docRef(db, "school", after.schoolId)),
    readDoc("schoolConfig", docRef(db, "schoolConfig", after.schoolId)),
  ]);
  const staffId = absence?.data.staffId ?? null;
  if (absence === null || staffId === null || school === null || config === null || !config.data.dispatchEnabled) {
    return false;
  }
  if (!maySendAt(now, "normal", config.data.quietHours, school.data.timeZone)) {
    return false;
  }
  const devices = (await devicesOf(db, "staff", [staffId])).get(staffId) ?? [];
  if (devices.length === 0) {
    return false;
  }

  const covered = [...others, after]
    .filter((s) => s.status !== "withdrawn" && s.status !== "cancelled")
    .map((s) => s.startsAt)
    .sort();
  const text = coveredPush({
    firstStartsAt: covered[0]!,
    lastStartsAt: covered[covered.length - 1]!,
    timeZone: school.data.timeZone,
  });
  const guard = checkOutgoing([text.title, text.body], await guardFacts(db, after));
  if (!guard.ok) {
    logger.error("Covered push stopped by rule 11", { absenceId: after.absenceId, problem: guard.problem });
    return false;
  }
  const message: Message = {
    tenantId: absence.data.tenantId,
    schoolId: absence.data.schoolId,
    kind: "covered",
    channel: "push",
    offerId: null,
    shiftId: null,
    recipientKind: "staff",
    recipientId: staffId,
    to: null,
    title: text.title,
    body: text.body,
    segments: null,
    gateway: deps.gateways.push.name,
    status: "pending",
    providerMessageId: null,
    error: null,
    createdAt: now,
    sentAt: null,
    deliveredAt: null,
    openedAt: null,
  };
  return sendOnce(deps, { id: messageId(after.absenceId, "covered", "push"), data: message }, asDevices(devices));
}

/**
 * Writes a message unless one with the same ID exists, then hands it to the
 * gateway. The ID makes the message itself the guard: a retried tick or a
 * trigger that fires twice never sends twice. Returns false when it existed.
 */
export async function sendOnce(
  deps: DispatchDeps,
  message: { id: string; data: Message },
  devices: PushDevice[],
): Promise<boolean> {
  const { db } = deps;
  const ref = docRef(db, "message", message.id);
  const created = await db.runTransaction(async (tx) => {
    if ((await tx.get(ref)).exists) {
      return false;
    }
    createDoc(tx, "message", ref, message.data);
    return true;
  });
  if (created) {
    await deliver(deps, message, devices);
  }
  return created;
}

// ---------------------------------------------------------------------------
// Admin tasks

export function task(tenantId: string, schoolId: string, kind: AdminTask["kind"], now: string): AdminTask {
  return {
    tenantId,
    schoolId,
    kind,
    status: "open",
    absenceId: null,
    shiftId: null,
    staffId: null,
    substituteId: null,
    escalationId: null,
    createdAt: now,
    resolvedAt: null,
    resolvedBy: null,
  };
}

/** Creates the task unless it exists. The ID makes the same situation one task. */
export async function openTask(db: Firestore, { id, task: data }: { id: string; task: AdminTask }): Promise<void> {
  const ref = docRef(db, "adminTask", id);
  await db.runTransaction(async (tx) => {
    if (!(await tx.get(ref)).exists) {
      createDoc(tx, "adminTask", ref, data);
    }
  });
}
