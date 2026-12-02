import type { Messaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions/logger";
import type { Instant, Message, PushToken } from "../generated/types";

// The two ways out: SMS and push (plan 8.2). The dispatcher only knows these
// interfaces, so changing SMS provider is one new file and one line in
// selectGateways, not a refactoring.
//
// What exists now:
//   logSms, logPush   take the message and send nothing. Emulator and tests.
//   whitelistSms      wraps any SMS gateway: numbers not on the list are
//                     never passed on (rule 7). Always used outside prod.
//   fcmPush           Firebase Cloud Messaging through firebase-admin.
// The SMS provider comes in step 12, with a company, an account and a data
// processing agreement. Until then every SMS goes to the log.

export type GatewayName = Message["gateway"];

/** What a gateway did with one message. */
export type SendOutcome =
  /** logged: the log gateway took it. blocked: not on the whitelist. sent: the provider accepted it. */
  | { status: "logged" | "blocked" | "sent"; providerMessageId: string | null }
  | { status: "failed"; error: string };

export interface SmsMessage {
  to: string;
  text: string;
  /** The message document ID, so the provider can echo it in delivery reports. */
  reference: string;
}

/** One line from a provider's delivery report webhook (step 8B). */
export interface DeliveryReport {
  providerMessageId: string;
  status: "delivered" | "failed";
  at: Instant;
  error: string | null;
}

export interface SmsGateway {
  readonly name: GatewayName;
  send(sms: SmsMessage): Promise<SendOutcome>;
  /** Reads the provider's webhook body. An empty list when it holds nothing we know. */
  parseDeliveryReport(body: unknown): DeliveryReport[];
}

export interface PushDevice {
  idType: PushToken["idType"];
  token: string;
}

export interface PushMessage {
  devices: readonly PushDevice[];
  title: string;
  body: string;
  /** Read by the app: what the push is about. Strings only, as FCM requires. */
  data: Readonly<Record<string, string>>;
  reference: string;
}

export interface PushOutcome {
  outcome: SendOutcome;
  /** Devices FCM says are gone. The dispatcher deletes their pushTokens documents. */
  invalid: PushDevice[];
}

export interface PushGateway {
  readonly name: GatewayName;
  send(push: PushMessage): Promise<PushOutcome>;
}

// ---------------------------------------------------------------------------
// Log gateways. The message document already holds the text, so the log line
// holds only the reference: no phone number or text in Cloud Logging.

export function logSms(): SmsGateway {
  return {
    name: "log",
    send: (sms) => {
      logger.info("SMS to the log, nothing sent", { reference: sms.reference });
      return Promise.resolve({ status: "logged", providerMessageId: null });
    },
    parseDeliveryReport: () => [],
  };
}

export function logPush(): PushGateway {
  return {
    name: "log",
    send: (push) => {
      logger.info("Push to the log, nothing sent", { reference: push.reference, devices: push.devices.length });
      return Promise.resolve({ outcome: { status: "logged", providerMessageId: null }, invalid: [] });
    },
  };
}

// ---------------------------------------------------------------------------
// Whitelist (rule 7): outside prod an SMS can only reach the numbers listed.

export function whitelistSms(inner: SmsGateway, whitelist: ReadonlySet<string>): SmsGateway {
  return {
    name: inner.name,
    send: async (sms) => {
      if (!whitelist.has(sms.to)) {
        logger.info("SMS blocked, number not on the whitelist", { reference: sms.reference });
        return { status: "blocked", providerMessageId: null };
      }
      return inner.send(sms);
    },
    parseDeliveryReport: (body) => inner.parseDeliveryReport(body),
  };
}

const E164 = /^\+[1-9][0-9]{7,14}$/;

/** "+4791234567, +4790000000" -> a set. A malformed number is an error, so a typo never opens the list. */
export function parseWhitelist(value: string | undefined): Set<string> {
  const numbers = (value ?? "")
    .split(",")
    .map((n) => n.trim())
    .filter((n) => n !== "");
  const bad = numbers.filter((n) => !E164.test(n));
  if (bad.length > 0) {
    throw new Error(`SMS_WHITELIST has ${bad.length} number(s) that are not E.164, like +4791234567`);
  }
  return new Set(numbers);
}

// ---------------------------------------------------------------------------
// FCM

/** The part of firebase-admin's Messaging that fcmPush uses, so tests can pass a fake. */
export interface FcmSender {
  sendEachForMulticast(message: FcmMulticast): Promise<{
    responses: { success: boolean; messageId?: string; error?: { code: string } }[];
  }>;
}

export type FcmMulticast = {
  /** Left out for the substitute's offers, so Android hands them to the app (see [APP_DRAWN]). */
  notification?: { title: string; body: string };
  data: Record<string, string>;
  android: { priority: "high" };
  apns: {
    headers: Record<string, string>;
    payload?: { aps: { alert: { title: string; body: string }; sound: string } };
  };
} & ({ fids: string[] } | { tokens: string[] });

/**
 * Pushes the app draws itself on Android (step 9B, decisions/0016): FCM sends
 * them data only, with the title and body in data, and the app shows them
 * with the buttons «Ja, jeg tar den» and «Kan ikke». The closed notice uses
 * the same notification ID, so it replaces the offer instead of standing
 * beside it. iOS shows the alert from apns as before; buttons there come in
 * step 12.
 */
const APP_DRAWN = new Set(["offer", "offer_closed"]);

/**
 * firebase-admin has one overload for FIDs and one for tokens. This picks the
 * right one, so fcmPush can stay free of firebase-admin and be tested with a fake.
 */
export function fcmSender(messaging: Messaging): FcmSender {
  return {
    sendEachForMulticast: (message) =>
      "fids" in message ? messaging.sendEachForMulticast(message) : messaging.sendEachForMulticast(message),
  };
}

/** FCM's answer for a device that will never get a message again. */
const GONE = new Set(["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]);

/** FCM takes at most 500 devices per call. */
const FCM_BATCH = 500;

export function fcmPush(sender: FcmSender): PushGateway {
  return {
    name: "fcm",
    send: async (push) => {
      if (push.devices.length === 0) {
        return { outcome: { status: "failed", error: "no_devices" }, invalid: [] };
      }
      const appDrawn = APP_DRAWN.has(push.data.kind ?? "");
      const alert = { title: push.title, body: push.body };
      const base = appDrawn
        ? {
            data: { ...push.data, title: push.title, body: push.body },
            // Offers are time critical: wake the phone.
            android: { priority: "high" as const },
            apns: { headers: { "apns-priority": "10" }, payload: { aps: { alert, sound: "default" } } },
          }
        : {
            notification: alert,
            data: { ...push.data },
            android: { priority: "high" as const },
            apns: { headers: { "apns-priority": "10" } },
          };
      let firstId: string | null = null;
      let firstError: string | null = null;
      const invalid: PushDevice[] = [];
      for (const idType of ["fid", "token"] as const) {
        const devices = push.devices.filter((d) => d.idType === idType);
        for (let i = 0; i < devices.length; i += FCM_BATCH) {
          const batch = devices.slice(i, i + FCM_BATCH);
          const ids = batch.map((d) => d.token);
          const message: FcmMulticast = idType === "fid" ? { ...base, fids: ids } : { ...base, tokens: ids };
          const { responses } = await sender.sendEachForMulticast(message);
          responses.forEach((response, index) => {
            if (response.success) {
              firstId ??= response.messageId ?? null;
            } else {
              const code = response.error?.code ?? "unknown";
              firstError ??= code;
              if (GONE.has(code)) {
                invalid.push(batch[index]!);
              }
            }
          });
        }
      }
      const outcome: SendOutcome =
        firstId !== null
          ? { status: "sent", providerMessageId: firstId }
          : { status: "failed", error: firstError ?? "unknown" };
      return { outcome, invalid };
    },
  };
}

// ---------------------------------------------------------------------------
// Which gateways a function uses.

export interface GatewayEnv {
  /** GCLOUD_PROJECT. demo- projects are the emulator. */
  projectId: string | undefined;
  /** INNHOPP_ENV. Only "prod" lifts the SMS whitelist. */
  innhoppEnv: string | undefined;
  /** SMS_WHITELIST: comma separated E.164 numbers. */
  smsWhitelist: string | undefined;
}

export interface Gateways {
  sms: SmsGateway;
  push: PushGateway;
}

/**
 * - demo- project (emulator): both to the log.
 * - real project: push through FCM. SMS to the log until the provider is
 *   chosen (step 12), and always behind the whitelist unless INNHOPP_ENV is
 *   prod. The whitelist is applied even to the log gateway, so it is tested
 *   the same way it will run.
 */
export function selectGateways(env: GatewayEnv, makeFcm: () => FcmSender): Gateways {
  const demo = env.projectId === undefined || env.projectId.startsWith("demo-");
  const sms = logSms(); // Step 12: the SMS provider goes here, for real projects.
  const prod = !demo && env.innhoppEnv === "prod";
  return {
    sms: prod ? sms : whitelistSms(sms, parseWhitelist(env.smsWhitelist)),
    push: demo ? logPush() : fcmPush(makeFcm()),
  };
}
