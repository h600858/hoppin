import type { Firestore } from "firebase-admin/firestore";
import { docRef } from "../data/collections";
import { readDoc, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";

// closeAdminTask: an admin marks a task in the inbox as handled (step 11A).
// Escalations are not closed here: assignManually, sendNewWave and
// resolveEscalation close them together with the escalation, so a task can
// never say done while the shift still has no substitute.

export interface AdminInboxDeps {
  db: Firestore;
  clock: Clock;
}

/** True when this call closed it. Admin at the task's school, checked by the callable. */
export async function closeAdminTask(deps: AdminInboxDeps, adminStaffId: string, taskId: string): Promise<boolean> {
  const { db, clock } = deps;
  const ref = docRef(db, "adminTask", taskId);
  return db.runTransaction(async (tx) => {
    const task = await readDoc("adminTask", ref, tx);
    if (task === null || task.data.status === "done" || task.data.kind === "escalation") {
      return false;
    }
    writeDoc(tx, "adminTask", ref, {
      ...task.data,
      status: "done",
      resolvedAt: clock.now().toISOString(),
      resolvedBy: adminStaffId,
    });
    return true;
  });
}
