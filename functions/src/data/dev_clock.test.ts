import { describe, expect, it } from "vitest";
import { fixedClock, offsetClock } from "../domain/clock";
import { isDemoProject } from "./dev_clock";

describe("offsetClock", () => {
  it("runs ahead of the clock it wraps", () => {
    const base = fixedClock(new Date("2026-11-30T14:00:00.000Z"));
    expect(offsetClock(base, 9 * 3600_000).now().toISOString()).toBe("2026-11-30T23:00:00.000Z");
    expect(offsetClock(base, -60_000).now().toISOString()).toBe("2026-11-30T13:59:00.000Z");
  });
});

describe("isDemoProject", () => {
  it("only accepts demo- projects, so time travel never reaches a real project", () => {
    expect(isDemoProject("demo-innhopp")).toBe(true);
    expect(isDemoProject("demo-innhopp-test-tick")).toBe(true);
    expect(isDemoProject("innhopp-prod")).toBe(false);
    expect(isDemoProject("innhopp-demo-")).toBe(false);
    expect(isDemoProject(undefined)).toBe(false);
  });
});
