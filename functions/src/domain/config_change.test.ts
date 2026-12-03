import { describe, expect, it } from "vitest";
import type { ConfigSwitches, SchoolConfig } from "../generated/types";
import { readFixture } from "../testing/fixtures";
import { planConfigChange, SWITCHES, switchesOf } from "./config_change";

// planConfigChange (step 11A). Bjørkelia's config is version 1 with every
// switch on. The principal turns things off on Thursday evening.

const CONFIG = (readFixture("bjorkelia/schoolConfigs.json") as { data: SchoolConfig }[])[0]!.data;
const NOW = "2026-12-03T20:00:00.000Z";
const ALL_ON = switchesOf(CONFIG);

function plan(settings: Partial<ConfigSwitches>, reason = "Få vikarer i ferien.") {
  return planConfigChange(CONFIG, { ...ALL_ON, ...settings }, reason, "staff-rektor", NOW);
}

describe("planConfigChange", () => {
  it("turns a filter off: one version up, who and when, one change", () => {
    const result = plan({ alreadyAsked: false });
    expect(result).toEqual({
      ok: true,
      config: {
        ...CONFIG,
        version: 2,
        updatedAt: NOW,
        updatedBy: "staff-rektor",
        filters: { ...CONFIG.filters, alreadyAsked: false },
      },
      changes: [{ setting: "alreadyAsked", from: true, to: false }],
      reason: "Få vikarer i ferien.",
    });
  });

  it("the kill switch lives on the config itself, not under filters", () => {
    const result = plan({ dispatchEnabled: false });
    expect(result.ok).toBe(true);
    if (!result.ok) return;
    expect(result.config.dispatchEnabled).toBe(false);
    expect(result.config.filters).toEqual(CONFIG.filters);
    expect(result.changes).toEqual([{ setting: "dispatchEnabled", from: true, to: false }]);
  });

  it("lists several changes in the order of the screen", () => {
    const result = plan({ alreadyAsked: false, dispatchEnabled: false, classBlocks: false });
    expect(result.ok && result.changes.map((c) => c.setting)).toEqual([
      "dispatchEnabled",
      "classBlocks",
      "alreadyAsked",
    ]);
  });

  it("keeps everything that is not a switch", () => {
    const result = plan({ roleMatch: false });
    expect(result.ok).toBe(true);
    if (!result.ok) return;
    const SWITCHED = ["version", "updatedAt", "updatedBy", "dispatchEnabled", "filters"];
    const without = (config: SchoolConfig) =>
      Object.fromEntries(Object.entries(config).filter(([key]) => !SWITCHED.includes(key)));
    expect(without(result.config)).toEqual(without(CONFIG));
    const { filters } = result.config;
    expect(filters.formalCompetence).toEqual(CONFIG.filters.formalCompetence);
    expect(filters.maxOpenOffersPerSubstitute).toBe(CONFIG.filters.maxOpenOffersPerSubstitute);
  });

  it("turning something back on is a change too", () => {
    const off = { ...CONFIG, filters: { ...CONFIG.filters, timeCollision: false } };
    const result = planConfigChange(off, ALL_ON, "Tilbake til vanlig.", "staff-inspektor", NOW);
    expect(result.ok && result.changes).toEqual([{ setting: "timeCollision", from: false, to: true }]);
    expect(result.ok && result.config.updatedBy).toBe("staff-inspektor");
  });

  it("trims the reason", () => {
    const result = plan({ alreadyAsked: false }, "  Ferie.  ");
    expect(result.ok && result.reason).toBe("Ferie.");
  });

  describe("refusals", () => {
    it("without a reason", () => {
      expect(plan({ alreadyAsked: false }, "")).toEqual({ ok: false, refusal: "reason_missing" });
      expect(plan({ alreadyAsked: false }, "   ")).toEqual({ ok: false, refusal: "reason_missing" });
    });

    it("when nothing changed", () => {
      expect(plan({})).toEqual({ ok: false, refusal: "no_change" });
    });

    it("a missing reason comes before no change", () => {
      expect(plan({}, " ")).toEqual({ ok: false, refusal: "reason_missing" });
    });
  });

  it("never touches the police certificate: it is not a switch", () => {
    expect(SWITCHES).not.toContain("policeCertificate");
    expect(Object.keys(ALL_ON).sort()).toEqual([...SWITCHES].sort());
  });
});
