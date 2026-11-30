import { describe, expect, it } from "vitest";
import { schemas } from "../generated/schemas";
import { suggestedActions } from "./admin_tasks";

const adminTaskSchema = schemas.find((s) => s.$id === "https://schema.innhopp.no/adminTask.schema.json")!;
const kinds = adminTaskSchema.properties.kind.enum;

describe("suggestedActions", () => {
  it("has suggestions for every kind in the schema", () => {
    for (const kind of kinds) {
      expect(suggestedActions(kind).length).toBeGreaterThan(0);
    }
  });

  it("offers a fixed substitute, day by day, or internal cover for a long absence", () => {
    expect(suggestedActions("long_absence").map((s) => s.action)).toEqual(["fixed_substitute", "day_by_day", "internal"]);
  });

  it("uses unique, stable action names per kind", () => {
    for (const kind of kinds) {
      const actions = suggestedActions(kind).map((s) => s.action);
      expect(new Set(actions).size).toBe(actions.length);
      expect(actions.every((a) => /^[a-z_]+$/.test(a))).toBe(true);
    }
  });

  it("never names a person or a reason (rule 11)", () => {
    const text = JSON.stringify(kinds.map((k) => suggestedActions(k)));
    expect(text).not.toMatch(/\b(syk|sykdom|lege)\b/i);
  });
});
