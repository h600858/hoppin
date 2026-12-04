export const SHIFT_STATUSES = [
  "pending",
  "offering",
  "claimed",
  "confirmed",
  "completed",
  "cancelled",
  "escalated",
  "manually_assigned",
  "unfilled",
  "withdrawn",
] as const;

export type ShiftStatus = (typeof SHIFT_STATUSES)[number];

const NEXT: Readonly<Record<ShiftStatus, readonly ShiftStatus[]>> = {
  // manually_assigned: an admin can assign at any time, not only after
  // escalation (step 11B, decisions/0021). Not from claimed: a substitute is
  // taking it right now.
  pending: ["offering", "withdrawn", "manually_assigned"],
  offering: ["claimed", "escalated", "withdrawn", "manually_assigned"],
  claimed: ["confirmed", "offering", "cancelled"],
  confirmed: ["completed"],
  completed: [],
  cancelled: [],
  // offering: a new wave from the escalation. withdrawn: the absence was withdrawn (step 8B).
  escalated: ["offering", "manually_assigned", "unfilled", "withdrawn"],
  manually_assigned: [],
  // Solved inside the school, and then a substitute after all (step 11B).
  unfilled: ["manually_assigned"],
  withdrawn: [],
};

export function canTransitionShift(from: ShiftStatus, to: ShiftStatus): boolean {
  return NEXT[from].includes(to);
}

export function isShiftStatus(value: unknown): value is ShiftStatus {
  return typeof value === "string" && (SHIFT_STATUSES as readonly string[]).includes(value);
}