import type {
  MarkOfferOpenedResponse,
  MyDataResponse,
  RemoveUnavailableResponse,
  SetUnavailableResponse,
  UpdatePreferencesResponse,
} from "../generated/types";
import {
  markOfferOpened,
  myData,
  removeUnavailable,
  type SelfDeps,
  setUnavailable,
  updatePreferences,
} from "../services/substitute_self";
import { type AuthContext, callerFrom, requireSubstitute } from "./auth";
import { checkResponse, parseRequest } from "./request";

// The substitute's own callables (step 9). Substitutes only. Who she is
// always comes from the login's claims, never from the request.

function substituteFrom(auth: AuthContext | undefined) {
  const caller = requireSubstitute(callerFrom(auth));
  return { tenantId: caller.tenantId, substituteId: caller.substituteId };
}

export async function handleMarkOfferOpened(
  data: unknown,
  auth: AuthContext | undefined,
  deps: SelfDeps,
): Promise<MarkOfferOpenedResponse> {
  const caller = substituteFrom(auth);
  const request = parseRequest("MarkOfferOpenedRequest", data);
  await markOfferOpened(deps, caller, request.offerId);
  return checkResponse("MarkOfferOpenedResponse", { ok: true });
}

export async function handleUpdatePreferences(
  data: unknown,
  auth: AuthContext | undefined,
  deps: SelfDeps,
): Promise<UpdatePreferencesResponse> {
  const caller = substituteFrom(auth);
  const request = parseRequest("UpdatePreferencesRequest", data);
  return checkResponse("UpdatePreferencesResponse", await updatePreferences(deps, caller, request.preferences));
}

export async function handleSetUnavailable(
  data: unknown,
  auth: AuthContext | undefined,
  deps: SelfDeps,
): Promise<SetUnavailableResponse> {
  const caller = substituteFrom(auth);
  const request = parseRequest("SetUnavailableRequest", data);
  return checkResponse("SetUnavailableResponse", await setUnavailable(deps, caller, request));
}

export async function handleRemoveUnavailable(
  data: unknown,
  auth: AuthContext | undefined,
  deps: SelfDeps,
): Promise<RemoveUnavailableResponse> {
  const caller = substituteFrom(auth);
  const request = parseRequest("RemoveUnavailableRequest", data);
  return checkResponse("RemoveUnavailableResponse", { removed: await removeUnavailable(deps, caller, request.availabilityId) });
}

export async function handleMyData(data: unknown, auth: AuthContext | undefined, deps: SelfDeps): Promise<MyDataResponse> {
  const caller = substituteFrom(auth);
  parseRequest("MyDataRequest", data ?? {});
  return checkResponse("MyDataResponse", await myData(deps, caller));
}
