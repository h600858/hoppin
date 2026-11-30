import { undoUntil } from "../domain/answer_rules";
import { localDateOf } from "../domain/local_day";
import type { Instant, Lesson, Offer, Role, Shift, Subject } from "../generated/types";
import { classNames, clockTime } from "./texts";

// The answer page behind the SMS link, innhopp.no/s/{code} (plan 8.3, sketch
// 03-sms-dyplenke-web.png). Plain HTML from a function, no Flutter: it opens
// fast on mobile data and needs no login (open-questions 6). The link is the
// login: it is personal, tied to one offer, and runs out with the shift.
//
// Two pure parts, so every state and every text is tested without a server:
//   answerState  what the substitute can do now
//   renderAnswerPage  the HTML
// callables/answer_page.ts reads the documents and handles GET and POST.
//
// Opening the page never answers anything. Only pressing a button does (a
// POST), so link previews in messaging apps can never say yes by accident.
//
// Rule 11: the page shows the same facts as the SMS, plus the room and the
// offer's reasons, which are written for the substitute. Never the absent
// person, the absence or student data.

export type AnswerState =
  /** Not answered, still open: yes and no buttons. */
  | { kind: "open"; deadline: Instant }
  /** She said yes and may still undo. */
  | { kind: "claimed"; undoUntil: Instant }
  /** She has it. */
  | { kind: "yours" }
  | { kind: "declined" }
  /** Someone else was first. */
  | { kind: "taken" }
  | { kind: "undone" }
  /** Ran out, withdrawn, or the shift is no longer offered. */
  | { kind: "closed" };

const TAKEN: readonly Shift["status"][] = ["claimed", "confirmed", "completed", "manually_assigned"];

export function answerState(offer: Offer, shift: Shift, now: Instant, undoWindowSeconds: number): AnswerState {
  const mine = shift.assignedSubstituteId === offer.substituteId;
  switch (offer.status) {
    case "accepted": {
      if (!mine) {
        return { kind: "closed" };
      }
      const until = undoUntil(offer.respondedAt ?? now, undoWindowSeconds);
      if (shift.status === "claimed" && Date.parse(now) < Date.parse(until)) {
        return { kind: "claimed", undoUntil: until };
      }
      return TAKEN.includes(shift.status) ? { kind: "yours" } : { kind: "closed" };
    }
    case "sent":
      if (Date.parse(now) >= Date.parse(offer.expiresAt)) {
        return { kind: "closed" };
      }
      if (shift.status === "offering") {
        return { kind: "open", deadline: offer.expiresAt };
      }
      return TAKEN.includes(shift.status) ? { kind: "taken" } : { kind: "closed" };
    case "declined":
      return { kind: "declined" };
    case "superseded":
      return { kind: "taken" };
    case "undone":
      return { kind: "undone" };
    default:
      return { kind: "closed" };
  }
}

// ---------------------------------------------------------------------------

export interface AnswerPageView {
  schoolName: string;
  timeZone: string;
  /** The substitute's own first name, for "Hei Kari". */
  firstName: string;
  role: Role;
  startsAt: Instant;
  endsAt: Instant;
  lessons: readonly Pick<Lesson, "startsAt" | "endsAt" | "className" | "subject" | "room">[];
  reasons: readonly string[];
  state: AnswerState;
  /** The idempotency key for the yes button, new each time the page is shown. */
  formKey: string;
  now: Instant;
  linkExpiresAt: Instant;
}

const SUBJECT_TITLES: Readonly<Record<Subject, string>> = {
  norsk: "Norsk",
  matematikk: "Matematikk",
  engelsk: "Engelsk",
  naturfag: "Naturfag",
  samfunnsfag: "Samfunnsfag",
  krle: "KRLE",
  kunst_og_handverk: "Kunst og håndverk",
  musikk: "Musikk",
  mat_og_helse: "Mat og helse",
  kroppsoving: "Kroppsøving",
  fremmedsprak: "Fremmedspråk",
  valgfag: "Valgfag",
  annet: "Annet",
};

const ROLE_TITLES: Readonly<Record<Role, string>> = { laerer: "Undervisning", assistent: "Assistent", sfo: "SFO" };

const WEEKDAYS = ["Man", "Tir", "Ons", "Tor", "Fre", "Lør", "Søn"];
const MONTHS = ["jan", "feb", "mars", "april", "mai", "juni", "juli", "aug", "sept", "okt", "nov", "des"];

