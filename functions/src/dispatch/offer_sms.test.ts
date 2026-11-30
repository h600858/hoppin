import { describe, expect, it } from "vitest";
import { gsm7Length, SMS_SINGLE_SEGMENT } from "./gsm7";
import { offerSms } from "./offer_sms";
import type { OfferTextFacts } from "./texts";

// The fasit for offerSms (plan 8.3). Thursday 19 November 2026, 08:30 to
// 14:00 in Oslo, which is 07:30 to 13:00 UTC.

const LINK = "innhopp.no/s/K7m2pQx4";

function facts(overrides: Partial<OfferTextFacts> = {}): OfferTextFacts {
  return {
    schoolName: "Bjørkelia skole",
    timeZone: "Europe/Oslo",
    role: "laerer",
    startsAt: "2026-11-19T07:30:00.000Z",
    endsAt: "2026-11-19T13:00:00.000Z",
    lessons: [
      { className: "5A", subject: "norsk" },
      { className: "5A", subject: "matematikk" },
    ],
    ...overrides,
  };
}

/** A school name that makes the full text too long by a few characters. */
function nameOfLength(length: number): string {
  const body = "Nordre Bjørkelia oppvekstsenter og kultur".padEnd(length - 6, "a").slice(0, length - 6);
  return `${body} skole`;
}

describe("offerSms", () => {
  it("writes the message from plan 8.3", () => {
    expect(offerSms(facts(), LINK)).toBe(
      "Vikar tor 19.11 kl 08:30-14:00, 5A norsk/matte, Bjørkelia skole. Svar: innhopp.no/s/K7m2pQx4",
    );
  });

  it("lists each class and subject once, in lesson order", () => {
    const text = offerSms(
      facts({
        lessons: [
          { className: "5B", subject: "matematikk" },
          { className: "5A", subject: "norsk" },
          { className: "5B", subject: "norsk" },
          { className: "5A", subject: "kunst_og_handverk" },
        ],
      }),
      LINK,
    );
    expect(text).toBe(
      "Vikar tor 19.11 kl 08:30-14:00, 5B/5A matte/norsk/K&H, Bjørkelia skole. Svar: innhopp.no/s/K7m2pQx4",
    );
  });

  it("names the role in the first word", () => {
    expect(offerSms(facts({ role: "assistent" }), LINK)).toMatch(/^Assistentvikar tor 19\.11/);
  });

  it("leaves out classes and subjects when the lessons have none, as in SFO", () => {
    const text = offerSms(
      facts({
        role: "sfo",
        startsAt: "2026-11-19T11:00:00.000Z",
        endsAt: "2026-11-19T15:00:00.000Z",
        lessons: [{ className: null, subject: null }],
      }),
      LINK,
    );
    expect(text).toBe("SFO-vikar tor 19.11 kl 12:00-16:00, Bjørkelia skole. Svar: innhopp.no/s/K7m2pQx4");
  });

  it("writes the class alone when the lessons have no subject", () => {
    const text = offerSms(facts({ lessons: [{ className: "1A", subject: null }] }), LINK);
    expect(text).toBe("Vikar tor 19.11 kl 08:30-14:00, 1A, Bjørkelia skole. Svar: innhopp.no/s/K7m2pQx4");
  });

  it("writes dates without leading zeros", () => {
    const text = offerSms(facts({ startsAt: "2026-12-03T07:30:00.000Z", endsAt: "2026-12-03T13:00:00.000Z" }), LINK);
    expect(text).toMatch(/^Vikar tor 3\.12 kl 08:30-14:00,/);
  });

  it("uses local time in summer too", () => {
    // Thursday 24 September 2026, 08:30 in Oslo is 06:30 UTC.
    const text = offerSms(facts({ startsAt: "2026-09-24T06:30:00.000Z", endsAt: "2026-09-24T09:15:00.000Z" }), LINK);
    expect(text).toMatch(/^Vikar tor 24\.9 kl 08:30-11:15,/);
  });

  it("drops the subjects first when the full text is too long", () => {
    // The full text is 161 characters, without the subjects it fits.
    const schoolName = nameOfLength(161 - "Vikar tor 19.11 kl 08:30-14:00, 5A norsk/matte, . Svar: innhopp.no/s/K7m2pQx4".length);
    const text = offerSms(facts({ schoolName }), LINK);
    expect(text).toBe(`Vikar tor 19.11 kl 08:30-14:00, 5A, ${schoolName}. Svar: ${LINK}`);
    expect(gsm7Length(text)).toBeLessThanOrEqual(SMS_SINGLE_SEGMENT);
  });

  it("drops the classes too when that is not enough", () => {
    const schoolName = nameOfLength(161 - "Vikar tor 19.11 kl 08:30-14:00, 5A, . Svar: innhopp.no/s/K7m2pQx4".length);
    const text = offerSms(facts({ schoolName }), LINK);
    expect(text).toBe(`Vikar tor 19.11 kl 08:30-14:00, ${schoolName}. Svar: ${LINK}`);
    expect(gsm7Length(text)).toBeLessThanOrEqual(SMS_SINGLE_SEGMENT);
  });

  it("keeps the full text when it is exactly 160 characters", () => {
    const schoolName = nameOfLength(160 - "Vikar tor 19.11 kl 08:30-14:00, 5A norsk/matte, . Svar: innhopp.no/s/K7m2pQx4".length);
    const text = offerSms(facts({ schoolName }), LINK);
    expect(gsm7Length(text)).toBe(160);
    expect(text).toContain("5A norsk/matte");
  });

  it("sends the shortest version when nothing fits", () => {
    const schoolName = nameOfLength(120);
    const text = offerSms(facts({ schoolName }), LINK);
    expect(text).toBe(`Vikar tor 19.11 kl 08:30-14:00, ${schoolName}. Svar: ${LINK}`);
  });

  it("is always GSM-7, so it never costs the price of three", () => {
    const text = offerSms(facts({ schoolName: "Ålgård–Sámi skole" }), LINK);
    expect(text).toBe("Vikar tor 19.11 kl 08:30-14:00, 5A norsk/matte, Ålgård-Sami skole. Svar: innhopp.no/s/K7m2pQx4");
    expect(gsm7Length(text)).not.toBeNull();
  });

  it("ends with the link, so it is never cut off", () => {
    expect(offerSms(facts(), LINK).endsWith(LINK)).toBe(true);
  });

  it("never says more than the facts it gets (rule 11)", () => {
    // A field the type does not have is never read, even when it is there.
    const withDecoy = { ...facts(), absentName: "Anne Lokkemann", comment: "syk med feber" } as OfferTextFacts;
    const text = offerSms(withDecoy, LINK);
    expect(text).not.toContain("Lokkemann");
    expect(text).not.toContain("feber");
  });
});
