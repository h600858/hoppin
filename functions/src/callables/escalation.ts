import { docRef } from "../data/collections";
import { readDoc } from "../data/docs";
import type { AssignManuallyResponse, ResolveEscalationResponse, SendNewWaveResponse } from "../generated/types";
import {
  assignManually,
  type EscalationDeps,
  resolveEscalation,
  sendNewWave,
} from "../services/escalation";
import { type AuthContext, callerFrom, requireAdminAt } from "./auth";
import { checkResponse, parseRequest } from "./request";

// The admin's three answers to an escalation (plan 7.7, step 8B). Admin at
// the shift's school only. The buttons come in admin-web in step 11.
//
//   assignManually({ shiftId, substituteId })   a substitute she has talked to
//   sendNewWave({ shiftId })                     a new, wider wave
//   resolveEscalation({ shiftId, resolution })   solved inside the school

/** The school of the shift, so the admin check can run before anything else. Unknown shifts get the same refusal as other schools. */
async function schoolOf(deps: EscalationDeps, shiftId: string): Promise<string> {
  return (await readDoc("shift", docRef(deps.db, "shift", shiftId)))?.data.schoolId ?? "";
}

export async function handleAssignManually(
  data: unknown,
  auth: AuthContext | undefined,
  deps: EscalationDeps,
): Promise<AssignManuallyResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("AssignManuallyRequest", data);
  const admin = requireAdminAt(caller, await schoolOf(deps, request.shiftId));
  return checkResponse("AssignManuallyResponse", await assignManually(deps, admin, request));
}

export async function handleSendNewWave(
  data: unknown,
  auth: AuthContext | undefined,
  deps: EscalationDeps,
): Promise<SendNewWaveResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("SendNewWaveRequest", data);
  const admin = requireAdminAt(caller, await schoolOf(deps, request.shiftId));
  return checkResponse("SendNewWaveResponse", await sendNewWave(deps, admin, request));
}

export async function handleResolveEscalation(
  data: unknown,
  auth: AuthContext | undefined,
  deps: EscalationDeps,
): Promise<ResolveEscalationResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("ResolveEscalationRequest", data);
  const admin = requireAdminAt(caller, await schoolOf(deps, request.shiftId));
  return checkResponse("ResolveEscalationResponse", { resolved: await resolveEscalation(deps, admin, request) });
}
