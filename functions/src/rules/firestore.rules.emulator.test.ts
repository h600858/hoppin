import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestContext,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  Timestamp,
  updateDoc,
  where,
} from "firebase/firestore";
import { afterAll, beforeAll, beforeEach, describe, it } from "vitest";
import { assignment, offer } from "../testing/builders";
import { readFixture } from "../testing/fixtures";
import { shift, substitute } from "../testing/matching_builders";

// The contract for firestore.rules (step 4.6). Eirik writes the rules; these
// tests say what they must allow and deny. Every rule has at least one test
// that must succeed and one that must fail.
//
// Principles (CLAUDE.md rule 4, decisions/0009):
//   - Clients never write status, offers, decisions, assignments or events.
//     Functions do, with the admin SDK, which ignores these rules.
//   - Clients write nothing of their own any more. Staff report absences
//     with reportAbsence (step 10A, decisions/0018), and substitutes change
//     their preferences and availability through callables (step 9,
//     decisions/0015), so the schemas check every field.
//   - Reading: everyone sees their own things. Admins see their school.
//     A substitute sees a shift only when they have a sent offer on it or
//     have it, and never anything about other people (open-questions 4).
//
// Who is who comes from the custom claims (AuthClaims in common.schema.json):
//   { tenantId, schoolIds, role: "staff" | "substitute", staffId | substituteId, admin }

let env: RulesTestEnvironment;

// ---------------------------------------------------------------------------
// The people

const KARI = {
  tenantId: "fjellvik",
  schoolIds: ["bjorkelia"],
  role: "substitute",
  substituteId: "sub-kari",
  admin: false,
};
const PER = { ...KARI, substituteId: "sub-per" };
const ANNE = { tenantId: "fjellvik", schoolIds: ["bjorkelia"], role: "staff", staffId: "staff-5a", admin: false };
const REKTOR = { ...ANNE, staffId: "staff-rektor", admin: true };
const NORDLI_ADMIN = { ...ANNE, schoolIds: ["nordli"], staffId: "staff-nordli", admin: true };

type Claims = typeof KARI | typeof ANNE;
/** The Firestore of one test user, as @firebase/rules-unit-testing gives it. */
type Firestore = ReturnType<RulesTestContext["firestore"]>;

const as = (claims: Claims): Firestore => {
  const id = "substituteId" in claims ? claims.substituteId : claims.staffId;
  return env.authenticatedContext(`uid-${id}`, claims).firestore();
};
const anonymous = (): Firestore => env.unauthenticatedContext().firestore();

// ---------------------------------------------------------------------------
// The data, written with the rules switched off. Instants become Timestamps,
// as functions write them (decisions/0006).

type Data = Record<string, unknown>;

const INSTANT = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/;

function withTimestamps(value: unknown): unknown {
  if (typeof value === "string" && INSTANT.test(value)) return Timestamp.fromDate(new Date(value));
  if (Array.isArray(value)) return value.map(withTimestamps);
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, withTimestamps(v)]));
  }
  return value;
}

const firestoreData = (value: unknown): Data => withTimestamps(value) as Data;

function example(name: string, overrides: Data = {}): Data {
  const [first] = (readFixture(`models/${name}.json`) as { valid: Data[] }).valid;
  return { ...first, tenantId: "fjellvik", ...overrides };
}

function bjorkelia(file: string, id: string): Data {
  const docs = readFixture(`bjorkelia/${file}.json`) as { id: string; data: Data }[];
  return docs.find((d) => d.id === id)!.data;
}

