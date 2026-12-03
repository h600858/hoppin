import { describe, expect, it } from "vitest";
import { schemas } from "../generated/schemas";
import { gsm7Length } from "./gsm7";
import { checkOutgoing } from "./outgoing_guard";
import {
  assignedPush,
  assignedSms,
  classNames,
  coveredPush,
  clockTime,
  escalationPush,
  escalationSms,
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

describe("escalationPush and escalationSms", () => {
  it("say what is missing and what waits, never who is away", () => {
    expect(escalationPush(facts, { asked: 3, suggestions: 5 })).toEqual({
      title: "Ingen vikar ennå: 5A tor 19.11",
      body: "08:30–14:00. 3 spurt, ingen ja. 5 forslag på admin.innhopp.no",
    });
    expect(escalationSms(facts, { asked: 3, suggestions: 5 })).toBe(
      "Innhopp: ingen vikar ennå for 5A tor 19.11 kl 08:30-14:00. 3 spurt, ingen ja. 5 forslag på admin.innhopp.no",
    );
  });

  it("say so when there are no more candidates", () => {
    expect(escalationSms(facts, { asked: 6, suggestions: 0 })).toMatch(/6 spurt, ingen ja\. Ingen flere kandidater\. Se admin\.innhopp\.no$/);
  });

  it("name the role when the lessons have no class", () => {
    const sfo = { ...facts, role: "sfo" as const, lessons: [{ className: null, subject: null }] };
    expect(escalationPush(sfo, { asked: 1, suggestions: 1 }).title).toBe("Ingen vikar ennå: SFO tor 19.11");
  });

  it("fit in one GSM-7 segment", () => {
    const sms = escalationSms({ ...facts, lessons: [{ className: "10A", subject: "norsk" }] }, { asked: 12, suggestions: 5 });
    expect(gsm7Length(sms)).toBeLessThanOrEqual(160);
  });
});

describe("assignedPush and assignedSms", () => {
  it("confirm the shift the admin assigned", () => {
    expect(assignedPush(facts)).toEqual({
      title: "Du er satt opp som vikar",
      body: "tor 19.11 kl 08:30–14:00, 5A, Bjørkelia skole.",
    });
    expect(assignedSms(facts)).toBe(
      "Du er satt opp som vikar tor 19.11 kl 08:30-14:00, 5A, Bjørkelia skole. Ta kontakt med skolen om noe ikke stemmer.",
    );
    expect(assignedPush({ ...facts, role: "assistent" }).title).toBe("Du er satt opp som assistentvikar");
  });
});

describe("coveredPush", () => {
  it("one day, and several days", () => {
    expect(
      coveredPush({
        firstStartsAt: "2026-11-19T07:30:00.000Z",
        lastStartsAt: "2026-11-19T11:15:00.000Z",
        timeZone: "Europe/Oslo",
      }),
    ).toEqual({ title: "Timene dine er dekket", body: "Alle timene dine tor 19.11 har vikar." });
    expect(
      coveredPush({
        firstStartsAt: "2026-11-19T07:30:00.000Z",
        lastStartsAt: "2026-11-20T07:30:00.000Z",
        timeZone: "Europe/Oslo",
      }).body,
    ).toBe("Alle timene dine tor 19.11 til fre 20.11 har vikar.");
  });

  it("passes the rule 11 guard", () => {
    const text = coveredPush({
      firstStartsAt: "2026-11-19T07:30:00.000Z",
      lastStartsAt: "2026-11-19T07:30:00.000Z",
      timeZone: "Europe/Oslo",
    });
    expect(checkOutgoing([text.title, text.body], { names: ["Ingrid Berg"], phrases: [] })).toEqual({ ok: true });
  });
});
