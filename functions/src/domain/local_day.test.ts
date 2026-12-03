import { describe, expect, it } from "vitest";
import { daysInclusive, isoWeekday, localDateOf, localDayBounds, localToInstant, nextDate, offsetMinutes } from "./local_day";

const OSLO = "Europe/Oslo";

describe("offsetMinutes", () => {
  it("is +60 in winter and +120 in summer", () => {
    expect(offsetMinutes(Date.parse("2026-11-19T12:00:00Z"), OSLO)).toBe(60);
    expect(offsetMinutes(Date.parse("2026-06-15T12:00:00Z"), OSLO)).toBe(120);
  });
});

describe("localToInstant", () => {
  it("turns local school time into UTC", () => {
    expect(localToInstant("2026-11-19", "08:30", OSLO)).toBe("2026-11-19T07:30:00.000Z");
    expect(localToInstant("2026-06-15", "08:30", OSLO)).toBe("2026-06-15T06:30:00.000Z");
  });

  it("handles the morning after the clocks change", () => {
    expect(localToInstant("2026-03-29", "08:00", OSLO)).toBe("2026-03-29T06:00:00.000Z");
    expect(localToInstant("2026-10-25", "08:00", OSLO)).toBe("2026-10-25T07:00:00.000Z");
  });
});

describe("nextDate", () => {
  it("crosses months and years", () => {
    expect(nextDate("2026-11-30")).toBe("2026-12-01");
    expect(nextDate("2026-12-31")).toBe("2027-01-01");
    expect(nextDate("2028-02-28")).toBe("2028-02-29");
  });
});

describe("localDayBounds", () => {
  it("is 24 hours on an ordinary day", () => {
    expect(localDayBounds("2026-11-19", OSLO)).toEqual({
      startsAt: "2026-11-18T23:00:00.000Z",
      endsAt: "2026-11-19T23:00:00.000Z",
    });
  });

  it("is 23 hours when summer time starts and 25 when it ends", () => {
    expect(localDayBounds("2026-03-29", OSLO)).toEqual({
      startsAt: "2026-03-28T23:00:00.000Z",
      endsAt: "2026-03-29T22:00:00.000Z",
    });
    expect(localDayBounds("2026-10-25", OSLO)).toEqual({
      startsAt: "2026-10-24T22:00:00.000Z",
      endsAt: "2026-10-25T23:00:00.000Z",
    });
  });
});

describe("localDateOf", () => {
  it("uses the local date, not the UTC date", () => {
    expect(localDateOf("2026-11-18T23:30:00.000Z", OSLO)).toBe("2026-11-19");
    expect(localDateOf("2026-11-18T22:59:59.999Z", OSLO)).toBe("2026-11-18");
    expect(localDateOf("2026-06-14T22:00:00.000Z", OSLO)).toBe("2026-06-15");
  });
});

describe("isoWeekday", () => {
  it("is 1 on Monday and 7 on Sunday", () => {
    expect(isoWeekday("2026-11-16")).toBe(1);
    expect(isoWeekday("2026-11-19")).toBe(4);
    expect(isoWeekday("2026-11-22")).toBe(7);
  });
});

describe("daysInclusive", () => {
  it("counts both ends, also across months and summer time", () => {
    expect(daysInclusive("2026-11-19", "2026-11-19")).toBe(1);
    expect(daysInclusive("2026-11-19", "2026-11-20")).toBe(2);
    expect(daysInclusive("2026-11-30", "2026-12-13")).toBe(14);
    expect(daysInclusive("2027-03-27", "2027-03-29")).toBe(3);
  });
});
