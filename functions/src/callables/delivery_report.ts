import { timingSafeEqual } from "node:crypto";
import type { SmsGateway } from "../dispatch/gateways";
import { type DeliveryDeps, recordDeliveryReports } from "../services/delivery_reports";

// The webhook the SMS provider calls with delivery reports (plan 8.4):
// POST /smsDeliveryReport?key=<SMS_WEBHOOK_KEY>. The key is a shared secret
// set in the provider's dashboard and in the functions environment. Without
// it set, the webhook answers nobody. The provider's format is read by the
// SMS gateway (parseDeliveryReport), so a new provider never touches this.

export interface WebhookRequest {
  method: string;
  key: string | undefined;
  body: unknown;
}

function sameSecret(given: string, expected: string): boolean {
  const a = Buffer.from(given);
  const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}

export async function handleDeliveryReport(
  request: WebhookRequest,
  deps: DeliveryDeps & { sms: SmsGateway; webhookKey: string | undefined },
): Promise<{ status: number; body: string }> {
  if (deps.webhookKey === undefined || deps.webhookKey === "" || request.key === undefined) {
    return { status: 404, body: "" };
  }
  if (!sameSecret(request.key, deps.webhookKey)) {
    return { status: 403, body: "" };
  }
  if (request.method !== "POST") {
    return { status: 405, body: "" };
  }
  const summary = await recordDeliveryReports(deps, deps.sms.parseDeliveryReport(request.body));
  return { status: 200, body: JSON.stringify(summary) };
}
