import type { Lesson, SchoolConfig, Shift, Substitute } from "../generated/types";
import type { Candidate, MatchingConfig, MatchingInput, ShiftToFill } from "../matching/types";
import { readFixture } from "./fixtures";

// Builders for matching tests. Each returns a valid object that passes every
// hard filter, so a test only spells out what it changes.

/** Thursday 19 November 2026, 06:00 local time. */
export const NOW = "2026-11-19T05:00:00.000Z";

/** The Bjørkelia configuration, the same as the seed. */
export function config(): MatchingConfig {
  const [doc] = readFixture("bjorkelia/schoolConfigs.json") as { data: SchoolConfig }[];
  const { version, weights, filters, waves } = structuredClone(doc!.data);
  return { version, weights, filters, waves };
}

/** The lesson fields a test most often changes, for a shift with one lesson. */
export type LessonOverrides = Partial<Pick<Lesson, "className" | "subject" | "grade" | "room">>;

/**
 * 5A mathematics, Thursday 08:30 to 10:00 local time, as one lesson.
 *
 * For a shift with one lesson, pass className, subject, grade or room right
 * here, and the lesson follows the shift's startsAt and endsAt:
 *   shift({ className: "5B", endsAt: "..." })
 * For several lessons, pass lessons (see lesson()) and startsAt and endsAt
 * that span them.
 */
export function shift(overrides: Partial<Shift> & LessonOverrides = {}): Shift {
  const { className, subject, grade, room, ...shiftOverrides } = overrides;
  const base: Shift = {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    absenceId: "abs-1",
    date: "2026-11-19",
    startsAt: "2026-11-19T07:30:00.000Z",
    endsAt: "2026-11-19T09:00:00.000Z",
    role: "laerer",
    lessons: [],
    requiresFormalCompetence: false,
    substituteNote: null,
    status: "offering",
    deadlineAt: null,
    assignedSubstituteId: null,
    assignedAt: null,
    createdAt: "2026-11-18T19:00:00.000Z",
    ...shiftOverrides,
  };
  if (shiftOverrides.lessons === undefined) {
    base.lessons = [
      lesson({
        startsAt: base.startsAt,
        endsAt: base.endsAt,
        ...(className !== undefined && { className }),
        ...(subject !== undefined && { subject }),
        ...(grade !== undefined && { grade }),
        ...(room !== undefined && { room }),
      }),
    ];
  }
  return base;
}

/** 5A mathematics 08:30 to 10:00 local time, from timetable entry tt-1. */
export function lesson(overrides: Partial<Lesson> = {}): Lesson {
  return {
    startsAt: "2026-11-19T07:30:00.000Z",
    endsAt: "2026-11-19T09:00:00.000Z",
    className: "5A",
    subject: "matematikk",
    grade: 5,
    room: null,
    timetableEntryId: "tt-1",
    ...overrides,
  };
}

export function toFill(id: string, overrides: Partial<Omit<ShiftToFill, "id">> = {}): ShiftToFill {
  return { id, shift: shift(), wave: 1, alreadyAskedSubstituteIds: [], ...overrides };
}

/** A qualified, active teacher who teaches mathematics on grades 1 to 7. */
export function substitute(overrides: Partial<Substitute> = {}): Substitute {
  return {
    tenantId: "fjellvik",
    schoolIds: ["bjorkelia"],
    name: "Test Vikar",
    phone: "+4700000999",
    email: null,
    authUid: null,
    status: "active",
    roles: ["laerer"],
    qualifications: {
      teacherEducation: true,
      certificates: [],
      teachingSubjects: [{ subject: "matematikk", grades: [1, 2, 3, 4, 5, 6, 7], level: 3 }],
      policeCertificate: { issuedOn: "2024-06-14", expiresOn: "2029-06-14" },
    },
    preferences: {
      weekdays: [1, 2, 3, 4, 5],
      earliestStart: "08:00",
      latestEnd: "16:00",
      maxDaysPerWeek: 5,
      preferredGrades: [],
      notificationChannel: "push",
    },
    classBlocks: [],
    ...overrides,
  };
}

export function candidate(id: string, overrides: Partial<Omit<Candidate, "id">> = {}): Candidate {
  return { id, substitute: substitute(), stats: null, busy: [], openOfferShiftIds: [], ...overrides };
}

export function input(overrides: Partial<MatchingInput> = {}): MatchingInput {
  return {
    now: NOW,
    timeZone: "Europe/Oslo",
    config: config(),
    shifts: [toFill("shift-1")],
    candidates: [candidate("sub-1")],
    ...overrides,
  };
}
