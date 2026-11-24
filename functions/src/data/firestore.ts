import { getApps, initializeApp } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";

// The one place firebase-admin is initialised for the deployed functions.
// In the emulator the Functions emulator sets FIRESTORE_EMULATOR_HOST and the
// project ID (demo-innhopp), so initializeApp() needs no arguments.
//
// Handlers never call this themselves. They get the database in their deps
// (like the clock), so tests can pass the test database instead.

let db: Firestore | undefined;

export function defaultDb(): Firestore {
  if (db === undefined) {
    const app = getApps()[0] ?? initializeApp();
    db = getFirestore(app);
  }
  return db;
}
