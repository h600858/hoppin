import { getMessaging } from "firebase-admin/messaging";
import { describe, expect, it } from "vitest";
import {
  type FcmMulticast,
  type FcmSender,
  fcmPush,
  fcmSender,
  logPush,
  logSms,
  parseWhitelist,
  type PushMessage,
  selectGateways,
  type SmsGateway,
  whitelistSms,
} from "./gateways";

const SMS = { to: "+4700000201", text: "Vikar tor 19.11", reference: "m1" };

function push(devices: PushMessage["devices"]): PushMessage {
  return { devices, title: "Vikar tor 19.11", body: "5A norsk", data: { kind: "offer", offerId: "o1" }, reference: "m1" };
}

/** An SMS gateway that records what reached it. */
function recordingSms(): SmsGateway & { sent: string[] } {
  const sent: string[] = [];
  return {
    name: "log",
    sent,
    send: (sms) => {
      sent.push(sms.to);
      return Promise.resolve({ status: "sent", providerMessageId: `p-${sms.to}` });
    },
    parseDeliveryReport: () => [],
  };
}

/** An FCM stand-in: every device ID that starts with "gone" is unregistered. */
function fakeFcm(): FcmSender & { calls: FcmMulticast[] } {
  const calls: FcmMulticast[] = [];
  return {
    calls,
    sendEachForMulticast: (message) => {
      calls.push(message);
      const ids = "fids" in message ? message.fids : message.tokens;
      return Promise.resolve({
        responses: ids.map((id, i) =>
          id.startsWith("gone")
            ? { success: false, error: { code: "messaging/registration-token-not-registered" } }
            : { success: true, messageId: `msg-${calls.length}-${i}` },
        ),
      });
    },
  };
}

describe("log gateways", () => {
  it("take the message and send nothing", async () => {
    expect(await logSms().send(SMS)).toEqual({ status: "logged", providerMessageId: null });
    expect(await logPush().send(push([{ idType: "fid", token: "f1" }]))).toEqual({
      outcome: { status: "logged", providerMessageId: null },
      invalid: [],
    });
  });
});

describe("whitelistSms (rule 7)", () => {
  it("passes a number on the list to the real gateway", async () => {
    const inner = recordingSms();
    const outcome = await whitelistSms(inner, new Set(["+4700000201"])).send(SMS);
    expect(outcome).toEqual({ status: "sent", providerMessageId: "p-+4700000201" });
    expect(inner.sent).toEqual(["+4700000201"]);
  });

  it("never passes on a number that is not on the list", async () => {
    const inner = recordingSms();
    const outcome = await whitelistSms(inner, new Set(["+4799999999"])).send(SMS);
    expect(outcome).toEqual({ status: "blocked", providerMessageId: null });
    expect(inner.sent).toEqual([]);
  });

  it("blocks everything with an empty list", async () => {
    const inner = recordingSms();
    expect((await whitelistSms(inner, new Set()).send(SMS)).status).toBe("blocked");
    expect(inner.sent).toEqual([]);
  });
});

describe("parseWhitelist", () => {
  it("reads comma separated numbers", () => {
    expect(parseWhitelist(" +4791234567,+4790000000 , ")).toEqual(new Set(["+4791234567", "+4790000000"]));
  });

  it("is empty when not set", () => {
    expect(parseWhitelist(undefined).size).toBe(0);
  });

  it("refuses a malformed number instead of guessing", () => {
    expect(() => parseWhitelist("+4791234567,91234567")).toThrow(/E\.164/);
  });
});

