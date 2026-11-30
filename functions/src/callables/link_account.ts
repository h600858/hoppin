import { HttpsError } from "firebase-functions/v2/https";
import type { LinkAccountResponse } from "../generated/types";
import { linkAccount, type LinkAccountDeps } from "../services/link_account";
import type { AuthContext } from "./auth";
import { checkResponse, parseRequest } from "./request";

// linkAccount({}): the first thing the app calls after login. Unlike the other
// callables it does not use callerFrom: the login has no claims yet, that is
// what this sets. It only needs a login with a verified phone number.

export async function handleLinkAccount(
  data: unknown,
  auth: AuthContext | undefined,
  deps: LinkAccountDeps,
): Promise<LinkAccountResponse> {
  if (auth === undefined) {
    throw new HttpsError("unauthenticated", "Du må være logget inn.");
  }
  // call() without arguments sends null.
  parseRequest("LinkAccountRequest", data ?? {});
  const phoneNumber = auth.token.phone_number;
  if (typeof phoneNumber !== "string") {
    throw new HttpsError("failed-precondition", "Logg inn med telefonnummeret ditt.");
  }
  const response = await linkAccount(deps, { uid: auth.uid, phoneNumber });
  return checkResponse("LinkAccountResponse", response);
}