const DATA: Record<string, unknown> = {
  "tenants/fjellvik": bjorkelia("tenants", "fjellvik"),
  "tenants/sorby": { ...bjorkelia("tenants", "fjellvik"), name: "Sørby kommune" },
  "schools/bjorkelia": bjorkelia("schools", "bjorkelia"),
  "schools/nordli": { ...bjorkelia("schools", "bjorkelia"), name: "Nordli skole" },
  "schoolConfigs/bjorkelia": bjorkelia("schoolConfigs", "bjorkelia"),
  "schoolConfigs/bjorkelia/versions/2": example("configVersion", { schoolId: "bjorkelia" }),
  "staff/staff-5a": bjorkelia("staff", "staff-5a"),
  "staff/staff-rektor": bjorkelia("staff", "staff-rektor"),
  "substitutes/sub-kari": substitute({ name: "Kari Nes" }),
  "substitutes/sub-per": substitute({ name: "Per Berg" }),
  "substituteStats/sub-kari": example("substituteStats", { substituteId: "sub-kari" }),
  "timetable/tt-1": example("timetableEntry", { staffId: "staff-5a" }),
  "absences/abs-1": example("absence", { staffId: "staff-5a", reportedBy: "staff-5a" }),
  "absences/abs-2": example("absence", { staffId: "staff-6a", reportedBy: "staff-6a" }),
  // s1: Kari has a sent offer. s2: Kari's offer is still queued. s3: no offer
  // to Kari. s4: assigned to Kari by an admin, without an offer.
  "shifts/s1": shift({ absenceId: "abs-1" }),
  "shifts/s2": shift({ absenceId: "abs-2" }),
  "shifts/s3": shift({ absenceId: "abs-2" }),
  "shifts/s4": shift({
    absenceId: "abs-2",
    status: "manually_assigned",
    assignedSubstituteId: "sub-kari",
    assignedAt: "2026-11-19T05:00:00.000Z",
  }),
  "shifts/s1/events/e1": example("shiftEvent", { shiftId: "s1" }),
  "offers/s1_sub-kari": offer({ shiftId: "s1" }),
  "offers/s2_sub-kari": offer({ shiftId: "s2", status: "queued", sentAt: null }),
  "offers/s1_sub-per": offer({ shiftId: "s1", substituteId: "sub-per" }),
  "assignments/s1_sub-kari": assignment(),
  "availability/av-kari": example("availability", { substituteId: "sub-kari", source: "substitute" }),
  "availability/av-kari-admin": example("availability", { substituteId: "sub-kari", source: "admin" }),
  "availability/av-per": example("availability", { substituteId: "sub-per" }),
  "decisions/s1_1": example("decision", { shiftId: "s1" }),
  "escalations/esc-1": example("escalation", { shiftId: "s1" }),
  "callResults/r1": example("callResult"),
  "adminTasks/t1": example("adminTask", { schoolId: "bjorkelia" }),
  "messages/m1": example("message", { recipientId: "sub-kari" }),
  "pushTokens/p1": example("pushToken", { personId: "sub-kari" }),
  "shortLinks/K7m2pQx4": example("shortLink", { substituteId: "sub-kari" }),
};

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-innhopp-test-rules",
    firestore: {
      // npm scripts run from functions/, so the rules file is one level up
      rules: readFileSync(resolve(process.cwd(), "../firestore.rules"), "utf8"),
      host: "127.0.0.1",
      port: 8080,
    },
  });
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    for (const [path, data] of Object.entries(DATA)) {
      await setDoc(doc(db, path), firestoreData(data));
    }
  });
});

const read = (db: Firestore, path: string) => getDoc(doc(db, path));

// ---------------------------------------------------------------------------

describe("nobody without login", () => {
  it("reads or writes anything", async () => {
    await assertFails(read(anonymous(), "schools/bjorkelia"));
    await assertFails(read(anonymous(), "offers/s1_sub-kari"));
    await assertFails(setDoc(doc(anonymous(), "absences/x"), { tenantId: "fjellvik" }));
  });
});

describe("tenants and schools", () => {
  it("are readable for users in the tenant and at the school", async () => {
    await assertSucceeds(read(as(KARI), "tenants/fjellvik"));
    await assertSucceeds(read(as(ANNE), "schools/bjorkelia"));
  });

  it("are not readable from another tenant or another school", async () => {
    await assertFails(read(as(KARI), "tenants/sorby"));
    await assertFails(read(as(ANNE), "schools/nordli"));
  });

  it("are never written by clients", async () => {
    await assertFails(updateDoc(doc(as(REKTOR), "schools/bjorkelia"), { name: "Nytt navn" }));
  });
});

