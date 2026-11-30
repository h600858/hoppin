import { describe, expect, it } from "vitest";
import type { SchoolConfig, Shift } from "../generated/types";
import { readFixture } from "../testing/fixtures";
import { shift } from "../testing/matching_builders";
import { planTick, type TickInput } from "./tick_plan";

// Bjørkelia's configuration: quiet hours 21:00 to 06:30, undo window 60 s.
// Wave rules by time until start:
//   calm (16 h or more):   batch 90 s, every 20 min, deadline 60 min
//   normal (2 h or more):  batch 90 s, every 10 min, deadline 30 min
//   urgent (45 min):       batch 30 s, every 5 min,  deadline 15 min
//   critical:              batch 0,    one wave,     deadline 10 min
// The shift starts Thursday 19 November 08:30 local (07:30 UTC).

const CONFIG = (readFixture("bjorkelia/schoolConfigs.json") as { data: SchoolConfig }[])[0]!.data;

function tick(
  now: string,
  shifts: [string, Partial<Shift>][],
  extra: Partial<Pick<TickInput, "lastWaveAt" | "claims" | "config">> = {},
) {
  return planTick({
    now,
    timeZone: "Europe/Oslo",
    config: CONFIG,
    shifts: shifts.map(([id, s]) => ({ id, data: shift(s) })),
    lastWaveAt: {},
    claims: {},
    ...extra,
  });
}

const EMPTY = { firstWave: [], nextWave: [], confirm: [], escalate: [] };

describe("planTick: first wave", () => {
  const pending = { status: "pending", createdAt: "2026-11-18T20:30:00.000Z" } as const; // 21:30, calm

  it("waits for the batch window", () => {
    expect(tick("2026-11-18T20:31:00.000Z", [["s1", pending]])).toEqual(EMPTY);
  });

  it("runs when the batch window is over, also in quiet hours", () => {
    expect(tick("2026-11-18T20:31:30.000Z", [["s1", pending]])).toEqual({ ...EMPTY, firstWave: ["s1"] });
  });

  it("uses the urgency right now: an urgent shift has a 30 second window", () => {
    // 07:00 local, 90 minutes before start: urgent (45 to 120 minutes).
    const urgent = { status: "pending", createdAt: "2026-11-19T06:00:00.000Z" } as const;
    expect(tick("2026-11-19T06:00:30.000Z", [["s1", urgent]]).firstWave).toEqual(["s1"]);
  });

  it("runs a critical shift at the next tick", () => {
    const critical = { status: "pending", createdAt: "2026-11-19T07:10:00.000Z" } as const;
    expect(tick("2026-11-19T07:10:00.000Z", [["s1", critical]]).firstWave).toEqual(["s1"]);
  });

  it("leaves a pending shift that is already over", () => {
    expect(tick("2026-11-19T09:00:00.000Z", [["s1", pending]])).toEqual(EMPTY);
  });
});

