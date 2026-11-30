import type { Instant, SchoolConfig } from "../generated/types";
import type { Urgency } from "../matching";
import { localDateOf, localToInstant, nextDate, offsetMinutes } from "./local_day";

// Quiet hours (stilletid): no messages between start and end, local time
// (plan 8, schoolConfigs.quietHours). The window may pass midnight, like
// 21:00 to 06:30. Pure, like the rest of domain/.
//
// The tick uses these to decide when a wave may go out, and the deadline of a
// shift counts from its first dispatch, so an absence reported at 21:30 gets
// its deadline counted from 06:30 (decisions/0012).

export type QuietHours = SchoolConfig["quietHours"];

/** "06:30" -> 390. */
export function minutesOfTime(time: string): number {
  const [hours, minutes] = time.split(":").map(Number) as [number, number];
  return hours * 60 + minutes;
}

/** Minutes since local midnight at an instant: 05:40 UTC in Oslo in winter -> 400 (06:40). */
export function localMinutesOf(instant: Instant, timeZone: string): number {
  const ms = Date.parse(instant);
  const local = ms + offsetMinutes(ms, timeZone) * 60_000;
  const minutesInDay = 24 * 60;
  return ((Math.floor(local / 60_000) % minutesInDay) + minutesInDay) % minutesInDay;
}

/**
 * Whether an instant is inside quiet hours, local time.
 *
 * - The start is inside, the end is not: with 21:00 to 06:30, 21:00 is quiet
 *   and 06:30 is not.
 * - A window that passes midnight (start after end) is quiet from start to
 *   midnight and from midnight to end.
 * - Start equal to end means no quiet hours at all.
 */
export function isQuietTime(instant: Instant, quietHours: QuietHours, timeZone: string): boolean {
  const now = localMinutesOf(instant, timeZone);
  const start = minutesOfTime(quietHours.start);
  const end = minutesOfTime(quietHours.end);
  if (start === end) {
    return false;
  }
  if (start < end) {
    return start <= now && now < end;
  }
  return now >= start || now < end;
}

/** Whether messages for a shift of this urgency may go out at the instant. */
export function maySendAt(instant: Instant, urgency: Urgency, quietHours: QuietHours, timeZone: string): boolean {
  if (urgency === "critical" && quietHours.allowCritical) {
    return true;
  }
  return !isQuietTime(instant, quietHours, timeZone);
}

/**
 * The first moment messages may go out, at or after the instant: the instant
 * itself, or the end of the quiet hours it is in.
 */
export function firstDispatchAt(instant: Instant, urgency: Urgency, quietHours: QuietHours, timeZone: string): Instant {
  if (maySendAt(instant, urgency, quietHours, timeZone)) {
    return instant;
  }
  const date = localDateOf(instant, timeZone);
  const start = minutesOfTime(quietHours.start);
  const end = minutesOfTime(quietHours.end);
  // In a window that passes midnight, the evening part ends tomorrow.
  const endsTomorrow = start > end && localMinutesOf(instant, timeZone) >= start;
  return localToInstant(endsTomorrow ? nextDate(date) : date, quietHours.end, timeZone);
}