describe("schoolConfigs", () => {
  it("are readable for the school's admin", async () => {
    await assertSucceeds(read(as(REKTOR), "schoolConfigs/bjorkelia"));
  });

  it("are not readable for other staff, substitutes or admins at other schools", async () => {
    await assertFails(read(as(ANNE), "schoolConfigs/bjorkelia"));
    await assertFails(read(as(KARI), "schoolConfigs/bjorkelia"));
    await assertFails(read(as(NORDLI_ADMIN), "schoolConfigs/bjorkelia"));
  });

  it("are never written by clients, not even the admin (changes go through updateSchoolConfig, step 11A)", async () => {
    await assertFails(updateDoc(doc(as(REKTOR), "schoolConfigs/bjorkelia"), { dispatchEnabled: false }));
  });

  it("the version log is readable for the school's admin only, and never written by clients", async () => {
    await assertSucceeds(read(as(REKTOR), "schoolConfigs/bjorkelia/versions/2"));
    await assertFails(read(as(ANNE), "schoolConfigs/bjorkelia/versions/2"));
    await assertFails(read(as(NORDLI_ADMIN), "schoolConfigs/bjorkelia/versions/2"));
    await assertFails(setDoc(doc(as(REKTOR), "schoolConfigs/bjorkelia/versions/3"), { reason: "x" }));
  });
});

describe("staff", () => {
  it("can read themselves, and the admin can read the school's staff", async () => {
    await assertSucceeds(read(as(ANNE), "staff/staff-5a"));
    await assertSucceeds(read(as(REKTOR), "staff/staff-5a"));
  });

  it("cannot read colleagues, and admins at other schools cannot read them", async () => {
    await assertFails(read(as(ANNE), "staff/staff-rektor"));
    await assertFails(read(as(NORDLI_ADMIN), "staff/staff-5a"));
    await assertFails(read(as(KARI), "staff/staff-5a"));
  });
});

describe("substitutes", () => {
  it("can read their own profile, and admins at their schools can too", async () => {
    await assertSucceeds(read(as(KARI), "substitutes/sub-kari"));
    await assertSucceeds(read(as(REKTOR), "substitutes/sub-kari"));
  });

  it("cannot read each other, and ordinary staff cannot read them", async () => {
    await assertFails(read(as(KARI), "substitutes/sub-per"));
    await assertFails(read(as(ANNE), "substitutes/sub-kari"));
    await assertFails(read(as(NORDLI_ADMIN), "substitutes/sub-kari"));
  });

  it("cannot write anything, also not their own preferences: that goes through updatePreferences (step 9)", async () => {
    const preferences = { ...substitute().preferences, maxDaysPerWeek: 3 };
    const qualifications = { ...substitute().qualifications, teacherEducation: false };
    await assertFails(updateDoc(doc(as(KARI), "substitutes/sub-kari"), { preferences }));
    await assertFails(updateDoc(doc(as(KARI), "substitutes/sub-kari"), { name: "Kari Nesheim" }));
    await assertFails(updateDoc(doc(as(KARI), "substitutes/sub-kari"), { status: "left" }));
    await assertFails(updateDoc(doc(as(KARI), "substitutes/sub-kari"), { preferences, qualifications }));
    await assertFails(updateDoc(doc(as(PER), "substitutes/sub-kari"), { preferences }));
    await assertFails(setDoc(doc(as(KARI), "substitutes/sub-ny"), firestoreData(substitute())));
    await assertFails(deleteDoc(doc(as(KARI), "substitutes/sub-kari")));
  });
});

describe("substituteStats", () => {
  it("are readable for the substitute they are about (innsyn)", async () => {
    await assertSucceeds(read(as(KARI), "substituteStats/sub-kari"));
  });

  it("are not readable for anyone else, and never written by clients", async () => {
    await assertFails(read(as(PER), "substituteStats/sub-kari"));
    await assertFails(read(as(REKTOR), "substituteStats/sub-kari"));
    await assertFails(updateDoc(doc(as(KARI), "substituteStats/sub-kari"), { offersTotal: 0 }));
  });
});

describe("timetable", () => {
  it("is readable for staff at the school", async () => {
    await assertSucceeds(read(as(ANNE), "timetable/tt-1"));
  });

  it("is not readable for substitutes or staff at other schools", async () => {
    await assertFails(read(as(KARI), "timetable/tt-1"));
    await assertFails(read(as(NORDLI_ADMIN), "timetable/tt-1"));
  });
});

