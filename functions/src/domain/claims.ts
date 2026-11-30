import type { AuthClaims, Staff, Substitute } from "../generated/types";

// Who a login is (decisions/0009 and 0011). A login is linked to exactly one
// person in the register, a staff member or a substitute, and gets that
// person's rights as custom claims. Firestore rules and callables read them.
//
// Pure, like the other rules: services/link_account.ts finds the people with
// the login's phone number, asks decideLink, and sets the claims.

/** A person in the register, with the document ID. */
export type Person =
  | { kind: "staff"; id: string; data: Staff }
  | { kind: "substitute"; id: string; data: Substitute };

/**
 * The claims a person's login gets, or null for no access.
 *
 * - Staff: no access when not active. Admin when isSchoolAdmin. One school.
 * - Substitute: no access when the status is left. Paused substitutes can log
 *   in and see their own data; matching leaves them out anyway. Never admin.
 */
export function claimsFor(person: Person): AuthClaims | null {
  if (person.kind === "staff") {
    const staff = person.data;
    if (!staff.active) {
      return null;
    }
    return {
      tenantId: staff.tenantId,
      schoolIds: [staff.schoolId],
      role: "staff",
      staffId: person.id,
      admin: staff.isSchoolAdmin,
    };
  }

  const sub = person.data;
  if (sub.status === "left") {
    return null;
  }
  return {
    tenantId: sub.tenantId,
    schoolIds: [...sub.schoolIds],
    role: "substitute",
    substituteId: person.id,
    admin: false,
  };
}

export type LinkDecision =
  | { kind: "link"; person: Person; claims: AuthClaims }
  | {
      kind: "reject";
      /** The same words as LinkAccountRejected in callables.json. */
      reason: "ikke_registrert" | "ingen_tilgang" | "flere_roller";
      /** For flere_roller: the people who share the number, so the admin can sort it out. */
      people: Person[];
    };

/**
 * Which person a login with this phone number belongs to.
 *
 * Only people with access count: a substitute who has left does not stop a
 * new staff member with the same number from logging in. More than one
 * person with access is not guessed at: the school must decide
 * (open-questions 16, several roles per user).
 */
export function decideLink(withSameNumber: readonly Person[]): LinkDecision {
  if (withSameNumber.length === 0) {
    return { kind: "reject", reason: "ikke_registrert", people: [] };
  }
  const withAccess = withSameNumber
    .map((person) => ({ person, claims: claimsFor(person) }))
    .filter((x): x is { person: Person; claims: AuthClaims } => x.claims !== null);

  if (withAccess.length === 0) {
    return { kind: "reject", reason: "ingen_tilgang", people: [] };
  }
  if (withAccess.length > 1) {
    return { kind: "reject", reason: "flere_roller", people: withAccess.map((x) => x.person) };
  }
  const [only] = withAccess;
  return { kind: "link", person: only!.person, claims: only!.claims };
}

export interface ClaimsUpdate {
  uid: string;
  /** Null removes the claims, and the login is signed out everywhere. */
  claims: AuthClaims | null;
}

/**
 * After a staff or substitute document changed (or was deleted): which
 * logins need new claims. Empty when nothing that matters changed, so the
 * triggers do not touch Auth for every small edit.
 */
export function claimsUpdates(before: Person | null, after: Person | null): ClaimsUpdate[] {
  const beforeUid = before?.data.authUid ?? null;
  const afterUid = after?.data.authUid ?? null;
  const updates: ClaimsUpdate[] = [];

  // The login was moved to another person, or the document was deleted.
  if (beforeUid !== null && beforeUid !== afterUid) {
    updates.push({ uid: beforeUid, claims: null });
  }
  if (afterUid !== null) {
    const claims = after === null ? null : claimsFor(after);
    const unchanged = beforeUid === afterUid && sameClaims(before === null ? null : claimsFor(before), claims);
    if (!unchanged) {
      updates.push({ uid: afterUid, claims });
    }
  }
  return updates;
}

function sameClaims(a: AuthClaims | null, b: AuthClaims | null): boolean {
  return JSON.stringify(a) === JSON.stringify(b);
}

/** The school a person belongs to first, for tasks about them. */
export function homeSchoolOf(person: Person): string {
  return person.kind === "staff" ? person.data.schoolId : person.data.schoolIds[0]!;
}
