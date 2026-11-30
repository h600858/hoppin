import { HttpsError } from "firebase-functions/v2/https";
import type { WithdrawAbsenceResponse } from "../generated/types";
import { withdrawAbsence, type WithdrawAbsenceDeps } from "../services/withdraw_absence";
import { type AuthContext, callerFrom } from "./auth";
import { checkResponse, parseRequest } from "./request";

// withdrawAbsence({absenceId}): the person who is away is back, or an admin
// withdraws for them. Same four steps as the other callables: who is calling,
// check the input, call the service, check the response.

export async function handleWithdrawAbsence(
  data: unknown,
  auth: AuthContext | undefined,
  deps: WithdrawAbsenceDeps,
): Promise<WithdrawAbsenceResponse> {
  const caller = callerFrom(auth);
  if (caller.role !== "staff") {
    throw new HttpsError("permission-denied", "Bare ansatte kan trekke et fravær.");
  }
  const request = parseRequest("WithdrawAbsenceRequest", data);
  const decision = await withdrawAbsence(deps, caller, request.absenceId);
  if (decision.kind === "refuse") {
    throw new HttpsError("permission-denied", "Fant ikke et fravær du kan trekke.");
  }
  return checkResponse("WithdrawAbsenceResponse", { ok: true });
}
