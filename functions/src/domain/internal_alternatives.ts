import type { InternalAlternative, Shift, Staff, TimetableEntry } from "../generated/types";
import { isoWeekday, localToInstant } from "./local_day";

// Staff at the school who could take some of the lessons themselves (plan
// 7.7, "alternative løsninger"): people in the same role who teach that day,
// but nothing in a lesson's time, and are not away themselves. Pure.
//
// Only people who teach that day: the timetable shows they are at school.
// Someone with no lessons at all may be part time, off, or the principal.
//
// This is a hint for the admin, not a decision. The timetable does not know
// about meetings, breaks duty or planning time, so the admin asks first.
// Merged groups and substitutes from other schools come later.

export interface AlternativesInput {
  shift: Pick<Shift, "role" | "date" | "lessons">;
  timeZone: string;
  /** Everyone at the school. */
  staff: readonly { id: string; data: Pick<Staff, "role" | "active"> }[];
  /** The school's timetable. */
  timetable: readonly Pick<TimetableEntry, "staffId" | "weekday" | "startTime" | "endTime" | "validFrom" | "validTo">[];
  /** The person this shift covers, and anyone else away that day. */
  awayStaffIds: readonly string[];
}

export const MAX_ALTERNATIVES = 5;

function overlaps(aStart: string, aEnd: string, bStart: string, bEnd: string): boolean {
  return Date.parse(aStart) < Date.parse(bEnd) && Date.parse(bStart) < Date.parse(aEnd);
}

export function internalAlternatives(input: AlternativesInput): InternalAlternative[] {
  const { shift, timeZone } = input;
  if (shift.lessons.length === 0) {
    return [];
  }
  const weekday = isoWeekday(shift.date);
  const away = new Set(input.awayStaffIds);

  // Each person's teaching that day, as instants.
  const busy = new Map<string, { startsAt: string; endsAt: string }[]>();
  for (const entry of input.timetable) {
    const valid = entry.weekday === weekday && entry.validFrom <= shift.date && (entry.validTo === null || shift.date <= entry.validTo);
    if (!valid) continue;
    busy.set(entry.staffId, [
      ...(busy.get(entry.staffId) ?? []),
      {
        startsAt: localToInstant(shift.date, entry.startTime, timeZone),
        endsAt: localToInstant(shift.date, entry.endTime, timeZone),
      },
    ]);
  }

  return input.staff
    .filter(
      (person) =>
        person.data.active && person.data.role === shift.role && !away.has(person.id) && busy.has(person.id),
    )
    .map((person): InternalAlternative => {
      const periods = busy.get(person.id) ?? [];
      const freeLessons = shift.lessons.filter(
        (lesson) => !periods.some((p) => overlaps(p.startsAt, p.endsAt, lesson.startsAt, lesson.endsAt)),
      ).length;
      return { staffId: person.id, freeLessons, allLessons: freeLessons === shift.lessons.length };
    })
    .filter((alternative) => alternative.freeLessons > 0)
    .sort(
      (a, b) =>
        Number(b.allLessons) - Number(a.allLessons) ||
        b.freeLessons - a.freeLessons ||
        (a.staffId < b.staffId ? -1 : a.staffId > b.staffId ? 1 : 0),
    )
    .slice(0, MAX_ALTERNATIVES);
}
