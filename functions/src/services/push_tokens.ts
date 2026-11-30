import type { Firestore } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { type Doc, readDoc, readQuery, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import { sha256 } from "../domain/ids";
import type { PushToken, RegisterPushTokenRequest } from "../generated/types";
import type { PushDevice } from "../dispatch/gateways";

// Push devices (step 8). The app registers its FCM ID after login (step 9),
// the dispatcher reads them to send, and removes the ones FCM says are gone.
//
// The document ID is the hash of the device ID: the same phone registering
// again updates its own document, and a phone that changes hands moves to
// the new owner instead of getting messages for two people.

export interface PushTokenDeps {
  db: Firestore;
  clock: Clock;
}

/** Who owns the device, from the caller's claims. */
export interface DeviceOwner {
  tenantId: string;
  personKind: PushToken["personKind"];
  personId: string;
  authUid: string;
}

export function pushTokenId(token: string): string {
  return sha256(token);
}

export async function registerPushToken(
  deps: PushTokenDeps,
  owner: DeviceOwner,
  request: RegisterPushTokenRequest,
): Promise<void> {
  const { db, clock } = deps;
  const ref = docRef(db, "pushToken", pushTokenId(request.token));
  await db.runTransaction(async (tx) => {
    const now = clock.now().toISOString();
    const existing = await readDoc("pushToken", ref, tx);
    writeDoc(tx, "pushToken", ref, {
      ...owner,
      idType: request.idType,
      token: request.token,
      platform: request.platform,
      createdAt: existing !== null && existing.data.authUid === owner.authUid ? existing.data.createdAt : now,
      updatedAt: now,
    });
  });
}

/** Firestore allows at most 30 values in an "in" filter. */
const IN_LIMIT = 30;

/** The registered devices of each person, by personId. */
export async function devicesOf(
  db: Firestore,
  personKind: PushToken["personKind"],
  personIds: readonly string[],
): Promise<Map<string, Doc<PushToken>[]>> {
  const result = new Map<string, Doc<PushToken>[]>();
  const ids = [...new Set(personIds)];
  for (let i = 0; i < ids.length; i += IN_LIMIT) {
    const chunk = ids.slice(i, i + IN_LIMIT);
    const docs = await readQuery(
      "pushToken",
      collection(db, "pushToken").where("personKind", "==", personKind).where("personId", "in", chunk),
    );
    for (const doc of docs) {
      result.set(doc.data.personId, [...(result.get(doc.data.personId) ?? []), doc]);
    }
  }
  return result;
}

export function asDevices(tokens: readonly Doc<PushToken>[]): PushDevice[] {
  return tokens.map((t) => ({ idType: t.data.idType, token: t.data.token }));
}

/** Removes devices FCM says will never get a message again. */
export async function removeDevices(db: Firestore, devices: readonly PushDevice[]): Promise<void> {
  for (const device of devices) {
    await docRef(db, "pushToken", pushTokenId(device.token)).delete();
  }
}
