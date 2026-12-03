import { HttpsError } from "firebase-functions/v2/https";
import { docRef } from "../data/collections";
import { readDoc } from "../data/docs";
import type {
  CloseAdminTaskResponse,
  CreateAbsenceResponse,
  SetSubstituteStatusResponse,
  SubstituteFiguresResponse,
  UpdateSchoolConfigResponse,
  UpsertSubstituteResponse,
} from "../generated/types";
import { AbsenceKeyReusedError, type AbsenceReportDeps, NotStaffError, reportAbsence } from "../services/absence_report";
import { type AdminInboxDeps, closeAdminTask } from "../services/admin_inbox";
import {
  NotYourSubstituteError,
  type RegisterDeps,
  setSubstituteStatus,
  SubstituteLeftError,
  substituteFigures,
  upsertSubstitute,
} from "../services/register";
import { type SchoolConfigDeps, updateSchoolConfig } from "../services/school_config";
import { type AuthContext, callerFrom, requireAdminAt, requireAdminAtAny } from "./auth";
import { checkResponse, parseRequest } from "./request";

// What admin web does besides the three escalation actions (step 11A,
// decisions/0020). Admin at the school only. The same four steps as every
// callable: who is calling, check the input, call the service, check the
// response. Things that do not exist get the same refusal as things at
// another school, so admin web cannot be used to look around.
//
//   updateSchoolConfig({schoolId, expectedVersion, settings, reason})
//   createAbsence({staffId, date, lastDate, from, to, substituteNote, comment, idempotencyKey})
//   upsertSubstitute({schoolId, substituteId, idempotencyKey, details})
//   setSubstituteStatus({substituteId, status})
//   substituteFigures({schoolId})
//   closeAdminTask({taskId})

export async function handleUpdateSchoolConfig(
  data: unknown,
  auth: AuthContext | undefined,
  deps: SchoolConfigDeps,
): Promise<UpdateSchoolConfigResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("UpdateSchoolConfigRequest", data);
  const admin = requireAdminAt(caller, request.schoolId);
  return checkResponse("UpdateSchoolConfigResponse", await updateSchoolConfig(deps, admin, request));
}

export async function handleCreateAbsence(
  data: unknown,
  auth: AuthContext | undefined,
  deps: AbsenceReportDeps,
): Promise<CreateAbsenceResponse> {
  const caller = callerFrom(auth);
  const { staffId, comment, ...report } = parseRequest("CreateAbsenceRequest", data);
  const staff = await readDoc("staff", docRef(deps.db, "staff", staffId));
  const admin = requireAdminAt(caller, staff?.data.schoolId ?? "");
  try {
    const response = await reportAbsence(deps, { tenantId: admin.tenantId, staffId }, report, {
      by: admin.staffId,
      source: "admin",
      comment,
    });
    return checkResponse("CreateAbsenceResponse", response);
  } catch (error) {
    if (error instanceof NotStaffError) {
      throw new HttpsError("failed-precondition", "Den ansatte er ikke aktiv.");
    }
    if (error instanceof AbsenceKeyReusedError) {
      throw new HttpsError("invalid-argument", "Denne nøkkelen er allerede brukt på et annet fravær.");
    }
    throw error;
  }
}

export async function handleUpsertSubstitute(
  data: unknown,
  auth: AuthContext | undefined,
  deps: RegisterDeps,
): Promise<UpsertSubstituteResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("UpsertSubstituteRequest", data);
  const admin = requireAdminAt(caller, request.schoolId);
  try {
    return checkResponse("UpsertSubstituteResponse", await upsertSubstitute(deps, admin, request));
  } catch (error) {
    if (error instanceof NotYourSubstituteError) {
      throw new HttpsError("permission-denied", "Bare administrator på skolen kan gjøre dette.");
    }
    throw error;
  }
}

export async function handleSetSubstituteStatus(
  data: unknown,
  auth: AuthContext | undefined,
  deps: RegisterDeps,
): Promise<SetSubstituteStatusResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("SetSubstituteStatusRequest", data);
  const substitute = await readDoc("substitute", docRef(deps.db, "substitute", request.substituteId));
  const sameTenant = substitute !== null && substitute.data.tenantId === caller.tenantId;
  requireAdminAtAny(caller, sameTenant ? substitute.data.schoolIds : []);
  try {
    return checkResponse("SetSubstituteStatusResponse", { changed: await setSubstituteStatus(deps, request) });
  } catch (error) {
    if (error instanceof SubstituteLeftError) {
      throw new HttpsError("failed-precondition", "Vikaren har sluttet.");
    }
    throw error;
  }
}

export async function handleSubstituteFigures(
  data: unknown,
  auth: AuthContext | undefined,
  deps: RegisterDeps,
): Promise<SubstituteFiguresResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("SubstituteFiguresRequest", data);
  const admin = requireAdminAt(caller, request.schoolId);
  return checkResponse("SubstituteFiguresResponse", {
    figures: await substituteFigures(deps, admin.tenantId, request.schoolId),
  });
}

export async function handleCloseAdminTask(
  data: unknown,
  auth: AuthContext | undefined,
  deps: AdminInboxDeps,
): Promise<CloseAdminTaskResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("CloseAdminTaskRequest", data);
  const task = await readDoc("adminTask", docRef(deps.db, "adminTask", request.taskId));
  const admin = requireAdminAt(caller, task?.data.schoolId ?? "");
  return checkResponse("CloseAdminTaskResponse", { closed: await closeAdminTask(deps, admin.staffId, request.taskId) });
}
