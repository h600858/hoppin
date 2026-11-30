import { describe, expect, it } from "vitest";
import { firstDispatchAt, isQuietTime, localMinutesOf, maySendAt, minutesOfTime, type QuietHours } from "./quiet_hours";

// Bjørkelia's quiet hours are 21:00 to 06:30. In November Oslo is UTC+1, so
// 21:00 local is 20:00 UTC and 06:30 local is 05:30 UTC.

const OSLO = "Europe/Oslo";
const NIGHT: QuietHours = { start: "21:00", end: "06:30", allowCritical: false };

describe("helpers", () => {
  it("minutesOfTime", () => {
    expect(minutesOfTime("00:00")).toBe(0);
    expect(minutesOfTime("06:30")).toBe(390);
    expect(minutesOfTime("23:59")).toBe(1439);
  });

  it("localMinutesOf uses local time, also in summer", () => {
    expect(localMinutesOf("2026-11-19T05:40:00.000Z", OSLO)).toBe(6 * 60 + 40);
    expect(localMinutesOf("2026-06-15T04:40:00.000Z", OSLO)).toBe(6 * 60 + 40);
    expect(localMinutesOf("2026-11-18T23:30:00.000Z", OSLO)).toBe(30);
  });
});

describe("isQuietTime", () => {
  it("is quiet in the evening and at night", () => {
    expect(isQuietTime("2026-11-18T20:30:00.000Z", NIGHT, OSLO)).toBe(true); // 21:30
    expect(isQuietTime("2026-11-18T23:00:00.000Z", NIGHT, OSLO)).toBe(true); // 00:00
    expect(isQuietTime("2026-11-19T05:00:00.000Z", NIGHT, OSLO)).toBe(true); // 06:00
  });

  it("is not quiet in the day", () => {
    expect(isQuietTime("2026-11-19T06:00:00.000Z", NIGHT, OSLO)).toBe(false); // 07:00
    expect(isQuietTime("2026-11-19T12:00:00.000Z", NIGHT, OSLO)).toBe(false); // 13:00
  });

  it("counts the start as quiet and the end as not", () => {
    expect(isQuietTime("2026-11-18T20:00:00.000Z", NIGHT, OSLO)).toBe(true); // 21:00
    expect(isQuietTime("2026-11-19T05:30:00.000Z", NIGHT, OSLO)).toBe(false); // 06:30
    expect(isQuietTime("2026-11-19T05:29:00.000Z", NIGHT, OSLO)).toBe(true); // 06:29
    expect(isQuietTime("2026-11-18T19:59:00.000Z", NIGHT, OSLO)).toBe(false); // 20:59
  });

  it("handles a window that does not pass midnight", () => {
    const lunch: QuietHours = { start: "11:00", end: "12:00", allowCritical: false };
    expect(isQuietTime("2026-11-19T10:30:00.000Z", lunch, OSLO)).toBe(true); // 11:30
    expect(isQuietTime("2026-11-19T11:00:00.000Z", lunch, OSLO)).toBe(false); // 12:00
    expect(isQuietTime("2026-11-18T23:30:00.000Z", lunch, OSLO)).toBe(false); // 00:30
  });

  it("has no quiet hours when start and end are the same", () => {
    const none: QuietHours = { start: "06:30", end: "06:30", allowCritical: false };
    expect(isQuietTime("2026-11-19T05:30:00.000Z", none, OSLO)).toBe(false);
    expect(isQuietTime("2026-11-18T23:00:00.000Z", none, OSLO)).toBe(false);
  });

  it("follows summer time: 06:00 local is 04:00 UTC in June", () => {
    expect(isQuietTime("2026-06-15T04:00:00.000Z", NIGHT, OSLO)).toBe(true); // 06:00
    expect(isQuietTime("2026-06-15T04:30:00.000Z", NIGHT, OSLO)).toBe(false); // 06:30
  });
});

describe("maySendAt", () => {
  it("holds quiet hours for every urgency by default", () => {
    expect(maySendAt("2026-11-19T05:00:00.000Z", "critical", NIGHT, OSLO)).toBe(false);
  });

  it("lets critical shifts through when the school allows it, and only critical", () => {
    const allow = { ...NIGHT, allowCritical: true };
    expect(maySendAt("2026-11-19T05:00:00.000Z", "critical", allow, OSLO)).toBe(true);
    expect(maySendAt("2026-11-19T05:00:00.000Z", "urgent", allow, OSLO)).toBe(false);
  });
});

describe("firstDispatchAt", () => {
  it("is now outside quiet hours", () => {
    expect(firstDispatchAt("2026-11-19T06:00:00.000Z", "normal", NIGHT, OSLO)).toBe("2026-11-19T06:00:00.000Z");
  });

  it("is 06:30 tomorrow for an absence reported in the evening", () => {
    expect(firstDispatchAt("2026-11-18T20:30:00.000Z", "normal", NIGHT, OSLO)).toBe("2026-11-19T05:30:00.000Z");
  });

  it("is 06:30 today after midnight", () => {
    expect(firstDispatchAt("2026-11-19T02:00:00.000Z", "calm", NIGHT, OSLO)).toBe("2026-11-19T05:30:00.000Z");
  });

  it("is now for a critical shift when the school allows it", () => {
    const allow = { ...NIGHT, allowCritical: true };
    expect(firstDispatchAt("2026-11-19T05:00:00.000Z", "critical", allow, OSLO)).toBe("2026-11-19T05:00:00.000Z");
  });

  it("follows summer time", () => {
    expect(firstDispatchAt("2026-06-14T20:00:00.000Z", "normal", NIGHT, OSLO)).toBe("2026-06-15T04:30:00.000Z");
  });
});
