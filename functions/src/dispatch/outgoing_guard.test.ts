import { describe, expect, it } from "vitest";
import { checkOutgoing } from "./outgoing_guard";

const none = { names: [], phrases: [] };

describe("checkOutgoing (rule 11)", () => {
  it("lets an ordinary offer through", () => {
    const sms = "Vikar tor 19.11 kl 08:30-14:00, 5A norsk/matte, Bjørkelia skole. Svar: innhopp.no/s/K7m2pQx4";
    expect(checkOutgoing([sms], { names: ["Anne Lærer"], phrases: ["Tannlegetime kl 10"] })).toEqual({ ok: true });
  });

  it("stops the absent person's name, in any case and spacing", () => {
    expect(checkOutgoing(["Vikar for anne  LÆRER i 5A"], { names: ["Anne Lærer"], phrases: [] })).toEqual({
      ok: false,
      problem: "name",
    });
  });

  it("only matches whole names", () => {
    expect(checkOutgoing(["Annedalen skole"], { names: ["Anne"], phrases: [] })).toEqual({ ok: true });
  });

  it("stops the absence comment", () => {
    expect(checkOutgoing(["Hun er på kurs i Oslo"], { names: [], phrases: ["kurs i Oslo"] })).toEqual({
      ok: false,
      problem: "phrase",
    });
  });

  it("does not check very short comments as phrases", () => {
    expect(checkOutgoing(["5A norsk"], { names: [], phrases: ["5A", null] })).toEqual({ ok: true });
  });

  it.each(["syk", "Sykemeldt", "legetime", "tannlege", "sykehuset", "permisjon", "gravid", "begravelse", "psykisk"])(
    "stops the word %s",
    (word) => {
      expect(checkOutgoing([`Vikar fordi ${word}.`], none)).toEqual({ ok: false, problem: "sensitive_word" });
    },
  );

  it.each(["Sykkylven skole", "Legevegen skole", "Kolleger i 5A", "Privilegert"])("lets %s through", (text) => {
    expect(checkOutgoing([text], none)).toEqual({ ok: true });
  });

  it("checks every part of the message", () => {
    expect(checkOutgoing(["Vikar tor 19.11", "Læreren er syk"], none).ok).toBe(false);
  });

  it("never repeats what it found", () => {
    const result = checkOutgoing(["Anne Lærer er syk"], { names: ["Anne Lærer"], phrases: [] });
    expect(JSON.stringify(result)).not.toContain("Anne");
  });
});
