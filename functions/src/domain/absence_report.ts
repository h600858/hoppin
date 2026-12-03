import type { AbsenceRefusal, Instant, ReportAbsenceRequest } from "../generated/types";
import { daysInclusive, localToInstant, nextDate } from "./local_day";
import { MAX_ABSENCE_DAYS } from "./shift_builder";

// What a staff member reports in the app, made into the absence's period
// (step 10A, decisions/0018). Pure: reportAbsence in services/absence_report.ts
// reads the school's time zone and the clock, and writes what this returns.
//
// The report is in the school's local time:
//   date      the first day
//   lastDate  the last day, or null for one day
//   from      the start on the first day, or null for midnight
//   to        the end on the last day, or null for the end of that day
//
// So whole days have from and to null, "10:00 to 12:00 today" has both, and
// "from 10:00 Tuesday to the end of Thursday" has from and lastDate.
//
// The period runs from startsAt to endsAt, endsAt not included, as UTC
// instants. The end of a day is the next local midnight.
//
// The refusals, checked in this order:
//   ends_before_start  lastDate before date, or the end not after the start
//   in_the_past        the end is not after now
//   too_long           more than MAX_ABSENCE_DAYS local days, date and
//                      lastDate both counted (the admin handles those)
//
// An absence that started earlier today is fine: the shift builder only
// covers lessons that have not ended (needsCover in shift_builder.ts).
//
// Helpers you can use: localToInstant(date, time, timeZone), nextDate(date)
// and daysInclusive(first, last) from local_day.ts, and MAX_ABSENCE_DAYS.

/** The part of the request that says when. */
export type AbsenceReport = Pick<ReportAbsenceRequest, "date" | "lastDate" | "from" | "to">;

export type AbsencePlan = { ok: true; startsAt: Instant; endsAt: Instant } | { ok: false; refusal: AbsenceRefusal };

/** Written by Eirik in step 10A. The tests in absence_report.test.ts say what it must do. */
export function planAbsenceReport(report: AbsenceReport, timeZone: string, now: Instant): AbsencePlan {
  const lastDate = report.lastDate ?? report.date;
  if (lastDate < report.date) {
    return { ok: false, refusal: "ends_before_start" };
  }

  const startAt = localToInstant(report.date, report.from ?? "00:00", timeZone);
  const endsAt = report.to === null ? localToInstant(nextDate(lastDate), "00:00", timeZone) : localToInstant(lastDate, report.to, timeZone);

  if (endsAt <= startAt) {
    return { ok: false, refusal: "ends_before_start" };
  }
  
  if (endsAt <= now) {
    return { ok: false, refusal: "in_the_past" };
  }

  if(daysInclusive(report.date, lastDate) > MAX_ABSENCE_DAYS) {
    return { ok: false, refusal: "too_long" };
  }

  return { ok: true, startsAt: startAt, endsAt: endsAt };
}
