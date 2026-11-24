import { HttpsError } from "firebase-functions/v2/https";
import { type CallableDefinition, type CallableTypes, validateCallable } from "../schema/validate";

// Input and output of every callable are checked against callables.json, the
// contract the apps are built against. Bad input is the caller's fault
// (invalid-argument). A bad response is ours, so it is an internal error and
// never reaches the app in a shape the app does not know.

export function parseRequest<K extends CallableDefinition>(name: K, data: unknown): CallableTypes[K] {
  const result = validateCallable(name, data);
  if (!result.ok) {
    throw new HttpsError("invalid-argument", `Ugyldig forespørsel: ${result.errors.join("; ")}`);
  }
  return result.value;
}

export function checkResponse<K extends CallableDefinition>(name: K, response: CallableTypes[K]): CallableTypes[K] {
  const result = validateCallable(name, response);
  if (!result.ok) {
    throw new HttpsError("internal", `Response breaks the contract for ${name}: ${result.errors.join("; ")}`);
  }
  return result.value;
}
