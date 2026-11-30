import { describe, expect, it } from "vitest";
import type { Staff, Substitute } from "../generated/types";
import { validateAuthClaims } from "../schema/validate";
import { readFixture } from "../testing/fixtures";
import { claimsFor, claimsUpdates, decideLink, homeSchoolOf, type Person } from "./claims";

const STAFF = readFixture("bjorkelia/staff.json") as { id: string; data: Staff }[];
const SUBSTITUTES = readFixture("bjorkelia/substitutes.json") as { id: string; data: Substitute }[];

function staff(id: string, overrides: Partial<Staff> = {}): Person {
  const found = STAFF.find((s) => s.id === id)!;
  return { kind: "staff", id, data: { ...found.data, ...overrides } };
}

function substitute(id: string, overrides: Partial<Substitute> = {}): Person {
  const found = SUBSTITUTES.find((s) => s.id === id)!;
  return { kind: "substitute", id, data: { ...found.data, ...overrides } };
}

describe("claimsFor", () => {
  it("gives a teacher staff claims for their school", () => {
    expect(claimsFor(staff("staff-5a"))).toEqual({
      tenantId: "fjellvik",
      schoolIds: ["bjorkelia"],
      role: "staff",
      staffId: "staff-5a",
      admin: false,
    });
  });

  it("makes the principal admin", () => {
    expect(claimsFor(staff("staff-rektor"))).toMatchObject({ role: "staff", admin: true });
  });

  it("gives a substitute their schools, and never admin", () => {
    expect(claimsFor(substitute("sub-kari"))).toEqual({
      tenantId: "fjellvik",
      schoolIds: ["bjorkelia"],
      role: "substitute",
      substituteId: "sub-kari",
      admin: false,
    });
    expect(claimsFor(substitute("sub-kari", { schoolIds: ["bjorkelia", "nordli"] }))).toMatchObject({
      schoolIds: ["bjorkelia", "nordli"],
    });
  });

  it("lets a paused substitute log in", () => {
    expect(claimsFor(substitute("sub-hilde"))).toMatchObject({ role: "substitute", substituteId: "sub-hilde" });
  });

  it("gives no access to staff who are not active and substitutes who have left", () => {
    expect(claimsFor(staff("staff-5a", { active: false }))).toBeNull();
    expect(claimsFor(substitute("sub-randi"))).toBeNull();
  });

  it("always gives claims that pass AuthClaims in the schema", () => {
    const everyone: Person[] = [
      ...STAFF.map((s) => staff(s.id)),
      ...SUBSTITUTES.map((s) => substitute(s.id)),
    ];
    for (const person of everyone) {
      const claims = claimsFor(person);
      if (claims !== null) {
        expect(validateAuthClaims(claims)).toEqual({ ok: true, value: claims });
      }
    }
  });

  it("does not share the substitute's schoolIds list with the claims", () => {
    const kari = substitute("sub-kari");
    const claims = claimsFor(kari)!;
    claims.schoolIds.push("annen-skole");
    expect((kari.data as Substitute).schoolIds).toEqual(["bjorkelia"]);
  });
});

describe("decideLink", () => {
  it("links the one person with the number", () => {
    expect(decideLink([substitute("sub-kari")])).toMatchObject({
      kind: "link",
      person: { id: "sub-kari" },
      claims: { role: "substitute" },
    });
  });

  it("says ikke_registrert for an unknown number", () => {
    expect(decideLink([])).toEqual({ kind: "reject", reason: "ikke_registrert", people: [] });
  });

  it("says ingen_tilgang when everyone with the number has lost access", () => {
    expect(decideLink([substitute("sub-randi")])).toEqual({ kind: "reject", reason: "ingen_tilgang", people: [] });
  });

  it("ignores people without access, so an old substitute does not block a new teacher", () => {
    expect(decideLink([substitute("sub-randi"), staff("staff-5a")])).toMatchObject({
      kind: "link",
      person: { id: "staff-5a" },
    });
  });

  it("does not guess when two people with access share the number", () => {
    const decision = decideLink([staff("staff-ass-1"), substitute("sub-kari")]);
    expect(decision).toMatchObject({ kind: "reject", reason: "flere_roller" });
    expect(decision.kind === "reject" && decision.people.map((p) => p.id)).toEqual(["staff-ass-1", "sub-kari"]);
  });
});

describe("claimsUpdates", () => {
  const linked = (person: Person, uid = "uid-1"): Person => ({ ...person, data: { ...person.data, authUid: uid } } as Person);

  it("does nothing for a person without a login", () => {
    expect(claimsUpdates(staff("staff-5a"), staff("staff-5a", { name: "Anne B." }))).toEqual([]);
  });

  it("does nothing when what changed does not affect the claims", () => {
    const before = linked(staff("staff-5a"));
    const after = linked(staff("staff-5a", { name: "Anne B." }));
    expect(claimsUpdates(before, after)).toEqual([]);
  });

  it("gives new claims when admin, schools or status change", () => {
    const before = linked(staff("staff-5a"));
    expect(claimsUpdates(before, linked(staff("staff-5a", { isSchoolAdmin: true })))).toMatchObject([
      { uid: "uid-1", claims: { admin: true } },
    ]);
    const kari = linked(substitute("sub-kari"));
    expect(claimsUpdates(kari, linked(substitute("sub-kari", { schoolIds: ["bjorkelia", "nordli"] })))).toMatchObject([
      { uid: "uid-1", claims: { schoolIds: ["bjorkelia", "nordli"] } },
    ]);
  });

  it("removes the claims when the person loses access or is deleted", () => {
    const before = linked(staff("staff-5a"));
    expect(claimsUpdates(before, linked(staff("staff-5a", { active: false })))).toEqual([{ uid: "uid-1", claims: null }]);
    expect(claimsUpdates(before, null)).toEqual([{ uid: "uid-1", claims: null }]);
  });

  it("sets claims when a login is linked", () => {
    expect(claimsUpdates(staff("staff-5a"), linked(staff("staff-5a")))).toMatchObject([
      { uid: "uid-1", claims: { staffId: "staff-5a" } },
    ]);
  });

  it("takes the claims from the old login when the document gets another one", () => {
    const updates = claimsUpdates(linked(staff("staff-5a"), "uid-old"), linked(staff("staff-5a"), "uid-new"));
    expect(updates).toMatchObject([
      { uid: "uid-old", claims: null },
      { uid: "uid-new", claims: { staffId: "staff-5a" } },
    ]);
  });
});

describe("homeSchoolOf", () => {
  it("is the staff member's school, or the substitute's first", () => {
    expect(homeSchoolOf(staff("staff-5a"))).toBe("bjorkelia");
    expect(homeSchoolOf(substitute("sub-kari", { schoolIds: ["nordli", "bjorkelia"] }))).toBe("nordli");
  });
});