describe("absences", () => {
  const newAbsence = (overrides: Data = {}) =>
    firestoreData({
      tenantId: "fjellvik",
      schoolId: "bjorkelia",
      staffId: "staff-5a",
      startsAt: "2026-11-20T07:00:00.000Z",
      endsAt: "2026-11-20T14:00:00.000Z",
      comment: null,
      substituteNote: null,
      source: "staff",
      status: "active",
      reportedAt: "2026-11-19T19:00:00.000Z",
      reportedBy: "staff-5a",
      ...overrides,
    });
  const report = (claims: Claims, overrides: Data = {}) => setDoc(doc(as(claims), "absences/new"), newAbsence(overrides));

  it("are never created by clients, not even their own (reportAbsence is a callable)", async () => {
    await assertFails(report(ANNE));
    await assertFails(report(ANNE, { comment: "Lege kl. 10" }));
    await assertFails(report(KARI));
  });

  it("are never changed or deleted by clients (withdrawAbsence is a callable)", async () => {
    await assertFails(updateDoc(doc(as(ANNE), "absences/abs-1"), { status: "withdrawn" }));
    await assertFails(deleteDoc(doc(as(ANNE), "absences/abs-1")));
  });

  it("the one who is away can list their own absences, and the shifts of one", async () => {
    await assertSucceeds(getDocs(query(collection(as(ANNE), "absences"), where("staffId", "==", "staff-5a"))));
    await assertSucceeds(getDocs(query(collection(as(ANNE), "shifts"), where("absenceId", "==", "abs-1"))));
    await assertFails(getDocs(query(collection(as(ANNE), "absences"), where("staffId", "==", "staff-6a"))));
    await assertFails(getDocs(query(collection(as(ANNE), "shifts"), where("absenceId", "==", "abs-2"))));
  });

  it("are readable for the one who is away and for the admin", async () => {
    await assertSucceeds(read(as(ANNE), "absences/abs-1"));
    await assertSucceeds(read(as(REKTOR), "absences/abs-2"));
  });

  it("are never readable for colleagues or substitutes (rule 11)", async () => {
    await assertFails(read(as(ANNE), "absences/abs-2"));
    await assertFails(read(as(KARI), "absences/abs-1"));
  });
});

describe("shifts", () => {
  it("a substitute sees a shift with a sent offer to them, or assigned to them", async () => {
    await assertSucceeds(read(as(KARI), "shifts/s1"));
    await assertSucceeds(read(as(KARI), "shifts/s4"));
  });

  it("a substitute does not see shifts with a queued offer or no offer", async () => {
    await assertFails(read(as(KARI), "shifts/s2"));
    await assertFails(read(as(KARI), "shifts/s3"));
    await assertFails(read(as(PER), "shifts/s4"));
  });

  it("staff see the shifts made from their own absence, admins see all at the school", async () => {
    await assertSucceeds(read(as(ANNE), "shifts/s1"));
    await assertSucceeds(read(as(REKTOR), "shifts/s3"));
  });

  it("staff do not see other people's shifts, and admins at other schools see nothing", async () => {
    await assertFails(read(as(ANNE), "shifts/s2"));
    await assertFails(read(as(NORDLI_ADMIN), "shifts/s1"));
  });

  it("are never written by clients (rule 4)", async () => {
    await assertFails(updateDoc(doc(as(KARI), "shifts/s1"), { status: "claimed", assignedSubstituteId: "sub-kari" }));
    await assertFails(updateDoc(doc(as(REKTOR), "shifts/s1"), { status: "withdrawn" }));
    await assertFails(setDoc(doc(as(REKTOR), "shifts/new"), firestoreData(shift())));
  });
});

describe("shift events", () => {
  it("are readable for the school's admin", async () => {
    await assertSucceeds(read(as(REKTOR), "shifts/s1/events/e1"));
  });

  it("are not readable for staff or substitutes, and never written by clients", async () => {
    await assertFails(read(as(ANNE), "shifts/s1/events/e1"));
    await assertFails(read(as(KARI), "shifts/s1/events/e1"));
    await assertFails(setDoc(doc(as(REKTOR), "shifts/s1/events/e2"), { to: "claimed" }));
  });
});

