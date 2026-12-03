import type { Firestore, Transaction } from "firebase-admin/firestore";
import { collection, docRef } from "../data/collections";
import { createDoc, readDoc, readDocs, readQuery, writeDoc } from "../data/docs";
import type { Clock } from "../domain/clock";
import { registeredSubstituteId } from "../domain/ids";
import type {
  SetSubstituteStatusRequest,
  Substitute,
  SubstituteFigures,
  SubstitutePreferences,
  UpsertSubstituteRequest,
  UpsertSubstituteResponse,
} from "../generated/types";

// The substitute register in admin web (step 11A, decisions/0020).
//
//   upsertSubstitute     add a substitute, or change one
//   setSubstituteStatus  pause her, or make her active again
//   substituteFigures    assignments the last 30 days and how often she says
//                        yes, for each substitute at the school
//
// The admin never sets preferences (hers), the login (linked at her first
// sign in) or left (that ends her access and is for the data routines in
// step 12). The police certificate is registered here with its dates. It is
// still a hard filter that nobody can turn off (rule 10).

export interface RegisterDeps {
  db: Firestore;
  clock: Clock;
}

export interface RegisterAdmin {
  tenantId: string;
  staffId: string;
}

/** The substitute is not in the register, or not at the admin's school. */
export class NotYourSubstituteError extends Error {
  constructor() {
    super("No such substitute at this school");
    this.name = "NotYourSubstituteError";
  }
}

/** A substitute who has left keeps that status. */
export class SubstituteLeftError extends Error {
  constructor() {
    super("The substitute has left");
    this.name = "SubstituteLeftError";
  }
}

/** Until she sets her own: every weekday, a normal school day, push and SMS. */
export const DEFAULT_PREFERENCES: SubstitutePreferences = {
  weekdays: [1, 2, 3, 4, 5],
  earliestStart: "07:30",
  latestEnd: "16:00",
  maxDaysPerWeek: 5,
  preferredGrades: [],
  notificationChannel: "both",
};

/** Under this many offers the rate says nothing yet, and the register shows «Ny». */
export const MIN_OFFERS_FOR_RATE = 5;

/**
 * Someone else in the register with the number. Two people on one number
 * cannot both log in (decisions/0011), so it is refused here instead of
 * becoming an ambiguous login later. Substitutes who have left and inactive
 * staff do not count.
 */
async function phoneTaken(
  db: Firestore,
  tx: Transaction,
  phone: string,
  substituteId: string,
): Promise<boolean> {
  const [substitutes, staff] = await Promise.all([
    readQuery("substitute", collection(db, "substitute").where("phone", "==", phone), tx),
    readQuery("staff", collection(db, "staff").where("phone", "==", phone), tx),
  ]);
  return (
    substitutes.some((s) => s.id !== substituteId && s.data.status !== "left") || staff.some((s) => s.data.active)
  );
}

export async function upsertSubstitute(
  deps: RegisterDeps,
  admin: RegisterAdmin,
  request: UpsertSubstituteRequest,
): Promise<UpsertSubstituteResponse> {
  const { db } = deps;
  const { details } = request;
  const certificate = details.qualifications.policeCertificate;
  if (certificate !== null && certificate.expiresOn <= certificate.issuedOn) {
    return { ok: false, refusal: "certificate_dates", substituteId: null };
  }
  const substituteId = request.substituteId ?? registeredSubstituteId(admin.staffId, request.idempotencyKey);
  const ref = docRef(db, "substitute", substituteId);
  const name = details.name.trim();

  return db.runTransaction(async (tx) => {
    const existing = await readDoc("substitute", ref, tx);
    if (request.substituteId !== null) {
      if (
        existing === null ||
        existing.data.tenantId !== admin.tenantId ||
        !existing.data.schoolIds.includes(request.schoolId)
      ) {
        throw new NotYourSubstituteError();
      }
    } else if (existing !== null) {
      // The same key again: she was added the first time.
      return { ok: true, refusal: null, substituteId };
    }
    if (await phoneTaken(db, tx, details.phone, substituteId)) {
      return { ok: false, refusal: "phone_taken", substituteId: null };
    }
    if (existing === null) {
      const substitute: Substitute = {
        tenantId: admin.tenantId,
        schoolIds: [request.schoolId],
        ...details,
        name,
        authUid: null,
        status: "active",
        preferences: DEFAULT_PREFERENCES,
      };
      createDoc(tx, "substitute", ref, substitute);
    } else {
      writeDoc(tx, "substitute", ref, { ...existing.data, ...details, name });
    }
    return { ok: true, refusal: null, substituteId };
  });
}

/** Admin at one of her schools, checked by the callable. Returns false when she already had the status. */
export async function setSubstituteStatus(
  deps: RegisterDeps,
  request: SetSubstituteStatusRequest,
): Promise<boolean> {
  const { db } = deps;
  const ref = docRef(db, "substitute", request.substituteId);
  return db.runTransaction(async (tx) => {
    const substitute = await readDoc("substitute", ref, tx);
    if (substitute === null) {
      throw new NotYourSubstituteError();
    }
    if (substitute.data.status === "left") {
      throw new SubstituteLeftError();
    }
    if (substitute.data.status === request.status) {
      return false;
    }
    writeDoc(tx, "substitute", ref, { ...substitute.data, status: request.status });
    return true;
  });
}

/**
 * The two numbers per substitute at the school, from the nightly statistics.
 * The statistics stay closed to admins (rule in firestore.rules): only these
 * two leave the server. A substitute without statistics yet gets 0 and null.
 */
export async function substituteFigures(
  deps: RegisterDeps,
  tenantId: string,
  schoolId: string,
): Promise<SubstituteFigures[]> {
  const { db } = deps;
  const substitutes = await readQuery(
    "substitute",
    collection(db, "substitute").where("schoolIds", "array-contains", schoolId),
  );
  const mine = substitutes.filter((s) => s.data.tenantId === tenantId);
  const stats = await readDocs(
    db,
    "substituteStats",
    mine.map((s) => docRef(db, "substituteStats", s.id)),
  );
  const statsOf = new Map(stats.map((s) => [s.id, s.data]));
  return mine
    .map((s) => {
      const stat = statsOf.get(s.id);
      const offers = stat?.offersTotal ?? 0;
      return {
        substituteId: s.id,
        assignmentsLast30Days: stat?.assignmentsLast30Days ?? 0,
        acceptRate:
          stat !== undefined && offers >= MIN_OFFERS_FOR_RATE
            ? Math.round((stat.offersAccepted / offers) * 100) / 100
            : null,
      };
    })
    .sort((a, b) => a.substituteId.localeCompare(b.substituteId));
}