export function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

/** "Tor 19. nov". */
function longDate(instant: Instant, timeZone: string): string {
  const date = localDateOf(instant, timeZone);
  const [y, m, d] = date.split("-").map(Number) as [number, number, number];
  const weekday = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  return `${WEEKDAYS[(weekday + 6) % 7]} ${d}. ${MONTHS[m - 1]}`;
}

/** "i dag", "i morgen", or "tor 19. nov". */
function dayWord(instant: Instant, now: Instant, timeZone: string): string {
  const day = localDateOf(instant, timeZone);
  if (day === localDateOf(now, timeZone)) return "i dag";
  if (day === localDateOf(new Date(Date.parse(now) + 24 * 3600_000).toISOString(), timeZone)) return "i morgen";
  return longDate(instant, timeZone).toLowerCase();
}

/** "5A · Norsk og matematikk", or the role when the lessons have neither. */
function classAndSubject(view: AnswerPageView): string {
  const classes = classNames(view.lessons).join(", ");
  const subjects: string[] = [];
  for (const lesson of view.lessons) {
    if (lesson.subject !== null && !subjects.includes(SUBJECT_TITLES[lesson.subject])) {
      subjects.push(SUBJECT_TITLES[lesson.subject]);
    }
  }
  const subjectText =
    subjects.length <= 1
      ? (subjects[0] ?? "")
      : `${subjects.slice(0, -1).join(", ")} og ${subjects[subjects.length - 1]!.toLowerCase()}`;
  const parts = [classes, subjectText].filter((p) => p !== "");
  return parts.length > 0 ? parts.join(" · ") : ROLE_TITLES[view.role];
}

function minutesUntil(instant: Instant, now: Instant): number {
  return Math.max(0, Math.ceil((Date.parse(instant) - Date.parse(now)) / 60_000));
}

interface Heading {
  title: string;
  lead: string;
}

function heading(view: AnswerPageView): Heading {
  const hello = `Hei ${view.firstName}.`;
  const when = dayWord(view.startsAt, view.now, view.timeZone);
  switch (view.state.kind) {
    case "open":
      return {
        title: view.lessons.length > 1 ? "Kan du ta disse timene?" : "Kan du ta denne timen?",
        lead: `${hello} Vi mangler vikar ${when}.`,
      };
    case "claimed":
    case "yours":
      return { title: "Oppdraget er ditt", lead: `${hello} Takk! Vi sees ${when} kl. ${clockTime(view.startsAt, view.timeZone)}.` };
    case "declined":
      return { title: "Takk for svar", lead: `${hello} Du har sagt nei til dette oppdraget.` };
    case "taken":
      return { title: "Oppdraget er tatt", lead: `${hello} En annen vikar rakk det først. Takk likevel!` };
    case "undone":
      return { title: "Du har angret", lead: `${hello} Oppdraget går videre til andre vikarer.` };
    case "closed":
      return { title: "Oppdraget er ikke lenger ledig", lead: `${hello} Det trengs ikke noe svar fra deg.` };
  }
}

function lessonRows(view: AnswerPageView): string {
  if (view.lessons.length <= 1) {
    return "";
  }
  const rows = view.lessons
    .map((l) => {
      const what = [l.className, l.subject === null ? null : SUBJECT_TITLES[l.subject], l.room === null ? null : `rom ${l.room}`]
        .filter((p): p is string => p !== null)
        .join(" · ");
      const time = `${clockTime(l.startsAt, view.timeZone)}–${clockTime(l.endsAt, view.timeZone)}`;
      return `<li><span class="t">${time}</span> ${escapeHtml(what)}</li>`;
    })
    .join("");
  return `<p class="label">Timer</p><ul class="lessons">${rows}</ul>`;
}

function actions(view: AnswerPageView): string {
  const key = `<input type="hidden" name="key" value="${escapeHtml(view.formKey)}">`;
  const state = view.state;
  if (state.kind === "open") {
    const deadline = clockTime(state.deadline, view.timeZone);
    const minutes = minutesUntil(state.deadline, view.now);
    return `
<p class="deadline">Svar innen ${minutes} minutter (kl. ${deadline}). Først til mølla.</p>
<form method="post">${key}
  <button class="primary" name="action" value="yes">Ja, jeg tar den</button>
  <button class="secondary" name="action" value="no">Kan ikke denne gangen</button>
  <button class="text" name="action" value="no_day">Jeg kan ikke noe i dag</button>
</form>`;
  }
  if (state.kind === "claimed") {
    return `
<p class="note">Ombestemt deg? Du kan angre til kl. ${clockTime(state.undoUntil, view.timeZone)}.</p>
<form method="post">${key}
  <button class="secondary" name="action" value="undo">Angre</button>
</form>`;
  }
  return "";
}

