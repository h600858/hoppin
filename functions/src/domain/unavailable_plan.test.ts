import { describe, expect, it } from "vitest";
import { checkPeriod, planUnavailable } from "./unavailable_plan";

const NOW = "2026-11-19T12:00:00.000Z";
// Friday 20 November 2026, the whole local day.
const FRIDAY = { startsAt: "2026-11-19T23:00:00.000Z", endsAt: "2026-11-20T23:00:00.000Z" };

describe("checkPeriod", () => {
  it("accepts a period that has not ended", () => {
    expect(checkPeriod(FRIDAY.startsAt, FRIDAY.endsAt, NOW)).toBeNull();
    expect(checkPeriod("2026-11-19T07:00:00.000Z", "2026-11-19T15:00:00.000Z", NOW)).toBeNull();
  });

  it("refuses an end before the start, a period in the past, and more than 92 days", () => {
    expect(checkPeriod(FRIDAY.endsAt, FRIDAY.startsAt, NOW)).toBe("ends_before_start");
    expect(checkPeriod(FRIDAY.startsAt, FRIDAY.startsAt, NOW)).toBe("ends_before_start");
    expect(checkPeriod("2026-11-18T07:00:00.000Z", "2026-11-18T15:00:00.000Z", NOW)).toBe("in_the_past");
    expect(checkPeriod(FRIDAY.startsAt, "2027-02-25T23:00:00.000Z", NOW)).toBe("too_long");
  });
});

describe("planUnavailable", () => {
  const offer = (offerId: string, status: "queued" | "sent", startsAt: string, endsAt: string) => ({ offerId, status, startsAt, endsAt });

  it("declines sent offers and withdraws queued ones in the period", () => {
    const plan = planUnavailable({
      ...FRIDAY,
      openOffers: [
        offer("fri-sent", "sent", "2026-11-20T07:30:00.000Z", "2026-11-20T13:00:00.000Z"),
        offer("fri-queued", "queued", "2026-11-20T07:30:00.000Z", "2026-11-20T09:00:00.000Z"),
        offer("thu-sent", "sent", "2026-11-19T07:30:00.000Z", "2026-11-19T13:00:00.000Z"),
      ],
      heldShifts: [],
    });
    expect(plan).toEqual({ decline: ["fri-sent"], withdraw: ["fri-queued"], conflicts: [] });
  });

  it("reports shifts she already has in the period, and leaves them", () => {
    const plan = planUnavailable({
      ...FRIDAY,
      openOffers: [],
      heldShifts: [
        { shiftId: "fri", startsAt: "2026-11-20T07:30:00.000Z", endsAt: "2026-11-20T13:00:00.000Z" },
        { shiftId: "mon", startsAt: "2026-11-23T07:30:00.000Z", endsAt: "2026-11-23T13:00:00.000Z" },
      ],
    });
    expect(plan).toEqual({ decline: [], withdraw: [], conflicts: ["fri"] });
  });

  it("does not count a shift that ends when the period starts", () => {
    const plan = planUnavailable({
      ...FRIDAY,
      openOffers: [offer("late-thu", "sent", "2026-11-19T21:00:00.000Z", "2026-11-19T23:00:00.000Z")],
      heldShifts: [],
    });
    expect(plan.decline).toEqual([]);
  });
});