describe("planTick: next wave", () => {
  // Wave 1 ran 06:40 local, 110 minutes before start: urgent, every 5 minutes.
  const offering = { status: "offering", deadlineAt: "2026-11-19T07:00:00.000Z" } as const;

  it("waits for the interval since the last wave", () => {
    // Urgent: every 5 minutes. Last wave 05:40 UTC, now 05:44.
    expect(tick("2026-11-19T05:44:00.000Z", [["s1", offering]], { lastWaveAt: { s1: "2026-11-19T05:40:00.000Z" } })).toEqual(EMPTY);
  });

  it("runs the next wave when the interval has passed", () => {
    expect(
      tick("2026-11-19T05:45:00.000Z", [["s1", offering]], { lastWaveAt: { s1: "2026-11-19T05:40:00.000Z" } }).nextWave,
    ).toEqual(["s1"]);
  });

  it("counts the interval from the end of quiet hours for a wave run at night", () => {
    // A Friday shift from 12:30 local, wave 1 ran Thursday 21:32 local. At
    // 06:30 Friday it is normal (six hours to go): every 10 minutes from 06:30.
    const friday = {
      status: "offering",
      startsAt: "2026-11-20T11:30:00.000Z",
      endsAt: "2026-11-20T13:00:00.000Z",
      deadlineAt: "2026-11-20T06:30:00.000Z",
    } as const;
    const lastWaveAt = { s1: "2026-11-19T20:32:00.000Z" };
    expect(tick("2026-11-19T23:00:00.000Z", [["s1", friday]], { lastWaveAt })).toEqual(EMPTY); // 00:00, quiet
    expect(tick("2026-11-20T05:35:00.000Z", [["s1", friday]], { lastWaveAt })).toEqual(EMPTY); // 06:35
    expect(tick("2026-11-20T05:40:00.000Z", [["s1", friday]], { lastWaveAt }).nextWave).toEqual(["s1"]); // 06:40
  });

  it("sends no wave in quiet hours", () => {
    const early = { status: "offering", deadlineAt: "2026-11-19T07:00:00.000Z" } as const;
    expect(tick("2026-11-19T05:00:00.000Z", [["s1", early]], { lastWaveAt: { s1: "2026-11-19T04:00:00.000Z" } })).toEqual(EMPTY);
  });

  it("sends a critical wave in quiet hours only when the school allows it", () => {
    // Starts 06:30 local, now 06:00 local: critical. Critical has one wave, so use an interval for the test.
    const waves = { ...CONFIG.waves, critical: { ...CONFIG.waves.critical, intervalMinutes: 5 } };
    const critical = {
      status: "offering",
      startsAt: "2026-11-19T05:30:00.000Z",
      endsAt: "2026-11-19T07:00:00.000Z",
      deadlineAt: "2026-11-19T06:00:00.000Z",
    } as const;
    const lastWaveAt = { s1: "2026-11-19T04:50:00.000Z" };
    const strict = { ...CONFIG, waves };
    const allowing = { ...CONFIG, waves, quietHours: { ...CONFIG.quietHours, allowCritical: true } };
    expect(tick("2026-11-19T05:00:00.000Z", [["s1", critical]], { lastWaveAt, config: strict })).toEqual(EMPTY);
    expect(tick("2026-11-19T05:00:00.000Z", [["s1", critical]], { lastWaveAt, config: allowing }).nextWave).toEqual(["s1"]);
  });

  it("sends no more waves when the rule has a single dispatch", () => {
    const critical = { status: "offering", deadlineAt: "2026-11-19T07:40:00.000Z" } as const;
    expect(tick("2026-11-19T07:35:00.000Z", [["s1", critical]], { lastWaveAt: { s1: "2026-11-19T07:00:00.000Z" } })).toEqual(EMPTY);
  });
});

describe("planTick: escalate", () => {
  it("escalates at the deadline, before any new wave", () => {
    const offering = { status: "offering", deadlineAt: "2026-11-19T06:00:00.000Z" } as const;
    const result = tick("2026-11-19T06:00:00.000Z", [["s1", offering]], { lastWaveAt: { s1: "2026-11-19T05:40:00.000Z" } });
    expect(result).toEqual({ ...EMPTY, escalate: ["s1"] });
  });

  it("escalates a shift that is over and still offering", () => {
    expect(tick("2026-11-19T09:00:00.000Z", [["s1", { status: "offering", deadlineAt: null }]]).escalate).toEqual(["s1"]);
  });
});

describe("planTick: confirm", () => {
  const claimed = { status: "claimed", assignedSubstituteId: "sub-kari" } as const;
  const claims = { s1: { offerId: "s1_sub-kari", respondedAt: "2026-11-19T05:40:00.000Z" } };

  it("waits while the undo window is open", () => {
    expect(tick("2026-11-19T05:40:59.000Z", [["s1", claimed]], { claims })).toEqual(EMPTY);
  });

  it("confirms when the undo window is over", () => {
    expect(tick("2026-11-19T05:41:00.000Z", [["s1", claimed]], { claims }).confirm).toEqual(["s1_sub-kari"]);
  });

  it("does nothing for a claimed shift without its offer", () => {
    expect(tick("2026-11-19T06:00:00.000Z", [["s1", claimed]])).toEqual(EMPTY);
  });
});

describe("planTick: a whole school", () => {
  it("handles every kind at once, sorted", () => {
    const result = tick(
      "2026-11-19T06:00:00.000Z",
      [
        ["b-pending", { status: "pending", createdAt: "2026-11-19T05:00:00.000Z" }],
        ["a-pending", { status: "pending", createdAt: "2026-11-19T05:00:00.000Z" }],
        ["late", { status: "offering", deadlineAt: "2026-11-19T05:59:00.000Z" }],
        ["claimed", { status: "claimed", assignedSubstituteId: "sub-kari" }],
        ["done", { status: "confirmed" }],
      ],
      { claims: { claimed: { offerId: "claimed_sub-kari", respondedAt: "2026-11-19T05:00:00.000Z" } } },
    );
    expect(result).toEqual({
      firstWave: ["a-pending", "b-pending"],
      nextWave: [],
      confirm: ["claimed_sub-kari"],
      escalate: ["late"],
    });
  });
});