describe("fcmPush", () => {
  it("sends FIDs and tokens in their own fields, with high priority", async () => {
    const fcm = fakeFcm();
    const result = await fcmPush(fcm).send(
      push([
        { idType: "fid", token: "f1" },
        { idType: "token", token: "t1" },
      ]),
    );
    expect(result).toEqual({ outcome: { status: "sent", providerMessageId: "msg-1-0" }, invalid: [] });
    expect(fcm.calls).toHaveLength(2);
    expect(fcm.calls[0]).toMatchObject({ fids: ["f1"], android: { priority: "high" }, data: { offerId: "o1" } });
    expect(fcm.calls[1]).toMatchObject({ tokens: ["t1"] });
  });

  it("sends offers as data only, so the app draws them with buttons on Android", async () => {
    const fcm = fakeFcm();
    await fcmPush(fcm).send(push([{ idType: "token", token: "t1" }]));
    const message = fcm.calls[0]!;
    expect(message.notification).toBeUndefined();
    expect(message.data).toEqual({ kind: "offer", offerId: "o1", title: "Vikar tor 19.11", body: "5A norsk" });
    expect(message.apns.payload).toEqual({
      aps: { alert: { title: "Vikar tor 19.11", body: "5A norsk" }, sound: "default" },
    });
  });

  it("sends other pushes, such as escalations to staff, as plain notifications", async () => {
    const fcm = fakeFcm();
    await fcmPush(fcm).send({ ...push([{ idType: "token", token: "t1" }]), data: { kind: "escalation", shiftId: "s1" } });
    expect(fcm.calls[0]).toMatchObject({ notification: { title: "Vikar tor 19.11", body: "5A norsk" } });
    expect(fcm.calls[0]!.apns.payload).toBeUndefined();
  });

  it("reports devices FCM says are gone, and still counts the push as sent", async () => {
    const result = await fcmPush(fakeFcm()).send(
      push([
        { idType: "fid", token: "gone-1" },
        { idType: "fid", token: "f2" },
      ]),
    );
    expect(result.outcome.status).toBe("sent");
    expect(result.invalid).toEqual([{ idType: "fid", token: "gone-1" }]);
  });

  it("fails when no device took it", async () => {
    const result = await fcmPush(fakeFcm()).send(push([{ idType: "token", token: "gone-2" }]));
    expect(result.outcome).toEqual({ status: "failed", error: "messaging/registration-token-not-registered" });
  });

  it("fails without calling FCM when there are no devices", async () => {
    const fcm = fakeFcm();
    expect((await fcmPush(fcm).send(push([]))).outcome).toEqual({ status: "failed", error: "no_devices" });
    expect(fcm.calls).toHaveLength(0);
  });

  it("splits more than 500 devices into batches", async () => {
    const fcm = fakeFcm();
    const devices = Array.from({ length: 501 }, (_, i) => ({ idType: "fid" as const, token: `f${i}` }));
    await fcmPush(fcm).send(push(devices));
    expect(fcm.calls.map((c) => ("fids" in c ? c.fids.length : 0))).toEqual([500, 1]);
  });

  it("takes firebase-admin's Messaging as it is", () => {
    // Only a type check: compiles when getMessaging() fits FcmSender.
    const sender: () => FcmSender = () => fcmSender(getMessaging());
    expect(typeof sender).toBe("function");
  });
});

describe("selectGateways", () => {
  const neverFcm = () => {
    throw new Error("FCM must not be created in the emulator");
  };

  it("uses the log for both in the emulator", () => {
    const gateways = selectGateways({ projectId: "demo-innhopp", innhoppEnv: undefined, smsWhitelist: undefined }, neverFcm);
    expect(gateways.push.name).toBe("log");
    expect(gateways.sms.name).toBe("log");
  });

  it("keeps the whitelist in the emulator, so it runs as it will in a real project", async () => {
    const gateways = selectGateways({ projectId: "demo-innhopp", innhoppEnv: "prod", smsWhitelist: "+4700000201" }, neverFcm);
    expect((await gateways.sms.send(SMS)).status).toBe("logged");
    expect((await gateways.sms.send({ ...SMS, to: "+4700000999" })).status).toBe("blocked");
  });

  it("uses FCM for push in a real project", () => {
    const gateways = selectGateways({ projectId: "innhopp-test", innhoppEnv: undefined, smsWhitelist: undefined }, fakeFcm);
    expect(gateways.push.name).toBe("fcm");
  });

  it("whitelists SMS in every real project that is not prod", async () => {
    const gateways = selectGateways({ projectId: "innhopp-test", innhoppEnv: "test", smsWhitelist: "" }, fakeFcm);
    expect((await gateways.sms.send(SMS)).status).toBe("blocked");
  });

  it("lifts the whitelist only in prod", async () => {
    const gateways = selectGateways({ projectId: "innhopp-prod", innhoppEnv: "prod", smsWhitelist: "" }, fakeFcm);
    expect((await gateways.sms.send(SMS)).status).toBe("logged");
  });
});
