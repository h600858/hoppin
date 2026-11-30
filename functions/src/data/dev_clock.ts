import type { Firestore } from "firebase-admin/firestore";
import { type Clock, offsetClock, systemClock } from "../domain/clock";
import { docRef } from "./collections";
import { readDoc } from "./docs";

// Time travel in the emulator (decisions/0012). Waves, deadlines, quiet hours
// and the undo window are about time, and nobody wants to wait until 06:30 to
// test them. `npm run clock -- +9h` stores an offset in devClock/offset, and
// every function adds it to the real time.
//
// Only in demo- projects. In the real project this returns the system clock
// without reading anything, so the offset can never matter there.

export const DEV_CLOCK_DOC = "offset";

export function isDemoProject(projectId: string | undefined): boolean {
  return projectId !== undefined && projectId.startsWith("demo-");
}

/** The clock for one call: the system clock, plus the offset in demo- projects. */
export async function loadClock(db: Firestore, projectId: string | undefined, base: Clock = systemClock): Promise<Clock> {
  if (!isDemoProject(projectId)) {
    return base;
  }
  const stored = await readDoc("devClock", docRef(db, "devClock", DEV_CLOCK_DOC));
  return stored === null || stored.data.offsetMs === 0 ? base : offsetClock(base, stored.data.offsetMs);
}
