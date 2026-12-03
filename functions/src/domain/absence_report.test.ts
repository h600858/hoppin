import { describe, expect, it } from "vitest";
import { type AbsenceReport, planAbsenceReport } from "./absence_report";

// planAbsenceReport (step 10A). Oslo is UTC+1 in November and UTC+2 in
// summer. It is 21:10 local on Wednesday 18 November when Ingrid reports.

const OSLO = "Europe/Oslo";
const NOW = "2026-11-18T20:10:00.000Z";

function report(overrides: Partial<AbsenceReport> = {}): AbsenceReport {
  return { date: "2026-11-19", lastDate: null, from: null, to: null, ...overrides };
}

describe("planAbsenceReport", () => {
  describe("the period", () => {
    it("a whole day runs from midnight to midnight, local time", () => {
      expect(planAbsenceReport(report(), OSLO, NOW)).toEqual({
        ok: true,
        startsAt: "2026-11-18T23:00:00.000Z",
        endsAt: "2026-11-19T23:00:00.000Z",
      });
    });

    it("several whole days end at midnight after the last day", () => {
      expect(planAbsenceReport(report({ lastDate: "2026-11-20" }), OSLO, NOW)).toEqual({
        ok: true,
        startsAt: "2026-11-18T23:00:00.000Z",
        endsAt: "2026-11-20T23:00:00.000Z",
      });
    });

    it("part of a day runs from and to the times given", () => {
      expect(planAbsenceReport(report({ from: "10:00", to: "12:15" }), OSLO, NOW)).toEqual({
        ok: true,
        startsAt: "2026-11-19T09:00:00.000Z",
        endsAt: "2026-11-19T11:15:00.000Z",
      });
    });

    it("from alone means the rest of the day", () => {
      expect(planAbsenceReport(report({ from: "10:00" }), OSLO, NOW)).toEqual({
        ok: true,
        startsAt: "2026-11-19T09:00:00.000Z",
        endsAt: "2026-11-19T23:00:00.000Z",
      });
    });

    it("to alone means from the start of the day", () => {
      expect(planAbsenceReport(report({ to: "11:00" }), OSLO, NOW)).toEqual({
        ok: true,
        startsAt: "2026-11-18T23:00:00.000Z",
        endsAt: "2026-11-19T10:00:00.000Z",
      });
    });

    it("from on the first day and to on the last day", () => {
      expect(planAbsenceReport(report({ lastDate: "2026-11-20", from: "10:00", to: "12:00" }), OSLO, NOW)).toEqual({
        ok: true,
        startsAt: "2026-11-19T09:00:00.000Z",
        endsAt: "2026-11-20T11:00:00.000Z",
      });
    });

    it("follows summer time: 08:00 in June is 06:00 UTC", () => {
      const june = "2027-06-01T12:00:00.000Z";
      expect(planAbsenceReport(report({ date: "2027-06-02", from: "08:00", to: "09:00" }), OSLO, june)).toEqual({
        ok: true,
        startsAt: "2027-06-02T06:00:00.000Z",
        endsAt: "2027-06-02T07:00:00.000Z",
      });
    });

    it("an absence that started earlier today is fine", () => {
      const morning = "2026-11-19T09:30:00.000Z";
      expect(planAbsenceReport(report(), OSLO, morning)).toMatchObject({ ok: true });
    });
  });

  describe("refusals", () => {
    it("the last day before the first", () => {
      expect(planAbsenceReport(report({ lastDate: "2026-11-18" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "ends_before_start",
      });
    });

    it("the end before or at the start", () => {
      expect(planAbsenceReport(report({ from: "12:00", to: "10:00" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "ends_before_start",
      });
      expect(planAbsenceReport(report({ from: "10:00", to: "10:00" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "ends_before_start",
      });
    });

    it("a period that is over", () => {
      expect(planAbsenceReport(report({ date: "2026-11-17" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "in_the_past",
      });
      // Today until 20:00, reported at 21:10.
      expect(planAbsenceReport(report({ date: "2026-11-18", to: "20:00" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "in_the_past",
      });
    });

    it("ends_before_start comes before in_the_past", () => {
      expect(planAbsenceReport(report({ date: "2026-11-17", from: "12:00", to: "10:00" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "ends_before_start",
      });
    });

    it("14 days is fine, 15 is too long", () => {
      expect(planAbsenceReport(report({ lastDate: "2026-12-02" }), OSLO, NOW)).toMatchObject({ ok: true });
      expect(planAbsenceReport(report({ lastDate: "2026-12-03" }), OSLO, NOW)).toEqual({
        ok: false,
        refusal: "too_long",
      });
    });
  });
});
