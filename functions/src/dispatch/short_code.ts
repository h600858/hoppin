import { randomInt } from "node:crypto";

// The code in innhopp.no/s/{code} (plan 8.3). Eight characters from an
// alphabet without look-alikes (0 and O, 1, l and I), so it can be read off a
// screen. 55^8 is about 8 * 10^13 codes: guessing one is hopeless, and each
// is tied to one offer and runs out with the shift.
//
// Random, not derived from the offer: a code that could be computed could be
// guessed.

const ALPHABET = "23456789abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ";
const LENGTH = 8;

export function newShortCode(random: (max: number) => number = randomInt): string {
  let code = "";
  for (let i = 0; i < LENGTH; i++) {
    code += ALPHABET[random(ALPHABET.length)];
  }
  return code;
}

const PATTERN = new RegExp(`^[${ALPHABET}]{${LENGTH}}$`);

/** Checked before any lookup, so a malformed path never reaches Firestore. */
export function isShortCode(value: string): boolean {
  return PATTERN.test(value);
}
