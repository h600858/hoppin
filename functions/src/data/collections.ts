import type { CollectionReference, DocumentReference, Firestore } from "firebase-admin/firestore";
import type { SchemaName } from "../schema/validate";

// Where each schema lives in Firestore (decisions/0006). Shift events and
// config versions are subcollections and have their own helpers below.

export type CollectionSchema = Exclude<SchemaName, "shiftEvent" | "configVersion">;

export const COLLECTIONS: Readonly<Record<CollectionSchema, string>> = {
  tenant: "tenants",
  school: "schools",
  schoolConfig: "schoolConfigs",
  staff: "staff",
  substitute: "substitutes",
  substituteStats: "substituteStats",
  timetableEntry: "timetable",
  absence: "absences",
  shift: "shifts",
  offer: "offers",
  assignment: "assignments",
  availability: "availability",
  decision: "decisions",
  escalation: "escalations",
  callResult: "callResults",
  adminTask: "adminTasks",
  devClock: "devClock",
  message: "messages",
  pushToken: "pushTokens",
  shortLink: "shortLinks",
};

export function collection(db: Firestore, name: CollectionSchema): CollectionReference {
  return db.collection(COLLECTIONS[name]);
}

export function docRef(db: Firestore, name: CollectionSchema, id: string): DocumentReference {
  return db.collection(COLLECTIONS[name]).doc(id);
}

/** shifts/{shiftId}/events, written only by transitionShift (rule 4). */
export function shiftEvents(db: Firestore, shiftId: string): CollectionReference {
  return db.collection(COLLECTIONS.shift).doc(shiftId).collection("events");
}

/** schoolConfigs/{schoolId}/versions, written only by updateSchoolConfig (step 11A). */
export function configVersions(db: Firestore, schoolId: string): CollectionReference {
  return db.collection(COLLECTIONS.schoolConfig).doc(schoolId).collection("versions");
}
