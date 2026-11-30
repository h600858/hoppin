import { deleteApp, initializeApp, type App } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { docRef, type CollectionSchema } from "../data/collections";
import { writeDoc } from "../data/docs";
import type { SchemaTypes } from "../schema/validate";
import { readFixture } from "./fixtures";

// Helpers for *.emulator.test.ts. They need a running Firestore emulator:
//   npm run test:emulator:ci     starts one, runs the tests, stops it
//   npm run test:emulator        uses one you have started yourself
//
// Each test file gets its own project ID (demo-innhopp-test-<name>). The
// emulator keeps one database per project, so files that run in parallel
// never empty each other's data. IDs that start with demo- can never reach a
// real Firebase project.

const HOST = process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080";
process.env.FIRESTORE_EMULATOR_HOST = HOST;
const AUTH_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? "127.0.0.1:9099";
process.env.FIREBASE_AUTH_EMULATOR_HOST = AUTH_HOST;

export interface TestDb {
  projectId: string;
  app: App;
  db: Firestore;
  /** Empties the database. Call in beforeEach. */
  clear(): Promise<void>;
  /** Call in afterAll. */
  close(): Promise<void>;
}

export function testDb(name: string): TestDb {
  const projectId = `demo-innhopp-test-${name}`;
  const app: App = initializeApp({ projectId }, projectId);
  const db = getFirestore(app);
  return {
    projectId,
    app,
    db,
    clear: () => clearEmulator(projectId),
    close: () => deleteApp(app),
  };
}

export async function clearEmulator(projectId: string): Promise<void> {
  const url = `http://${HOST}/emulator/v1/projects/${projectId}/databases/(default)/documents`;
  const response = await fetch(url, { method: "DELETE" });
  if (!response.ok) {
    throw new Error(`Could not clear the emulator (${response.status}). Is it running on ${HOST}?`);
  }
}

/** Deletes every user in the Auth emulator for the project. */
export async function clearAuthEmulator(projectId: string): Promise<void> {
  const url = `http://${AUTH_HOST}/emulator/v1/projects/${projectId}/accounts`;
  const response = await fetch(url, { method: "DELETE" });
  if (!response.ok) {
    throw new Error(`Could not clear the Auth emulator (${response.status}). Is it running on ${AUTH_HOST}?`);
  }
}

/** Writes one document through the codec, so test data is validated like real data. */
export async function put<K extends CollectionSchema>(
  db: Firestore,
  name: K,
  id: string,
  data: SchemaTypes[K],
): Promise<void> {
  const batch = db.batch();
  writeDoc(batch, name, docRef(db, name, id), data);
  await batch.commit();
}

const BJORKELIA: [string, CollectionSchema][] = [
  ["tenants", "tenant"],
  ["schools", "school"],
  ["schoolConfigs", "schoolConfig"],
  ["staff", "staff"],
  ["substitutes", "substitute"],
  ["timetable", "timetableEntry"],
];

/** Just tenant, school and configuration: enough for the answer callables. */
export async function seedSchool(db: Firestore): Promise<void> {
  for (const [file, name] of BJORKELIA.slice(0, 3)) {
    const docs = readFixture(`bjorkelia/${file}.json`) as { id: string; data: never }[];
    for (const { id, data } of docs) {
      await put(db, name, id, data);
    }
  }
}

/** The same data as npm run seed: tenant, school, config, staff, substitutes and timetable. */
export async function seedBjorkelia(db: Firestore): Promise<void> {
  const writer = db.bulkWriter();
  for (const [file, name] of BJORKELIA) {
    const docs = readFixture(`bjorkelia/${file}.json`) as { id: string; data: never }[];
    for (const { id, data } of docs) {
      writeDoc(
        { set: (ref, d) => void writer.set(ref, d), create: (ref, d) => void writer.create(ref, d) },
        name,
        docRef(db, name, id),
        data,
      );
    }
  }
  await writer.close();
}
