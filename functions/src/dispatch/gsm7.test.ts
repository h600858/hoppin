import { describe, expect, it } from "vitest";
import { fitsOneSms, gsm7Length, smsSegments, toGsm7 } from "./gsm7";

describe("gsm7Length", () => {
  it("counts Norwegian letters as one each", () => {
    expect(gsm7Length("Bjørkelia skole, Ålgård, Æ")).toBe(26);
  });

  it("counts the extension characters as two", () => {
    expect(gsm7Length("€[]")).toBe(6);
  });

  it("returns null for characters outside the alphabet", () => {
    expect(gsm7Length("08:30–14:00")).toBeNull();
    expect(gsm7Length("«hei»")).toBeNull();
    expect(gsm7Length("🙂")).toBeNull();
  });
});

describe("smsSegments", () => {
  it("is one segment up to 160 and then 153 per segment", () => {
    expect(smsSegments("a".repeat(160))).toBe(1);
    expect(smsSegments("a".repeat(161))).toBe(2);
    expect(smsSegments("a".repeat(306))).toBe(2);
    expect(smsSegments("a".repeat(307))).toBe(3);
  });

  it("is null for text that is not GSM-7", () => {
    expect(smsSegments("–")).toBeNull();
  });
});

describe("fitsOneSms", () => {
  it("needs GSM-7 and at most 160 septets", () => {
    expect(fitsOneSms("a".repeat(160))).toBe(true);
    expect(fitsOneSms("a".repeat(159) + "€")).toBe(false);
    expect(fitsOneSms("kort – men ikke GSM")).toBe(false);
  });
});

describe("toGsm7", () => {
  it("keeps æ, ø and å as they are", () => {
    expect(toGsm7("Æsøy, Øvre Årstad, blåbær")).toBe("Æsøy, Øvre Årstad, blåbær");
  });

  it("replaces dashes, quotes and the middle dot", () => {
    expect(toGsm7("08:30–14:00 «5B · Matte» ’ok’ …")).toBe("08:30-14:00 \"5B - Matte\" 'ok' ...");
  });

  it("drops accents the alphabet does not have, and keeps those it has", () => {
    expect(toGsm7("Sámi, Kautokeino, café, Ärla")).toBe("Sami, Kautokeino, café, Ärla");
  });

  it("writes ? for anything else", () => {
    expect(toGsm7("hei 🙂")).toBe("hei ?");
  });

  it("always gives GSM-7", () => {
    expect(gsm7Length(toGsm7("Ŋ ŧ ž ł – “x” 🙂 ß"))).not.toBeNull();
  });
});
