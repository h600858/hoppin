import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import { collection, docRef } from "../data/collections";
import { readQuery, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import type { DeliveryReport } from "../dispatch/gateways";
import { adminTaskId } from "../domain/ids";
import { openTask, task } from "./dispatch";

// Delivery reports from the SMS provider (plan 8.4). The webhook
// (callables/delivery_report.ts) lets the SMS gateway read the provider's
// format, and this stores the result on the message, so "I don't think she
// ever got it" can be answered to the second.
//
// A substitute whose last SMS messages all failed gets flagged: the school
// gets a task (delivery_failures), so her number is checked instead of more
// messages disappearing.

export interface DeliveryDeps {
  db: Firestore;
  clock: Clock;
}

/** This many failures in a row flags a substitute. */
export const FAILURES_TO_FLAG = 3;

export interface DeliverySummary {
  updated: number;
  /** Substitutes flagged now. */
  flagged: string[];
  /** Reports for messages we do not know. */
  unknown: number;
}

export async function recordDeliveryReports(
  deps: DeliveryDeps,
  reports: readonly DeliveryReport[],
): Promise<DeliverySummary> {
  const { db, clock } = deps;
  const summary: DeliverySummary = { updated: 0, flagged: [], unknown: 0 };
  for (const report of reports) {
    const [message] = await readQuery(
      "message",
      collection(db, "message").where("providerMessageId", "==", report.providerMessageId),
    );
    if (message === undefined) {
      summary.unknown += 1;
      continue;
    }
    // A later report wins, but a delivered message never goes back to failed.
    if (message.data.status === "delivered") {
      continue;
    }
    const ref = docRef(db, "message", message.id);
    const batch = db.batch();
    writeDoc(batch, "message", ref, {
      ...message.data,
      status: report.status,
      deliveredAt: report.status === "delivered" ? report.at : null,
      error: report.status === "failed" ? (report.error ?? "failed").slice(0, 300) : null,
    });
    await batch.commit();
    summary.updated += 1;

    if (report.status === "failed" && message.data.recipientKind === "substitute" && message.data.channel === "sms") {
      const substituteId = message.data.recipientId;
      const last = await readQuery(
        "message",
        collection(db, "message")
          .where("recipientId", "==", substituteId)
          .where("channel", "==", "sms")
          .orderBy("createdAt", "desc")
          .limit(FAILURES_TO_FLAG),
      );
      if (last.length === FAILURES_TO_FLAG && last.every((m) => m.data.status === "failed")) {
        logger.warn("Repeated SMS delivery failures", { substituteId });
        await openTask(db, {
          id: adminTaskId(substituteId, "delivery_failures"),
          task: {
            ...task(message.data.tenantId, message.data.schoolId, "delivery_failures", clock.now().toISOString()),
            substituteId,
          },
        });
        summary.flagged.push(substituteId);
      }
    }
  }
  return summary;
}
