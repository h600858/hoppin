import { describe, expect, it } from "vitest";
import type { Lesson } from "../generated/types";
import { byLessonDuration } from "./lessons";

function lesson(startsAt: string, endsAt: string, subject: Lesson["subject"] = "norsk"): Lesson {
  return {
    startsAt: `2026-11-19T${startsAt}:00.000Z`,
    endsAt: `2026-11-19T${endsAt}:00.000Z`,
    className: "5A",
    subject,
    grade: 5,
    room: null,
    timetableEntryId: null,
  };
}

const isNorsk = (l: Lesson) => (l.subject === "norsk" ? 1 : 0);

describe("byLessonDuration", () => {
  it("is the value itself for one lesson", () => {
    expect(byLessonDuration([lesson("07:30", "08:15")], () => 0.6)).toBe(0.6);
  });

  it("is the plain average when the lessons are equally long", () => {
    const lessons = [lesson("07:30", "08:15", "norsk"), lesson("08:15", "09:00", "matematikk")];
    expect(byLessonDuration(lessons, isNorsk)).toBe(0.5);
  });

  it("lets a double lesson count twice", () => {
    const lessons = [lesson("07:30", "09:00", "norsk"), lesson("09:15", "10:00", "matematikk")];
    // 90 minutes of 1 and 45 minutes of 0: 90 / 135.
    expect(byLessonDuration(lessons, isNorsk)).toBeCloseTo(2 / 3, 10);
  });

  it("does not care about gaps between lessons", () => {
    const close = [lesson("07:30", "08:15", "norsk"), lesson("08:15", "09:00", "matematikk")];
    const apart = [lesson("07:30", "08:15", "norsk"), lesson("12:15", "13:00", "matematikk")];
    expect(byLessonDuration(apart, isNorsk)).toBe(byLessonDuration(close, isNorsk));
  });

  it("gives no weight to a lesson without length", () => {
    const lessons = [lesson("07:30", "08:15", "norsk"), lesson("09:00", "09:00", "matematikk")];
    expect(byLessonDuration(lessons, isNorsk)).toBe(1);
  });

  it("counts every lesson the same if none has a length", () => {
    const lessons = [lesson("09:00", "09:00", "norsk"), lesson("10:00", "10:00", "matematikk")];
    expect(byLessonDuration(lessons, isNorsk)).toBe(0.5);
  });

  it("is 0 for an empty list", () => {
    expect(byLessonDuration([], () => 1)).toBe(0);
  });

  it("stays between the smallest and the largest value", () => {
    const lessons = [
      lesson("07:30", "08:15", "norsk"),
      lesson("08:15", "09:45", "matematikk"),
      lesson("10:00", "10:30", "musikk"),
    ];
    const values: Record<string, number> = { norsk: 0.2, matematikk: 0.9, musikk: 0.5 };
    const result = byLessonDuration(lessons, (l) => values[l.subject!]!);
    expect(result).toBeGreaterThanOrEqual(0.2);
    expect(result).toBeLessThanOrEqual(0.9);
  });
});