const STYLE = `
*{box-sizing:border-box}
body{margin:0;background:#F3F9F5;color:#16271F;font:16px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
.bar{height:6px;background:#4CAE7D}
main{max-width:480px;margin:0 auto;padding:24px 16px 32px}
.school{color:#2D7D5A;font-size:13px;font-weight:700;letter-spacing:.6px;text-transform:uppercase;margin:0 0 12px}
h1{font-size:28px;font-weight:800;letter-spacing:-.4px;line-height:1.15;margin:0 0 8px}
.lead{color:#3E4B46;margin:0 0 20px}
.card{background:#fff;border:1px solid #DDE7E1;border-radius:16px;padding:16px 20px;margin-bottom:20px}
.label{color:#56635E;font-size:12px;font-weight:700;letter-spacing:.6px;text-transform:uppercase;margin:12px 0 2px}
.label:first-child{margin-top:0}
.big{font-size:19px;font-weight:700;margin:0}
.row{display:flex;gap:32px;margin-top:4px}
.value{font-weight:600;margin:0}
.lessons{list-style:none;padding:0;margin:4px 0 0;color:#3E4B46}
.lessons .t{font-weight:600;color:#16271F}
.reasons{margin:0;color:#3E4B46}
.deadline{color:#A8370B;font-weight:600;margin:0 0 16px}
.note{color:#3E4B46;margin:0 0 16px}
button{display:block;width:100%;min-height:56px;border-radius:99px;font:inherit;font-weight:700;margin-bottom:12px;cursor:pointer}
.primary{background:#2D7D5A;color:#fff;border:0;font-size:18px}
.primary:active{background:#1F5C41}
.secondary{background:#fff;color:#16271F;border:1px solid #DDE7E1}
.text{background:none;border:0;color:#2D7D5A;min-height:44px;font-weight:600}
footer{color:#56635E;font-size:13px;text-align:center;margin-top:32px}
`;

export function renderAnswerPage(view: AnswerPageView): string {
  const { title, lead } = heading(view);
  const tz = view.timeZone;
  const reasons =
    view.state.kind === "open" && view.reasons.length > 0
      ? `<p class="label">Godt å vite</p><p class="reasons">${view.reasons.map(escapeHtml).join(" ")}</p>`
      : "";
  return `<!DOCTYPE html>
<html lang="nb">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">
<title>${escapeHtml(title)} · Innhopp</title>
<style>${STYLE}</style>
</head>
<body>
<div class="bar"></div>
<main>
<p class="school">${escapeHtml(view.schoolName)}</p>
<h1>${escapeHtml(title)}</h1>
<p class="lead">${escapeHtml(lead)}</p>
<section class="card">
  <p class="label">Klasse og fag</p>
  <p class="big">${escapeHtml(classAndSubject(view))}</p>
  <div class="row">
    <div><p class="label">Dag</p><p class="value">${longDate(view.startsAt, tz)}</p></div>
    <div><p class="label">Tid</p><p class="value">${clockTime(view.startsAt, tz)} til ${clockTime(view.endsAt, tz)}</p></div>
  </div>
  ${lessonRows(view)}
  ${reasons}
</section>
${actions(view)}
<footer>Lenken er personlig og utløper ${longDate(view.linkExpiresAt, tz).toLowerCase()} kl. ${clockTime(view.linkExpiresAt, tz)}.<br>Ingen innlogging nødvendig.</footer>
</main>
</body>
</html>
`;
}

/** The page for a link that does not exist or has run out. Says nothing about which. */
export function renderGonePage(): string {
  return `<!DOCTYPE html>
<html lang="nb">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">
<title>Lenken virker ikke · Innhopp</title>
<style>${STYLE}</style>
</head>
<body>
<div class="bar"></div>
<main>
<h1>Lenken virker ikke lenger</h1>
<p class="lead">Den er utløpt, eller adressen er ikke helt riktig. Har du fått en ny melding, bruk lenken i den.</p>
</main>
</body>
</html>
`;
}
