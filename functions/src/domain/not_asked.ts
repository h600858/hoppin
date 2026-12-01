import type { Decision } from "../generated/types";
import { EXCLUSION_TEXTS } from "../matching";

// "Why was I not asked?" for the substitute's right of access (plan 10,
// myData). Pure. For each recent shift where the engine considered her
// without asking her, the latest wave decides the answer:
//   - excluded by a hard filter: the filter's text, "Er opptatt i tidsrommet"
//   - scored, but not picked: others fitted better in that wave
// Shifts she got an offer for are left out: she was asked.
//
// Only the reason, never the other candidates or their scores.

export const NOT_PICKED = "Andre passet bedre i den runden";

export interface NotAskedEntry {
  shiftId: string;
  decidedAt: string;
  why: string;
}

export function whyNotAsked(
  decisions: readonly Pick<Decision, "shiftId" | "wave" | "createdAt" | "candidates">[],
  substituteId: string,
  offeredShiftIds: ReadonlySet<string>,
): NotAskedEntry[] {
  const latest = new Map<string, Pick<Decision, "shiftId" | "wave" | "createdAt" | "candidates">>();
  for (const decision of decisions) {
    if (offeredShiftIds.has(decision.shiftId)) continue;
    if (!decision.candidates.some((c) => c.substituteId === substituteId)) continue;
    const current = latest.get(decision.shiftId);
    if (current === undefined || decision.wave > current.wave) {
      latest.set(decision.shiftId, decision);
    }
  }
  return [...latest.values()]
    .map((decision) => {
      const me = decision.candidates.find((c) => c.substituteId === substituteId)!;
      return {
        shiftId: decision.shiftId,
        decidedAt: decision.createdAt,
        why: me.excludedBy !== null ? EXCLUSION_TEXTS[me.excludedBy] : NOT_PICKED,
      };
    })
    .sort((a, b) => Date.parse(b.decidedAt) - Date.parse(a.decidedAt) || (a.shiftId < b.shiftId ? -1 : 1));
}
