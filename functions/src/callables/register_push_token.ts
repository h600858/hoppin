import type { RegisterPushTokenResponse } from "../generated/types";
import { type PushTokenDeps, registerPushToken } from "../services/push_tokens";
import { type AuthContext, callerFrom } from "./auth";
import { checkResponse, parseRequest } from "./request";

// registerPushToken({ idType, token, platform }): the app tells us where to
// send push (step 9). Any linked user. The owner always comes from the
// login's claims, never from the request.

export async function handleRegisterPushToken(
  data: unknown,
  auth: AuthContext | undefined,
  deps: PushTokenDeps,
): Promise<RegisterPushTokenResponse> {
  const caller = callerFrom(auth);
  const request = parseRequest("RegisterPushTokenRequest", data);
  await registerPushToken(
    deps,
    caller.role === "substitute"
      ? { tenantId: caller.tenantId, personKind: "substitute", personId: caller.substituteId, authUid: caller.uid }
      : { tenantId: caller.tenantId, personKind: "staff", personId: caller.staffId, authUid: caller.uid },
    request,
  );
  return checkResponse("RegisterPushTokenResponse", { ok: true });
}
