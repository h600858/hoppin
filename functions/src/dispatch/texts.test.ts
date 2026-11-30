import { describe, expect, it } from "vitest";
import { schemas } from "../generated/schemas";
import { gsm7Length } from "./gsm7";
import {
  classNames,
  clockTime,
  offerClosedPush,
  offerPush,
  type OfferTextFacts,
  shortDate,
  SMS_SUBJECTS,
  smsSubjects,
} from "./texts";

const common = schemas.find((s) => s.$id === "https://schema.innhopp.no/common.schema.json")!;
const SUBJECTS = common.$defs.Subject.enum;

const facts: OfferTextFacts = {
  schoolName: "Bjørkelia skole",
  timeZone: "Europe/Oslo",
  role: "laerer",
  startsAt: "2026-11-19T07:30:00.000Z",
  endsAt: "2026-11-19T13:00:00.000Z",
  lessons: [
    { className: "5A", subject: "norsk" },
    { className: "5A", subject: "matematikk" },
  ],
};

describe("shortDate and clockTime", () => {
  it("writes the local weekday and date without leading zeros", () => {
    expect(shortDate("2026-11-19T07:30:00.000Z", "Europe/Oslo")).toBe("tor 19.11");
    expect(shortDate("2026-11-22T23:30:00.000Z", "Europe/Oslo")).toBe("man 23.11");
    expect(shortDate("2026-03-01T12:00:00.000Z", "Europe/Oslo")).toBe("søn 1.3");
  });

  it("writes local time with two digits", () => {
    expect(clockTime("2026-11-19T07:05:00.000Z", "Europe/Oslo")).toBe("08:05");
    expect(clockTime("2026-06-19T06:30:00.000Z", "Europe/Oslo")).toBe("08:30");
    expect(clockTime("2026-11-19T23:00:00.000Z", "Europe/Oslo")).toBe("00:00");
  });
});

describe("classNames and smsSubjects", () => {
  it("lists each once, in lesson order, and skips null", () => {
    const lessons = [
      { className: "6B", subject: "engelsk" as const },
      { className: null, subject: null },
      { className: "6A", subject: "engelsk" as const },
      { className: "6B", subject: "mat_og_helse" as const },
    ];
    expect(classNames(lessons)).toEqual(["6B", "6A"]);
    expect(smsSubjects(lessons)).toEqual(["engelsk", "M&H"]);
  });

  it("has a GSM-7 short name for every subject", () => {
    for (const subject of SUBJECTS) {
      expect(gsm7Length(SMS_SUBJECTS[subject]), subject).not.toBeNull();
    }
  });
});

describe("offerPush", () => {
  it("puts the time in the title and the class, subjects and school in the body", () => {
    expect(offerPush(facts)).toEqual({
      title: "Vikar tor 19.11 kl 08:30–14:00",
      body: "5A norsk og matematikk, Bjørkelia skole. Først til mølla.",
    });
  });

  it("names only the school when the lessons have no class or subject", () => {
    expect(offerPush({ ...facts, role: "sfo", lessons: [{ className: null, subject: null }] })).toEqual({
      title: "SFO-vikar tor 19.11 kl 08:30–14:00",
      body: "Bjørkelia skole. Først til mølla.",
    });
  });

  it("lists three subjects with commas and og", () => {
    const lessons = [
      { className: "7B", subject: "norsk" as const },
      { className: "7B", subject: "naturfag" as const },
      { className: "7B", subject: "kroppsoving" as const },
    ];
    expect(offerPush({ ...facts, lessons }).body).toBe("7B norsk, naturfag og kroppsøving, Bjørkelia skole. Først til mølla.");
  });
});

describe("offerClosedPush", () => {
  it("says the shift is taken, with the day", () => {
    expect(offerClosedPush(facts, "taken")).toEqual({
      title: "Oppdraget tor 19.11 er tatt",
      body: "En annen vikar rakk det først. Takk likevel!",
    });
  });

  it("says a cancelled shift is no longer needed, without saying why", () => {
    const text = offerClosedPush(facts, "cancelled");
    expect(text.title).toBe("Oppdraget tor 19.11 er avlyst");
    expect(text.body).not.toMatch(/frisk|syk|tilbake/i);
  });
});
