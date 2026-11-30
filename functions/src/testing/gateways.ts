import type { Gateways, PushDevice, PushOutcome, SendOutcome, SmsMessage } from "../dispatch/gateways";
import { whitelistSms } from "../dispatch/gateways";

// Gateways for tests that remember what reached them. Nothing leaves.
// The SMS side sits behind the real whitelist (rule 7), so the tests run the
// same path a real project does.

export interface RecordingGateways extends Gateways {
  /** SMS that got past the whitelist. */
  sms_sent: SmsMessage[];
  /** Push messages, with the devices they went to. */
  push_sent: { title: string; body: string; data: Record<string, string>; devices: PushDevice[] }[];
  /** Devices to report as gone on the next push. */
  goneDevices: Set<string>;
  /** Make every push fail, as when FCM is down. */
  failPush: boolean;
}

export function recordingGateways(whitelist: readonly string[]): RecordingGateways {
  const gateways: RecordingGateways = {
    sms_sent: [],
    push_sent: [],
    goneDevices: new Set(),
    failPush: false,
    sms: whitelistSms(
      {
        name: "log",
        send: (sms): Promise<SendOutcome> => {
          gateways.sms_sent.push(sms);
          return Promise.resolve({ status: "logged", providerMessageId: null });
        },
        parseDeliveryReport: () => [],
      },
      new Set(whitelist),
    ),
    push: {
      name: "log",
      send: (push): Promise<PushOutcome> => {
        if (gateways.failPush) {
          return Promise.resolve({ outcome: { status: "failed", error: "unavailable" }, invalid: [] });
        }
        gateways.push_sent.push({ title: push.title, body: push.body, data: { ...push.data }, devices: [...push.devices] });
        const invalid = push.devices.filter((d) => gateways.goneDevices.has(d.token));
        const delivered = push.devices.length - invalid.length;
        return Promise.resolve({
          outcome: delivered > 0 ? { status: "logged", providerMessageId: null } : { status: "failed", error: "no_devices" },
          invalid,
        });
      },
    },
  };
  return gateways;
}
