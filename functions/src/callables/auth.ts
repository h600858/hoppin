import { HttpsError } from "firebase-functions/v2/https";
import type { AuthClaims, StaffClaims, SubstituteClaims } from "../generated/types";
import { validateAuthClaims } from "../schema/validate";

// Who is calling (decisions/0009). Every callable starts here.
//
// The rights live as custom claims on the Firebase Auth user: tenantId,
// schoolIds, role, staffId or substituteId, and admin. Functions set them at
// first login in step 6. Firestore rules read the same claims, so the app and
// the database agree on who someone is.
//
// The ID token holds more than our claims (iat, sub, phone_number ...), so
// only our keys are picked out before they are validated against AuthClaims.

/** The part of a callable request that says who is calling. */
export interface AuthContext {
  uid: string;
  token: Record<string, unknown>;
}

export type Caller = AuthClaims & { uid: string };

const CLAIM_KEYS = ["tenantId", "schoolIds", "role", "staffId", "substituteId", "admin"] as const;

export function callerFrom(auth: AuthContext | undefined): Caller {
  if (auth === undefined) {
    throw new HttpsError("unauthenticated", "Du må være logget inn.");
  }
  const picked = Object.fromEntries(
    CLAIM_KEYS.filter((key) => auth.token[key] !== undefined).map((key) => [key, auth.token[key]]),
  );
  const result = validateAuthClaims(picked);
  if (!result.ok) {
    throw new HttpsError("permission-denied", "Brukeren har ingen gyldig rolle ennå.");
  }
  return { ...result.value, uid: auth.uid };
}

export function requireSubstitute(caller: Caller): SubstituteClaims & { uid: string } {
  if (caller.role !== "substitute") {
    throw new HttpsError("permission-denied", "Bare vikarer kan svare på forespørsler.");
  }
  return caller;
}

export function requireAdminAt(caller: Caller, schoolId: string): StaffClaims & { uid: string } {
  if (caller.role !== "staff" || !caller.admin || !caller.schoolIds.includes(schoolId)) {
    throw new HttpsError("permission-denied", "Bare administrator på skolen kan gjøre dette.");
  }
  return caller;
}

/** Admin at one or more of these schools, for things that belong to several, like a substitute. */
export function requireAdminAtAny(caller: Caller, schoolIds: readonly string[]): StaffClaims & { uid: string } {
  const at = schoolIds.find((schoolId) => caller.role === "staff" && caller.admin && caller.schoolIds.includes(schoolId));
  return requireAdminAt(caller, at ?? "");
}
