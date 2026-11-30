import { randomUUID } from "node:crypto";
import type { Firestore } from "firebase-admin/firestore";
import { docRef } from "../data/collections";
import { readDoc, writeDoc } from "../data/docs";
import { type AnswerPageView, answerState } from "../dispatch/answer_page";
import type { Clock } from "../domain/clock";
import type { ShortLink } from "../generated/types";
import {
  claimShift,
  DeclineRefusedError,
  declineOffer,
  IdempotencyKeyReusedError,
  type SubstituteCaller,
  undoClaim,
} from "./answers";

// What the answer page does (dispatch/answer_page.ts has the page itself).
// The short link stands in for the login: it names the substitute and the
// offer. Every answer goes through the same functions as the app, with the
// same rules: first come first served, the undo window, and the idempotency
// key against double taps (plan 7.6).

export interface AnswerLinkDeps {
  db: Firestore;
  clock: Clock;
}

export type LinkAction = "yes" | "no" | "no_day" | "undo";

export function isLinkAction(value: unknown): value is LinkAction {
  return value === "yes" || value === "no" || value === "no_day" || value === "undo";
}

/** Used when the configuration is missing, as in services/answers.ts. */
const DEFAULT_UNDO_WINDOW_SECONDS = 60;

async function liveLink(db: Firestore, code: string, now: string): Promise<ShortLink | null> {
  const link = await readDoc("shortLink", docRef(db, "shortLink", code));
  return link !== null && Date.parse(now) < Date.parse(link.data.expiresAt) ? link.data : null;
}

/** Everything the page shows, or null when the link does not exist or has run out. */
export async function loadAnswerPage(deps: AnswerLinkDeps, code: string): Promise<AnswerPageView | null> {
  const { db, clock } = deps;
  const now = clock.now().toISOString();
  const link = await liveLink(db, code, now);
  if (link === null) {
    return null;
  }
  const offer = await readDoc("offer", docRef(db, "offer", link.offerId));
  const shift = offer && (await readDoc("shift", docRef(db, "shift", offer.data.shiftId)));
  const [school, config, substitute] = await Promise.all([
    readDoc("school", docRef(db, "school", link.schoolId)),
    readDoc("schoolConfig", docRef(db, "schoolConfig", link.schoolId)),
    readDoc("substitute", docRef(db, "substitute", link.substituteId)),
  ]);
  if (offer === null || shift === null || school === null || substitute === null) {
    return null;
  }
  return {
    schoolName: school.data.name,
    timeZone: school.data.timeZone,
    firstName: substitute.data.name.split(" ")[0]!,
    role: shift.data.role,
    startsAt: shift.data.startsAt,
    endsAt: shift.data.endsAt,
    lessons: shift.data.lessons,
    reasons: offer.data.reasons,
    state: answerState(offer.data, shift.data, now, config?.data.undoWindowSeconds ?? DEFAULT_UNDO_WINDOW_SECONDS),
    formKey: randomUUID(),
    now,
    linkExpiresAt: link.expiresAt,
  };
}

/**
 * One button press. Returns false when the link does not exist or has run
 * out. Answers the rules refuse (too late, already taken, a no after a yes)
 * are not errors: the page shown afterwards tells her how things stand.
 */
export async function answerByLink(
  deps: AnswerLinkDeps,
  code: string,
  action: LinkAction,
  key: string,
): Promise<boolean> {
  const { db, clock } = deps;
  const link = await liveLink(db, code, clock.now().toISOString());
  if (link === null) {
    return false;
  }
  const caller: SubstituteCaller = { tenantId: link.tenantId, substituteId: link.substituteId };
  try {
    switch (action) {
      case "yes":
        await claimShift(deps, caller, { offerId: link.offerId, idempotencyKey: key });
        break;
      case "no":
      case "no_day":
        await declineOffer(deps, caller, {
          offerId: link.offerId,
          reason: action === "no" ? "kan_ikke" : "utilgjengelig_hele_dagen",
        });
        break;
      case "undo":
        await undoClaim(deps, caller, link.offerId);
        break;
    }
  } catch (error) {
    if (!(error instanceof DeclineRefusedError || error instanceof IdempotencyKeyReusedError)) {
      throw error;
    }
  }
  if (action !== "undo") {
    await markUsed(db, code, clock);
  }
  return true;
}

/** The first answer through the link, for the log of what happened. */
async function markUsed(db: Firestore, code: string, clock: Clock): Promise<void> {
  const ref = docRef(db, "shortLink", code);
  await db.runTransaction(async (tx) => {
    const link = await readDoc("shortLink", ref, tx);
    if (link !== null && link.data.usedAt === null) {
      writeDoc(tx, "shortLink", ref, { ...link.data, usedAt: clock.now().toISOString() });
    }
  });
}
