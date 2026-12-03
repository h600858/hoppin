import { describe, expect, it } from "vitest";
import { isNewlyCovered } from "./covered";

// isNewlyCovered (step 10A): the shifts of one absence, before and after a change.

describe("isNewlyCovered", () => {
  it("yes when the last shift is confirmed", () => {
    expect(isNewlyCovered(["confirmed", "offering"], ["confirmed", "confirmed"])).toBe(true);
  });

  it("yes for one shift, assigned by hand", () => {
    expect(isNewlyCovered(["escalated"], ["manually_assigned"])).toBe(true);
  });

  it("not while a shift still waits", () => {
    expect(isNewlyCovered(["offering", "offering"], ["confirmed", "offering"])).toBe(false);
  });

  it("not for a yes that can still be undone", () => {
    expect(isNewlyCovered(["offering"], ["claimed"])).toBe(false);
  });

  it("not again when it was already covered", () => {
    expect(isNewlyCovered(["confirmed", "confirmed"], ["confirmed", "completed"])).toBe(false);
  });

  it("leaves withdrawn and cancelled shifts out", () => {
    expect(isNewlyCovered(["confirmed", "offering"], ["confirmed", "withdrawn"])).toBe(true);
    expect(isNewlyCovered(["offering", "cancelled"], ["confirmed", "cancelled"])).toBe(true);
  });

  it("never when no shift is needed", () => {
    expect(isNewlyCovered(["offering"], ["withdrawn"])).toBe(false);
    expect(isNewlyCovered([], [])).toBe(false);
  });

  it("a new shift that waits makes it not covered, and covering it gives a new yes", () => {
    expect(isNewlyCovered(["confirmed"], ["confirmed", "pending"])).toBe(false);
    expect(isNewlyCovered(["confirmed", "pending"], ["confirmed", "confirmed"])).toBe(true);
  });
});
