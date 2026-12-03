// Local wall clock time to UTC, in a given time zone. The matching engine has
// the other direction (UTC to local) inside matching/, which the rest of
// functions does not import from. Here: what instant is 00:00 on a local
// date, with summer time handled.
//
// The trick: guess that the wall clock time is UTC, see how far off the zone
// is at that instant, and correct. A second round fixes the guess when the
// first correction crossed a summer time change.

/** The zone's offset from UTC in minutes at an instant. +60 for Oslo in winter. */
export function offsetMinutes(instantMs: number, timeZone: string): number {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone,
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  }).formatToParts(new Date(instantMs));
  const get = (type: string) => Number(parts.find((p) => p.type === type)!.value);
  const asUtc = Date.UTC(get("year"), get("month") - 1, get("day"), get("hour"), get("minute"), get("second"));
  return Math.round((asUtc - instantMs) / 60_000);
}

/** "2026-11-19" and "08:30" in Europe/Oslo -> "2026-11-19T07:30:00.000Z". */
export function localToInstant(date: string, time: string, timeZone: string): string {
  const [y, m, d] = date.split("-").map(Number) as [number, number, number];
  const [h, min] = time.split(":").map(Number) as [number, number];
  const naive = Date.UTC(y, m - 1, d, h, min);
  const first = naive - offsetMinutes(naive, timeZone) * 60_000;
  const second = naive - offsetMinutes(first, timeZone) * 60_000;
  return new Date(second).toISOString();
}

/** The local date after date, "2026-12-31" -> "2027-01-01". */
export function nextDate(date: string): string {
  const [y, m, d] = date.split("-").map(Number) as [number, number, number];
  return new Date(Date.UTC(y, m - 1, d + 1)).toISOString().slice(0, 10);
}

/** From local midnight to the next local midnight, as UTC instants. 23 or 25 hours on summer time days. */
export function localDayBounds(date: string, timeZone: string): { startsAt: string; endsAt: string } {
  return {
    startsAt: localToInstant(date, "00:00", timeZone),
    endsAt: localToInstant(nextDate(date), "00:00", timeZone),
  };
}

/** The local date of an instant, "2026-11-18T23:30:00.000Z" in Oslo -> "2026-11-19". */
export function localDateOf(instant: string, timeZone: string): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date(instant));
  const get = (type: string) => parts.find((p) => p.type === type)!.value;
  return `${get("year")}-${get("month")}-${get("day")}`;
}

/** ISO weekday of a local date, Monday = 1 and Sunday = 7. */
export function isoWeekday(date: string): number {
  const [y, m, d] = date.split("-").map(Number) as [number, number, number];
  const sundayIsZero = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  return sundayIsZero === 0 ? 7 : sundayIsZero;
}

/** How many local dates from first to last, both counted: the same date -> 1. */
export function daysInclusive(first: string, last: string): number {
  const toUtc = (date: string) => {
    const [y, m, d] = date.split("-").map(Number) as [number, number, number];
    return Date.UTC(y, m - 1, d);
  };
  return Math.round((toUtc(last) - toUtc(first)) / 86_400_000) + 1;
}
