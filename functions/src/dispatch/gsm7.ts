// SMS text in the GSM 03.38 alphabet. A message in this alphabet holds 160
// characters in one segment. One character outside it (an en dash, a curly
// quote) switches the whole message to UCS-2, where one segment holds only 70,
// and the price doubles or triples. So every SMS goes through toGsm7 and is
// checked with gsm7Length before it is sent (plan 8.3).
//
// Æ, Ø, Å, æ, ø and å are in the basic alphabet, so Norwegian text is fine.

/** One septet each. */
const BASIC =
  "@£$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞÆæßÉ !\"#¤%&'()*+,-./0123456789:;<=>?" +
  "¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà";

/** Two septets each: an escape character and the character. */
const EXTENSION = "^{}\\[~]|€\f";

/** One segment alone. */
export const SMS_SINGLE_SEGMENT = 160;

/** Per segment when a message is split (7 septets go to the header that joins the parts). */
const SMS_MULTI_SEGMENT = 153;

/** Common characters outside the alphabet, and what to use instead. */
const REPLACEMENTS: Readonly<Record<string, string>> = {
  "–": "-", // en dash
  "—": "-", // em dash
  "−": "-", // minus sign
  "‘": "'",
  "’": "'",
  "“": '"',
  "”": '"',
  "«": '"', // «
  "»": '"', // »
  "…": "...",
  " ": " ", // no-break space
  "·": "-", // middle dot, as in "5B · Matematikk"
};

/** Septets the text needs, or null when a character is outside the alphabet. */
export function gsm7Length(text: string): number | null {
  let septets = 0;
  for (const char of text) {
    if (BASIC.includes(char)) {
      septets += 1;
    } else if (EXTENSION.includes(char)) {
      septets += 2;
    } else {
      return null;
    }
  }
  return septets;
}

/** Segments the text needs in GSM-7. Null when it is not GSM-7. */
export function smsSegments(text: string): number | null {
  const length = gsm7Length(text);
  if (length === null) {
    return null;
  }
  return length <= SMS_SINGLE_SEGMENT ? 1 : Math.ceil(length / SMS_MULTI_SEGMENT);
}

/** True when the text is GSM-7 and fits in one segment. */
export function fitsOneSms(text: string): boolean {
  const length = gsm7Length(text);
  return length !== null && length <= SMS_SINGLE_SEGMENT;
}

/**
 * The closest GSM-7 text: dashes and quotes become plain ones, accents are
 * dropped where the letter has no GSM-7 form (á -> a, but é and ä stay), and
 * anything else becomes "?". Each character is handled alone, so å is never
 * taken apart into a and a ring.
 */
export function toGsm7(text: string): string {
  let result = "";
  for (const char of text) {
    if (BASIC.includes(char) || EXTENSION.includes(char)) {
      result += char;
      continue;
    }
    const replacement = REPLACEMENTS[char];
    if (replacement !== undefined) {
      result += replacement;
      continue;
    }
    const base = char.normalize("NFD").replace(/\p{M}/gu, "");
    result += base !== "" && gsm7Length(base) !== null ? base : "?";
  }
  return result;
}
