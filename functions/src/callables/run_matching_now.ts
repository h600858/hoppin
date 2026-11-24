import type { RunMatchingNowResponse } from "../generated/types";
import { runMatching, type RunMatchingDeps } from "../services/run_matching";
import { type AuthContext, callerFrom, requireAdminAt } from "./auth";
import { checkResponse, parseRequest } from "./request";

// runMatchingNow({schoolId}): an admin starts the next wave for the school.
// Until the wave tick in step 7 this is the only way matching starts, and it
// stays afterwards as the admin's "run now" button.

export async function handleRunMatchingNow(
  data: unknown,
  auth: AuthContext | undefined,
  deps: RunMatchingDeps,
): Promise<RunMatchingNowResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("RunMatchingNowRequest", data);
  const admin = requireAdminAt(caller, request.schoolId);
  const response = await runMatching(deps, request.schoolId, { actor: "admin", actorId: admin.staffId });
  return checkResponse("RunMatchingNowResponse", response);
}
