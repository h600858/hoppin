import type { DocumentSnapshot } from "firebase-admin/firestore";
import type { AuthAdmin } from "../data/auth_admin";
import { decode } from "../data/codec";
import { claimsUpdates, type Person } from "../domain/claims";

// Keeps a login's claims in step with the register (decisions/0011). The
// triggers onStaffWritten and onSubstituteWritten in index.ts call this with
// the document before and after the change.
//
// New claims reach the app at the next token refresh (within an hour, or at
// once when the app refreshes). A login that loses access is also signed out
// everywhere, so the change takes effect at once.

export async function syncClaims(auth: AuthAdmin, before: Person | null, after: Person | null): Promise<void> {
  for (const update of claimsUpdates(before, after)) {
    await auth.setClaims(update.uid, update.claims);
    if (update.claims === null) {
      await auth.revokeSessions(update.uid);
    }
  }
}

/** A trigger's before or after snapshot as a Person, or null when there is no document. */
export function personFrom(kind: Person["kind"], id: string, snap: DocumentSnapshot | undefined): Person | null {
  if (snap === undefined || !snap.exists) {
    return null;
  }
  return kind === "staff"
    ? { kind, id, data: decode("staff", snap.ref.path, snap.data()) }
    : { kind, id, data: decode("substitute", snap.ref.path, snap.data()) };
}
