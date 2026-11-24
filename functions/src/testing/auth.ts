import type { AuthContext } from "../callables/auth";

// Auth contexts as a callable sees them, with the claims from decisions/0009
// and a few of the standard token keys Firebase always adds.

function token(claims: Record<string, unknown>, uid: string): Record<string, unknown> {
  return { iss: "https://securetoken.google.com/demo-innhopp", sub: uid, iat: 0, exp: 0, ...claims };
}

export function substituteAuth(substituteId: string, schoolIds = ["bjorkelia"]): AuthContext {
  const uid = `uid-${substituteId}`;
  return {
    uid,
    token: token({ tenantId: "fjellvik", schoolIds, role: "substitute", substituteId, admin: false }, uid),
  };
}

export function staffAuth(staffId: string, admin = false, schoolIds = ["bjorkelia"]): AuthContext {
  const uid = `uid-${staffId}`;
  return { uid, token: token({ tenantId: "fjellvik", schoolIds, role: "staff", staffId, admin }, uid) };
}