describe("offers", () => {
  it("a substitute reads their own sent offers, one by one or as a list", async () => {
    await assertSucceeds(read(as(KARI), "offers/s1_sub-kari"));
    const mine = query(
      collection(as(KARI), "offers"),
      where("substituteId", "==", "sub-kari"),
      where("status", "in", ["sent", "accepted"]),
    );
    await assertSucceeds(getDocs(mine));
  });

  it("a substitute does not see queued offers, or anyone else's", async () => {
    await assertFails(read(as(KARI), "offers/s2_sub-kari"));
    await assertFails(read(as(KARI), "offers/s1_sub-per"));
    // Without a status filter the list could contain a queued offer, so it is refused.
    await assertFails(getDocs(query(collection(as(KARI), "offers"), where("substituteId", "==", "sub-kari"))));
  });

  it("the admin reads the school's offers, other staff do not", async () => {
    await assertSucceeds(read(as(REKTOR), "offers/s1_sub-per"));
    await assertFails(read(as(ANNE), "offers/s1_sub-kari"));
  });

  it("are never written by clients: answers go through claimShift and declineOffer", async () => {
    await assertFails(updateDoc(doc(as(KARI), "offers/s1_sub-kari"), { status: "accepted" }));
    await assertFails(setDoc(doc(as(KARI), "offers/s3_sub-kari"), firestoreData(offer({ shiftId: "s3" }))));
  });
});

describe("assignments", () => {
  it("are readable for the substitute and the school's admin", async () => {
    await assertSucceeds(read(as(KARI), "assignments/s1_sub-kari"));
    await assertSucceeds(read(as(REKTOR), "assignments/s1_sub-kari"));
  });

  it("are not readable for others, and never written by clients", async () => {
    await assertFails(read(as(PER), "assignments/s1_sub-kari"));
    await assertFails(read(as(ANNE), "assignments/s1_sub-kari"));
    await assertFails(updateDoc(doc(as(REKTOR), "assignments/s1_sub-kari"), { attended: true }));
  });
});

describe("availability", () => {
  const mine = (overrides: Data = {}) =>
    firestoreData({
      tenantId: "fjellvik",
      substituteId: "sub-kari",
      kind: "unavailable",
      startsAt: "2026-11-23T07:00:00.000Z",
      endsAt: "2026-11-23T15:00:00.000Z",
      source: "substitute",
      createdAt: "2026-11-19T19:00:00.000Z",
      ...overrides,
    });
  const add = (claims: Claims, overrides: Data = {}) => setDoc(doc(as(claims), "availability/new"), mine(overrides));

  it("a substitute reads their own", async () => {
    await assertSucceeds(read(as(KARI), "availability/av-kari"));
  });

  it("a substitute cannot add or remove even their own: that goes through setUnavailable (step 9)", async () => {
    await assertFails(add(KARI));
    await assertFails(deleteDoc(doc(as(KARI), "availability/av-kari")));
  });

  it("a substitute cannot touch anyone else's, or what the admin set", async () => {
    await assertFails(read(as(KARI), "availability/av-per"));
    await assertFails(add(KARI, { substituteId: "sub-per" }));
    await assertFails(add(KARI, { source: "admin" }));
    await assertFails(add(KARI, { tenantId: "sorby" }));
    await assertFails(add(KARI, { reason: "tannlege" }));
    await assertFails(add(KARI, { endsAt: "2026-11-23T06:00:00.000Z" }));
    await assertFails(deleteDoc(doc(as(KARI), "availability/av-kari-admin")));
  });

  it("is changed by deleting and adding, never by update", async () => {
    await assertFails(updateDoc(doc(as(KARI), "availability/av-kari"), { kind: "available" }));
  });

  it("staff cannot add availability for substitutes", async () => {
    await assertFails(add(REKTOR, { source: "admin" }));
  });
});

