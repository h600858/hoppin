import type { Firestore } from "firebase-admin/firestore";
import { configVersions, docRef } from "../data/collections";
import { createDoc, readDoc, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import { planConfigChange } from "../domain/config_change";
import type { UpdateSchoolConfigRequest, UpdateSchoolConfigResponse } from "../generated/types";

// updateSchoolConfig: an admin turns dispatch or a hard filter on or off in
// admin web (plan 9.3, step 11A, decisions/0020).
//
//   1. read the config in a transaction
//   2. refuse with stale_version if someone saved since the admin looked
//   3. ask planConfigChange (domain/config_change.ts) for the new config
//   4. write the config, and the same config as a version in
//      schoolConfigs/{schoolId}/versions/{version}, with who, why and what
//
// The tick and the matching read the config every time, so the change takes
// effect at the next tick. Turning dispatch back on sends what has waited.

export interface SchoolConfigDeps {
  db: Firestore;
  clock: Clock;
}

export interface AdminCaller {
  tenantId: string;
  staffId: string;
}

export async function updateSchoolConfig(
  deps: SchoolConfigDeps,
  admin: AdminCaller,
  request: UpdateSchoolConfigRequest,
): Promise<UpdateSchoolConfigResponse> {
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const ref = docRef(db, "schoolConfig", request.schoolId);

  return db.runTransaction(async (tx) => {
    const current = await readDoc("schoolConfig", ref, tx);
    if (current === null || current.data.tenantId !== admin.tenantId) {
      throw new Error(`No configuration for school ${request.schoolId}`);
    }
    if (current.data.version !== request.expectedVersion) {
      return { ok: false, refusal: "stale_version", version: null };
    }
    const plan = planConfigChange(current.data, request.settings, request.reason, admin.staffId, now);
    if (!plan.ok) {
      return { ok: false, refusal: plan.refusal, version: null };
    }
    const { config } = plan;
    writeDoc(tx, "schoolConfig", ref, config);
    createDoc(tx, "configVersion", configVersions(db, request.schoolId).doc(String(config.version)), {
      tenantId: config.tenantId,
      schoolId: config.schoolId,
      version: config.version,
      changedAt: now,
      changedBy: admin.staffId,
      reason: plan.reason,
      changes: plan.changes,
      config,
    });
    return { ok: true, refusal: null, version: config.version };
  });
}
