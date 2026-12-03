import { HttpsError } from "firebase-functions/v2/https";
import type { ReportAbsenceResponse } from "../generated/types";
import {
  AbsenceKeyReusedError,
  type AbsenceReportDeps,
  NotStaffError,
  reportAbsence,
} from "../services/absence_report";
import { type AuthContext, callerFrom } from "./auth";
import { checkResponse, parseRequest } from "./request";

// reportAbsence({date, lastDate, from, to, substituteNote, idempotencyKey}):
// a staff member reports their own absence (step 10A). The same four steps as
// the other callables: who is calling, check the input, call the service,
// check the response. Who is away comes from the login, never the request.

export async function handleReportAbsence(
  data: unknown,
  auth: AuthContext | undefined,
  deps: AbsenceReportDeps,
): Promise<ReportAbsenceResponse> {
  const caller = callerFrom(auth);
  if (caller.role !== "staff") {
    throw new HttpsError("permission-denied", "Bare ansatte kan melde fravær.");
  }
  const request = parseRequest("ReportAbsenceRequest", data);
  try {
    const response = await reportAbsence(deps, { tenantId: caller.tenantId, staffId: caller.staffId }, request);
    return checkResponse("ReportAbsenceResponse", response);
  } catch (error) {
    if (error instanceof NotStaffError) {
      throw new HttpsError("permission-denied", "Fant deg ikke som aktiv ansatt.");
    }
    if (error instanceof AbsenceKeyReusedError) {
      throw new HttpsError("invalid-argument", "Denne nøkkelen er allerede brukt på et annet fravær.");
    }
    throw error;
  }
}
