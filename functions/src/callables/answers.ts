import { HttpsError } from "firebase-functions/v2/https";
import type { ClaimShiftResponse, DeclineOfferResponse, UndoClaimResponse } from "../generated/types";
import {
  type AnswerDeps,
  claimShift,
  DeclineRefusedError,
  declineOffer,
  IdempotencyKeyReusedError,
  undoClaim,
} from "../services/answers";
import { type AuthContext, callerFrom, requireSubstitute } from "./auth";
import { checkResponse, parseRequest } from "./request";

// The three callables a substitute answers with. Each one:
//   1. finds out who is calling (auth claims, decisions/0009)
//   2. checks the input against callables.json
//   3. calls the service, which does the transaction
//   4. checks the response against callables.json
// The handlers are plain functions, so tests call them with a test database
// and a fixed clock. index.ts wraps them in onCall.

export async function handleClaimShift(
  data: unknown,
  auth: AuthContext | undefined,
  deps: AnswerDeps,
): Promise<ClaimShiftResponse> {
  const caller = requireSubstitute(callerFrom(auth));
  const request = parseRequest("ClaimShiftRequest", data);
  try {
    const response = await claimShift(deps, caller, request);
    return checkResponse("ClaimShiftResponse", response);
  } catch (error) {
    if (error instanceof IdempotencyKeyReusedError) {
      throw new HttpsError("invalid-argument", "Denne nøkkelen er allerede brukt på en annen forespørsel.");
    }
    throw error;
  }
}

export async function handleUndoClaim(
  data: unknown,
  auth: AuthContext | undefined,
  deps: AnswerDeps,
): Promise<UndoClaimResponse> {
  const caller = requireSubstitute(callerFrom(auth));
  const request = parseRequest("UndoClaimRequest", data);
  const ok = await undoClaim(deps, caller, request.offerId);
  return checkResponse("UndoClaimResponse", { ok });
}

export async function handleDeclineOffer(
  data: unknown,
  auth: AuthContext | undefined,
  deps: AnswerDeps,
): Promise<DeclineOfferResponse> {
  const caller = requireSubstitute(callerFrom(auth));
  const request = parseRequest("DeclineOfferRequest", data);
  try {
    await declineOffer(deps, caller, request);
  } catch (error) {
    if (error instanceof DeclineRefusedError) {
      throw error.why === "accepted"
        ? new HttpsError("failed-precondition", "Du har allerede takket ja. Bruk angre, eller si fra til skolen.")
        : new HttpsError("permission-denied", "Fant ingen forespørsel til deg med denne ID-en.");
    }
    throw error;
  }
  return checkResponse("DeclineOfferResponse", { ok: true });
}
