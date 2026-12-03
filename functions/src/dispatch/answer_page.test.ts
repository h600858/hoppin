import { describe, expect, it } from "vitest";
import type { Offer, Shift } from "../generated/types";
import { offer as buildOffer } from "../testing/builders";
import { type AnswerPageView, answerState, escapeHtml, renderAnswerPage, renderGonePage } from "./answer_page";

// Thursday 19 November 2026. The offer was sent 06:30 local (05:30 UTC) and
// is open until 07:00 local (06:00 UTC).

const NOW = "2026-11-19T05:40:00.000Z";

function offer(overrides: Partial<Offer> = {}): Offer {
  return buildOffer({ expiresAt: "2026-11-19T06:00:00.000Z", ...overrides });
}

function shift(overrides: Partial<Shift> = {}): Shift {
  return {
    tenantId: "fjellvik",
    schoolId: "bjorkelia",
    absenceId: "abs-anne",
    date: "2026-11-19",
    startsAt: "2026-11-19T07:30:00.000Z",
    endsAt: "2026-11-19T13:00:00.000Z",
    role: "laerer",
    lessons: [
      {
        startsAt: "2026-11-19T07:30:00.000Z",
        endsAt: "2026-11-19T08:15:00.000Z",
        className: "5A",
        subject: "norsk",
        grade: 5,
        room: "204",
        timetableEntryId: "tt-1",
      },
    ],
    requiresFormalCompetence: false,
    substituteNote: null,
    status: "offering",
    deadlineAt: "2026-11-19T06:00:00.000Z",
    assignedSubstituteId: null,
    assignedAt: null,
    createdAt: "2026-11-18T20:30:00.000Z",
    ...overrides,
  };
}

const kari = { assignedSubstituteId: "sub-kari", assignedAt: "2026-11-19T05:39:30.000Z" };

describe("answerState", () => {
  it("is open while the offer is sent and the shift is offered", () => {
    expect(answerState(offer(), shift(), NOW, 60)).toEqual({ kind: "open", deadline: "2026-11-19T06:00:00.000Z" });
  });

  it("is closed when the offer has run out, even before the tick notices", () => {
    expect(answerState(offer(), shift(), "2026-11-19T06:00:00.000Z", 60)).toEqual({ kind: "closed" });
  });

  it("is taken when someone else has the shift", () => {
    expect(answerState(offer(), shift({ status: "claimed", assignedSubstituteId: "sub-ola" }), NOW, 60).kind).toBe("taken");
    expect(answerState(offer({ status: "superseded" }), shift({ status: "confirmed" }), NOW, 60).kind).toBe("taken");
  });

  it("can be undone within the undo window after a yes", () => {
    const yes = offer({ status: "accepted", respondedAt: "2026-11-19T05:39:30.000Z" });
    expect(answerState(yes, shift({ status: "claimed", ...kari }), NOW, 60)).toEqual({
      kind: "claimed",
      undoUntil: "2026-11-19T05:40:30.000Z",
    });
  });

  it("is hers once the undo window is over", () => {
    const yes = offer({ status: "accepted", respondedAt: "2026-11-19T05:30:00.000Z" });
    expect(answerState(yes, shift({ status: "claimed", ...kari }), NOW, 60).kind).toBe("yours");
    expect(answerState(yes, shift({ status: "confirmed", ...kari }), NOW, 60).kind).toBe("yours");
  });

  it("remembers a no and an undo", () => {
    expect(answerState(offer({ status: "declined" }), shift(), NOW, 60).kind).toBe("declined");
    expect(answerState(offer({ status: "undone" }), shift(), NOW, 60).kind).toBe("undone");
  });

  it.each(["expired", "withdrawn", "queued"] as const)("is closed when the offer is %s", (status) => {
    expect(answerState(offer({ status }), shift(), NOW, 60).kind).toBe("closed");
  });

  it("is closed when the shift is cancelled or escalated", () => {
    expect(answerState(offer(), shift({ status: "withdrawn" }), NOW, 60).kind).toBe("closed");
    expect(answerState(offer(), shift({ status: "escalated" }), NOW, 60).kind).toBe("closed");
  });
});

function view(overrides: Partial<AnswerPageView> = {}): AnswerPageView {
  const s = shift();
  return {
    schoolName: "Bjørkelia skole",
    timeZone: "Europe/Oslo",
    firstName: "Kari",
    role: s.role,
    startsAt: s.startsAt,
    endsAt: s.endsAt,
    lessons: s.lessons,
    reasons: ["Du har hatt 5A tolv ganger i høst."],
    state: { kind: "open", deadline: "2026-11-19T06:00:00.000Z" },
    formKey: "key-12345678",
    now: NOW,
    linkExpiresAt: s.endsAt,
    ...overrides,
  };
}

