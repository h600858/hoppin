import type { Absence, Instant, Lesson, Role, Shift, TimetableEntry } from "../generated/types";
import { shiftId } from "./ids";
import { isoWeekday, localDateOf, localToInstant, nextDate } from "./local_day";

// The builder: from an absence and the absent person's timetable to the
// shifts that must be filled (plan 5.2, decisions/0010). Pure, so every rule
// is tested without Firestore. services/build_shifts.ts reads the data, calls
// planShiftsForAbsence and writes the result in one transaction.
//
// One shift per local date and role. Its content is the lessons that day,
// sorted by start. Free periods between lessons stay inside the shift: the
// substitute covers the person's day, not single lessons.

/**
 * Longer absences get no shifts. They become a task for the admin instead
 * (long_absence), because long absences are usually solved with a fixed
 * substitute. Counted in local calendar days, first and last day included.
 * If schools turn out to want different limits, this moves to schoolConfigs
 * (decisions/0010, principle 2).
 */
export const MAX_ABSENCE_DAYS = 14;

export interface BuildInput {
  absenceId: string;
  absence: Absence;
  /** The absent person's timetable entries, with document IDs. Others are ignored. */
  timetable: { id: string; data: TimetableEntry }[];
  timeZone: string;
  now: Instant;
}

export interface PlannedShift {
  id: string;
  shift: Shift;
}

export type BuildResult =
  /** Zero or more shifts to create. */
  | { kind: "shifts"; shifts: PlannedShift[] }
  /** Too long: no shifts, a task for the admin. */
  | { kind: "long_absence" }
  /** Nothing to build: the absence is withdrawn, or has no person (a vacant position). */
  | { kind: "nothing"; why: "withdrawn" | "no_staff" };

// ---------------------------------------------------------------------------
// Helpers. Small, pure and tested one by one in shift_builder.test.ts.

/**
 * The local dates the absence touches, first to last. endsAt is exclusive, so
 * an absence that ends at midnight does not touch the next day.
 */
export function localDatesOf(absence: Absence, timeZone: string): string[] {
  const first = localDateOf(absence.startsAt, timeZone);
  const last = localDateOf(new Date(Date.parse(absence.endsAt) - 1).toISOString(), timeZone);
  const dates: string[] = [];
  for (let date = first; date <= last; date = nextDate(date)) {
    dates.push(date);
  }
  return dates;
}

/** Entries for this staff member that apply on the date: right weekday, and valid that day. */
export function entriesOn(
  timetable: BuildInput["timetable"],
  staffId: string,
  date: string,
): BuildInput["timetable"] {
  const weekday = isoWeekday(date);
  return timetable.filter(
    ({ data }) =>
      data.staffId === staffId &&
      data.weekday === weekday &&
      data.validFrom <= date &&
      (data.validTo === null || date <= data.validTo),
  );
}

/** A timetable entry on a date, as a lesson with UTC times. */
export function lessonFrom(entry: BuildInput["timetable"][number], date: string, timeZone: string): Lesson {
  return {
    startsAt: localToInstant(date, entry.data.startTime, timeZone),
    endsAt: localToInstant(date, entry.data.endTime, timeZone),
    className: entry.data.className,
    subject: entry.data.subject,
    grade: entry.data.grade,
    room: entry.data.room,
    timetableEntryId: entry.id,
  };
}

/**
 * Whether a lesson needs a substitute: the absence covers some of it (a
 * lesson that is only partly covered is taken whole, nobody can cover half a
 * lesson), and it has not ended yet. A lesson that has started is included,
 * it is just critical.
 */
export function needsCover(lesson: Lesson, absence: Absence, now: Instant): boolean {
  const start = Date.parse(lesson.startsAt);
  const end = Date.parse(lesson.endsAt);
  const overlaps = start < Date.parse(absence.endsAt) && end > Date.parse(absence.startsAt);
  return overlaps && end > Date.parse(now);
}

/** The shift for one date and role, from its lessons (at least one). */
export function shiftFrom(
  input: BuildInput,
  date: string,
  role: Role,
  lessons: Lesson[],
): PlannedShift {
  const sorted = [...lessons].sort((a, b) => a.startsAt.localeCompare(b.startsAt));
  const { absence } = input;
  return {
    id: shiftId(input.absenceId, date, role),
    shift: {
      tenantId: absence.tenantId,
      schoolId: absence.schoolId,
      absenceId: input.absenceId,
      date,
      startsAt: sorted[0]!.startsAt,
      endsAt: sorted.reduce((latest, l) => (l.endsAt > latest ? l.endsAt : latest), sorted[0]!.endsAt),
      role,
      lessons: sorted,
      // Only an admin sets this for a whole shift. Subjects on the school's
      // list are handled per lesson by the formal_competence filter.
      requiresFormalCompetence: false,
      // Shown to the substitute in the app, never in SMS or push (step 10).
      substituteNote: absence.substituteNote,
      status: "pending",
      deadlineAt: null,
      assignedSubstituteId: null,
      assignedAt: null,
      createdAt: input.now,
    },
  };
}

// ---------------------------------------------------------------------------
// The builder itself.

/**
 * Plans the shifts for an absence.
 *
 * 1. Nothing for a withdrawn absence or one without a person.
 * 2. Longer than MAX_ABSENCE_DAYS local days: long_absence, no shifts.
 * 3. For every local date: the person's entries that day, as lessons, kept
 *    when they need cover. Grouped by role, one shift per role.
 * 4. Sorted by date, then role, so the result is the same every time.
 */
export function planShiftsForAbsence(input: BuildInput): BuildResult {
  const { absence, timeZone, now } = input;
  if(absence.status !== "active") {
    return {kind: "nothing", why: "withdrawn"};
  }
  if(absence.staffId === null) {
    return {kind: "nothing", why: "no_staff"};
  }
  const dates = localDatesOf(absence, timeZone);
  if(dates.length > MAX_ABSENCE_DAYS) {
    return {kind: "long_absence"};
  }
  
  const shifts: PlannedShift[] = [];
  for (const date of dates) {
    const byRoloe = new Map<Role, Lesson[]>();
    for (const entry of entriesOn(input.timetable, absence.staffId, date)) {
      const lesson = lessonFrom(entry, date, timeZone);
      if (needsCover(lesson, absence, now)) {
        const lessons = byRoloe.get(entry.data.role) ?? [];
        lessons.push(lesson);
        byRoloe.set(entry.data.role, lessons);
      }
    }
    for(const [role, lessons] of [...byRoloe.entries()].sort(([a], [b]) => a.localeCompare(b))) {
      shifts.push(shiftFrom(input, date, role, lessons));
    }
  }
  return {kind: "shifts", shifts};
}
