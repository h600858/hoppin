import { HttpsError } from "firebase-functions/v2/https";
import { describe, expect, it } from "vitest";
import { staffAuth, substituteAuth } from "../testing/auth";
import { callerFrom, requireAdminAt, requireSubstitute } from "./auth";

function codeOf(fn: () => unknown): string | undefined {
  try {
    fn();
  } catch (error) {
    return error instanceof HttpsError ? error.code : "not an HttpsError";
  }
  return undefined;
}

describe("callerFrom", () => {
  it("picks our claims out of the token", () => {
    expect(callerFrom(substituteAuth("sub-kari"))).toEqual({
      uid: "uid-sub-kari",
      tenantId: "fjellvik",
      schoolIds: ["bjorkelia"],
      role: "substitute",
      substituteId: "sub-kari",
      admin: false,
    });
  });

  it("refuses a call without login", () => {
    expect(codeOf(() => callerFrom(undefined))).toBe("unauthenticated");
  });

  it("refuses a logged in user without claims yet", () => {
    expect(codeOf(() => callerFrom({ uid: "u1", token: { sub: "u1" } }))).toBe("permission-denied");
  });

  it("refuses claims that break the schema, like a substitute who is admin", () => {
    const auth = substituteAuth("sub-kari");
    auth.token.admin = true;
    expect(codeOf(() => callerFrom(auth))).toBe("permission-denied");
  });
});

describe("requireSubstitute", () => {
  it("lets substitutes through", () => {
    expect(requireSubstitute(callerFrom(substituteAuth("sub-kari"))).substituteId).toBe("sub-kari");
  });

  it("stops staff, even admins", () => {
    expect(codeOf(() => requireSubstitute(callerFrom(staffAuth("staff-rektor", true))))).toBe("permission-denied");
  });
});

describe("requireAdminAt", () => {
  it("lets an admin at the school through", () => {
    expect(requireAdminAt(callerFrom(staffAuth("staff-rektor", true)), "bjorkelia").staffId).toBe("staff-rektor");
  });

  it("stops staff who are not admin, admins at other schools, and substitutes", () => {
    expect(codeOf(() => requireAdminAt(callerFrom(staffAuth("staff-5a")), "bjorkelia"))).toBe("permission-denied");
    expect(codeOf(() => requireAdminAt(callerFrom(staffAuth("staff-x", true, ["nordli"])), "bjorkelia"))).toBe(
      "permission-denied",
    );
    expect(codeOf(() => requireAdminAt(callerFrom(substituteAuth("sub-kari")), "bjorkelia"))).toBe("permission-denied");
  });
});