describe("renderAnswerPage", () => {
  it("shows the offer as in sketch 03, with yes and no", () => {
    const html = renderAnswerPage(view());
    expect(html).toContain("<h1>Kan du ta denne timen?</h1>");
    expect(html).toContain("Hei Kari. Vi mangler vikar i dag.");
    expect(html).toContain("5A · Norsk");
    expect(html).toContain("Tor 19. nov");
    expect(html).toContain("08:30 til 14:00");
    expect(html).toContain("Du har hatt 5A tolv ganger i høst.");
    expect(html).toContain("Svar innen 20 minutter (kl. 07:00). Først til mølla.");
    expect(html).toContain('value="yes">Ja, jeg tar den</button>');
    expect(html).toContain('value="no">Kan ikke denne gangen</button>');
    expect(html).toContain('value="no_day">');
    expect(html).toContain('<input type="hidden" name="key" value="key-12345678">');
    expect(html).toContain("utløper tor 19. nov kl. 14:00");
  });

  it("says i morgen the evening before", () => {
    expect(renderAnswerPage(view({ now: "2026-11-18T19:00:00.000Z" }))).toContain("Vi mangler vikar i morgen.");
  });

  it("lists the lessons when there are several", () => {
    const s = shift();
    const lessons = [
      s.lessons[0]!,
      { ...s.lessons[0]!, startsAt: "2026-11-19T08:30:00.000Z", endsAt: "2026-11-19T09:15:00.000Z", subject: "matematikk" as const, room: null },
    ];
    const html = renderAnswerPage(view({ lessons }));
    expect(html).toContain("<h1>Kan du ta disse timene?</h1>");
    expect(html).toContain("5A · Norsk og matematikk");
    expect(html).toContain('<span class="t">08:30–09:15</span> 5A · Norsk · rom 204');
    expect(html).toContain('<span class="t">09:30–10:15</span> 5A · Matematikk</li>');
  });

  it("shows the role when the lessons have no class or subject", () => {
    const lessons = [{ ...shift().lessons[0]!, className: null, subject: null }];
    expect(renderAnswerPage(view({ role: "sfo", lessons }))).toContain('<p class="big">SFO</p>');
  });

  it("offers undo after a yes, without the yes and no buttons", () => {
    const html = renderAnswerPage(view({ state: { kind: "claimed", undoUntil: "2026-11-19T05:40:30.000Z" } }));
    expect(html).toContain("<h1>Oppdraget er ditt</h1>");
    expect(html).toContain("Du kan angre til kl. 06:40.");
    expect(html).toContain('value="undo">Angre</button>');
    expect(html).not.toContain('value="yes"');
  });

  it.each([
    [{ kind: "yours" } as const, "Oppdraget er ditt"],
    [{ kind: "declined" } as const, "Takk for svar"],
    [{ kind: "taken" } as const, "Oppdraget er tatt"],
    [{ kind: "undone" } as const, "Du har angret"],
    [{ kind: "closed" } as const, "Oppdraget er ikke lenger ledig"],
  ])("shows %j with no form", (state, title) => {
    const html = renderAnswerPage(view({ state }));
    expect(html).toContain(`<h1>${title}</h1>`);
    expect(html).not.toContain("<form");
    expect(html).not.toContain("Godt å vite");
  });

  it("escapes everything that comes from data", () => {
    const html = renderAnswerPage(view({ schoolName: "<script>x</script>", reasons: ['"><img src=x>'] }));
    expect(html).not.toContain("<script>x");
    expect(html).not.toContain("<img");
    expect(html).toContain("&lt;script&gt;");
  });

  it("loads nothing from other sites: no scripts, fonts or images", () => {
    const html = renderAnswerPage(view());
    expect(html).not.toMatch(/<script|<link|<img|https?:\/\//);
  });
});

describe("renderGonePage", () => {
  it("says the link no longer works, without saying why", () => {
    expect(renderGonePage()).toContain("Lenken virker ikke lenger");
  });
});

describe("escapeHtml", () => {
  it("escapes the five characters", () => {
    expect(escapeHtml(`<a href="x" title='y'>&</a>`)).toBe("&lt;a href=&quot;x&quot; title=&#39;y&#39;&gt;&amp;&lt;/a&gt;");
  });
});