describe("decisions and escalations", () => {
  it("are readable for the school's admin (rule 8: every run can be explained)", async () => {
    await assertSucceeds(read(as(REKTOR), "decisions/s1_1"));
    await assertSucceeds(read(as(REKTOR), "escalations/esc-1"));
  });

  it("are not readable for staff or substitutes, and never written by clients", async () => {
    await assertFails(read(as(ANNE), "decisions/s1_1"));
    await assertFails(read(as(KARI), "decisions/s1_1"));
    await assertFails(read(as(KARI), "escalations/esc-1"));
    await assertFails(setDoc(doc(as(REKTOR), "decisions/s1_2"), { shiftId: "s1" }));
  });
});

describe("adminTasks", () => {
  it("are readable for the school's admin", async () => {
    await assertSucceeds(read(as(REKTOR), "adminTasks/t1"));
  });

  it("are not readable for staff, substitutes or admins at other schools, and never written by clients", async () => {
    await assertFails(read(as(ANNE), "adminTasks/t1"));
    await assertFails(read(as(KARI), "adminTasks/t1"));
    await assertFails(read(as(NORDLI_ADMIN), "adminTasks/t1"));
    await assertFails(updateDoc(doc(as(REKTOR), "adminTasks/t1"), { status: "done" }));
  });
});

describe("callResults", () => {
  it("are for functions only", async () => {
    await assertFails(read(as(REKTOR), "callResults/r1"));
    await assertFails(read(as(KARI), "callResults/r1"));
    await assertFails(setDoc(doc(as(KARI), "callResults/r2"), { ok: true }));
  });
});

describe("messages, pushTokens and shortLinks", () => {
  // Phone numbers, device IDs and the codes that stand in for a login: for
  // functions only, also for the person they belong to (step 8).
  it.each(["messages/m1", "pushTokens/p1", "shortLinks/K7m2pQx4"])("%s is closed to everyone", async (path) => {
    await assertFails(read(as(KARI), path));
    await assertFails(read(as(REKTOR), path));
    await assertFails(setDoc(doc(as(KARI), path), { ok: true }));
  });
});

describe("the lists admin web reads (step 11B)", () => {
  // Every query names the school, so the rules can prove that it returns only
  // what the admin may read. The same query from someone else is refused.
  const lists = (db: Firestore) => ({
    shifts: query(collection(db, "shifts"), where("schoolId", "==", "bjorkelia"), where("date", "==", "2026-11-19")),
    offers: query(collection(db, "offers"), where("schoolId", "==", "bjorkelia"), where("shiftId", "==", "s1")),
    escalations: query(
      collection(db, "escalations"),
      where("schoolId", "==", "bjorkelia"),
      where("resolvedAt", "==", null),
    ),
    tasks: query(collection(db, "adminTasks"), where("schoolId", "==", "bjorkelia"), where("status", "==", "open")),
    staff: query(collection(db, "staff"), where("schoolId", "==", "bjorkelia")),
    substitutes: query(
      collection(db, "substitutes"),
      where("tenantId", "==", "fjellvik"),
      where("schoolIds", "array-contains", "bjorkelia"),
    ),
    events: query(collection(db, "shifts/s1/events")),
  });

  it.each(["shifts", "offers", "escalations", "tasks", "staff", "substitutes", "events"] as const)(
    "%s are listed for the school's admin",
    async (name) => {
      await assertSucceeds(getDocs(lists(as(REKTOR))[name]));
    },
  );

  it.each(["shifts", "offers", "escalations", "tasks", "staff", "substitutes", "events"] as const)(
    "%s are not listed for an admin at another school, or for staff",
    async (name) => {
      await assertFails(getDocs(lists(as(NORDLI_ADMIN))[name]));
      await assertFails(getDocs(lists(as(ANNE))[name]));
    },
  );

  it("the school, its config and one absence can be read by the admin", async () => {
    await assertSucceeds(read(as(REKTOR), "schools/bjorkelia"));
    await assertSucceeds(read(as(REKTOR), "schoolConfigs/bjorkelia"));
    await assertSucceeds(read(as(REKTOR), "absences/abs-2"));
  });
});

describe("everything else", () => {
  it("is closed", async () => {
    await assertFails(read(as(REKTOR), "unknown/x"));
    await assertFails(setDoc(doc(as(REKTOR), "unknown/x"), { a: 1 }));
  });
});
