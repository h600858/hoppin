import { getApps, initializeApp, type App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import type { AuthClaims } from "../generated/types";

// The only things functions do with Firebase Auth: set a login's claims, and
// sign a login out everywhere. Behind an interface, like the clock, so the
// services can be tested with a fake and the emulator alike.

export interface AuthAdmin {
  /** Null removes every custom claim. */
  setClaims(uid: string, claims: AuthClaims | null): Promise<void>;
  /** The login's tokens stop working at the next refresh. */
  revokeSessions(uid: string): Promise<void>;
}

export function firebaseAuthAdmin(app?: App): AuthAdmin {
  const auth = getAuth(app ?? getApps()[0] ?? initializeApp());
  return {
    setClaims: (uid, claims) => auth.setCustomUserClaims(uid, claims),
    revokeSessions: (uid) => auth.revokeRefreshTokens(uid),
  };
}
