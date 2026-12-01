// Runs one tick against the emulator (decisions/0012). Cloud Scheduler runs
// the tick every minute in the real project, but the emulator does not run
// scheduled functions by itself.
//
// Run from functions/, with the emulators running:
//   npm run tick            one tick for every school
//   npm run clock -- +10m   then travel and tick again
//
// Uses the built functions code (lib/), with the emulator's clock, so the
// time travel from npm run clock applies. Only demo- projects, where every
// message goes to the log gateway: see them with npm run messages.
import { createRequire } from "node:module";
import { join, resolve } from "node:path";

const root = resolve(import.meta.dirname, "..", "..");
const require = createRequire(join(root, "functions", "package.json"));
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { loadClock } = require("./lib/data/dev_clock.js");
const { tickAll } = require("./lib/services/tick.js");
const { selectGateways } = require("./lib/dispatch/gateways.js");
const { SHORT_LINK_BASE } = require("./lib/config.js");

const projectId = process.env.GCLOUD_PROJECT ?? "demo-innhopp";
if (!projectId.startsWith("demo-")) {
  console.error(`Refusing to tick ${projectId}: only demo- projects are allowed.`);
  process.exit(1);
}
process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";

const db = getFirestore(initializeApp({ projectId }));
const clock = await loadClock(db, projectId);
const now = clock.now();
console.log(`Tick at ${now.toLocaleString("nb-NO", { timeZone: "Europe/Oslo" })} (Oslo)`);

// demo- project: both gateways are the log, nothing leaves the machine.
const gateways = selectGateways({ projectId, innhoppEnv: undefined, smsWhitelist: process.env.SMS_WHITELIST }, () => {
  throw new Error("FCM is never used in the emulator");
});

for (const summary of await tickAll({ db, clock, gateways, linkBase: SHORT_LINK_BASE })) {
  const parts = Object.entries({
    "første bølge": summary.firstWave,
    "neste bølge": summary.nextWave,
    bekreftet: summary.confirm,
    eskalert: summary.escalate,
    sendt: summary.dispatched.sent,
    "SMS etter push": summary.dispatched.fallback,
    "stoppet av regel 11": summary.dispatched.blocked,
  })
    .filter(([, ids]) => ids.length > 0)
    .map(([what, ids]) => `${what}: ${ids.join(", ")}`);
  console.log(`  ${summary.schoolId}: ${parts.length > 0 ? parts.join("; ") : "ingenting å gjøre"}`);
  if (summary.alerted.push + summary.alerted.sms > 0) {
    console.log(`  ${summary.schoolId}: varsel om eskalering, ${summary.alerted.push} push og ${summary.alerted.sms} SMS`);
  }
  if (summary.dispatched.smsCapReached) {
    console.log(`  ${summary.schoolId}: SMS-taket for i dag er nådd`);
  }
}
