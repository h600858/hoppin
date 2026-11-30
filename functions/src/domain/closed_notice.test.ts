import { describe, expect, it } from "vitest";
import { closedReason } from "./closed_notice";

describe("closedReason", () => {
  it("tells a substitute who was asked that someone else took it", () => {
    expect(closedReason("sent", "superseded")).toBe("taken");
  });

  it("tells a substitute who was asked that the shift was cancelled", () => {
    expect(closedReason("sent", "withdrawn")).toBe("cancelled");
  });

  it.each([
    ["queued", "withdrawn"],
    ["sent", "expired"],
    ["sent", "declined"],
    ["sent", "accepted"],
    ["accepted", "undone"],
    [null, "queued"],
    ["sent", null],
  ] as const)("says nothing for %s -> %s", (before, after) => {
    expect(closedReason(before, after)).toBeNull();
  });
});
