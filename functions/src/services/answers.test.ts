import { describe, expect, it } from "vitest";
import { validate } from "../schema/validate";
import { dayOffAvailability } from "./answers";

const KARI = { tenantId: "fjellvik", substituteId: "sub-kari" };

describe("dayOffAvailability", () => {
  it("runs from now to the end of the local day when the day has started", () => {
    const now = "2026-11-19T05:40:00.000Z"; // 06:40 in Oslo
    const availability = dayOffAvailability(KARI, "2026-11-19", "Europe/Oslo", now);
    expect(availability).toEqual({
      tenantId: "fjellvik",
      substituteId: "sub-kari",
      kind: "unavailable",
      startsAt: now,
      endsAt: "2026-11-19T23:00:00.000Z",
      source: "substitute",
      createdAt: now,
    });
    expect(validate("availability", availability).ok).toBe(true);
  });

  it("covers the whole day when the shift is tomorrow", () => {
    const now = "2026-11-18T19:00:00.000Z";
    expect(dayOffAvailability(KARI, "2026-11-19", "Europe/Oslo", now)).toMatchObject({
      startsAt: "2026-11-18T23:00:00.000Z",
      endsAt: "2026-11-19T23:00:00.000Z",
    });
  });

  it("is null when the day is already over", () => {
    expect(dayOffAvailability(KARI, "2026-11-19", "Europe/Oslo", "2026-11-19T23:00:00.000Z")).toBeNull();
  });
});
