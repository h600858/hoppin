import type { Firestore } from "firebase-admin/firestore";
import type { AuthAdmin } from "../data/auth_admin";
import { collection, docRef } from "../data/collections";
import { createDoc, readDoc, readQuery, writeDoc } from "../data/docs";
import { decideLink, homeSchoolOf, type Person } from "../domain/claims";
import type { Clock } from "../domain/clock";
import { adminTaskId } from "../domain/ids";
import type { LinkAccountResponse } from "../generated/types";

// First login (decisions/0011). The app signs in with phone and code, then
// calls linkAccount. Here:
//   1. find everyone in the register with the login's phone number
//   2. ask decideLink (domain/claims.ts)
//   3. link: write authUid on the person, set the claims
//      reject: remove any claims the login had, and for flere_roller make a
//      task for the admin
// The phone number comes from the verified ID token, never from the app.
//
// Calling it again is harmless, and it is how a login picks up changes. The
// triggers in sync_claims.ts keep the claims right after that.

export interface LinkAccountDeps {
  db: Firestore;
  clock: Clock;
  auth: AuthAdmin;
}

export interface Login {
  uid: string;
  /** E.164, from the verified token. */
  phoneNumber: string;
}

export async function linkAccount(deps: LinkAccountDeps, login: Login): Promise<LinkAccountResponse> {
  const { db, auth } = deps;

  const staff = await readQuery("staff", collection(db, "staff").where("phone", "==", login.phoneNumber));
  const substitutes = await readQuery(
    "substitute",
    collection(db, "substitute").where("phone", "==", login.phoneNumber),
  );
  const people: Person[] = [
    ...staff.map((s): Person => ({ kind: "staff", id: s.id, data: s.data })),
    ...substitutes.map((s): Person => ({ kind: "substitute", id: s.id, data: s.data })),
  ];
  const decision = decideLink(people);

  if (decision.kind === "reject") {
    await auth.setClaims(login.uid, null);
    if (decision.reason === "flere_roller") {
      await recordAmbiguousLogin(deps, decision.people);
    }
    return { ok: false, reason: decision.reason };
  }

  // Write authUid in a transaction, so a change to the person at the same
  // moment is not overwritten with an old copy.
  const { person, claims } = decision;
  await db.runTransaction(async (tx) => {
    if (person.kind === "staff") {
      const ref = docRef(db, "staff", person.id);
      const current = await readDoc("staff", ref, tx);
      if (current !== null && current.data.authUid !== login.uid) {
        writeDoc(tx, "staff", ref, { ...current.data, authUid: login.uid });
      }
    } else {
      const ref = docRef(db, "substitute", person.id);
      const current = await readDoc("substitute", ref, tx);
      if (current !== null && current.data.authUid !== login.uid) {
        writeDoc(tx, "substitute", ref, { ...current.data, authUid: login.uid });
      }
    }
  });
  await auth.setClaims(login.uid, claims);
  return { ok: true, role: claims.role, admin: claims.admin };
}

/** One task per group of people sharing a number, at the first person's school. No phone number on the task. */
async function recordAmbiguousLogin(deps: LinkAccountDeps, people: Person[]): Promise<void> {
  const { db, clock } = deps;
  const [first] = people;
  if (first === undefined) {
    return;
  }
  const ref = docRef(db, "adminTask", adminTaskId(first.id, "ambiguous_login"));
  await db.runTransaction(async (tx) => {
    if ((await readDoc("adminTask", ref, tx)) !== null) {
      return;
    }
    createDoc(tx, "adminTask", ref, {
      tenantId: first.data.tenantId,
      schoolId: homeSchoolOf(first),
      kind: "ambiguous_login",
      status: "open",
      absenceId: null,
      shiftId: null,
      staffId: people.find((p) => p.kind === "staff")?.id ?? null,
      substituteId: people.find((p) => p.kind === "substitute")?.id ?? null,
      escalationId: null,
      createdAt: clock.now().toISOString(),
      resolvedAt: null,
      resolvedBy: null,
    });
  });
}
