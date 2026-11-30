// Time travel in the emulator (decisions/0012). Every function adds the
// offset in devClock/offset to the real time, so waves, deadlines and quiet
// hours can be tested without waiting.
//
// Run from functions/:
//   npm run clock                         show the offset and the emulator's time
//   npm run clock -- +9h                  travel 9 hours ahead (also 30m, 2d, -1h)
//   npm run clock -- 2026-12-01T06:30     travel to a local time in Europe/Oslo
//   npm run clock -- reset                back to the real time
//
// Only demo- projects, like the seed.
import { createRequire } from "node:module";
import { join, resolve } from "node:path";

const root = resolve(import.meta.dirname, "..", "..");
const require = createRequire(join(root, "functions", "package.json"));
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");
const { validate } = require("./lib/schema/validate.js");
const { localToInstant } = require("./lib/domain/local_day.js");

const projectId = process.env.GCLOUD_PROJECT ?? "demo-innhopp";
if (!projectId.startsWith("demo-")) {
  console.error(`Refusing to change the clock in ${projectId}: only demo- projects are allowed.`);
  process.exit(1);
}
process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";

const db = getFirestore(initializeApp({ projectId }));
const ref = db.collection("devClock").doc("offset");

const UNITS = { m: 60_000, h: 3_600_000, d: 86_400_000 };

function parse(arg, currentOffset) {
  if (arg === "reset") return 0;
  const relative = /^([+-])(\d+)([mhd])$/.exec(arg);
  if (relative) {
    const [, sign, amount, unit] = relative;
    return currentOffset + (sign === "-" ? -1 : 1) * Number(amount) * UNITS[unit];
  }
  const absolute = /^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2})$/.exec(arg);
  if (absolute) {
    return Date.parse(localToInstant(absolute[1], absolute[2], "Europe/Oslo")) - Date.now();
  }
  console.error(`Do not understand "${arg}". Use +9h, -30m, 2d, 2026-12-01T06:30 or reset.`);
  process.exit(1);
}

function show(offsetMs) {
  const now = new Date(Date.now() + offsetMs);
  const local = now.toLocaleString("nb-NO", { timeZone: "Europe/Oslo" });
  const hours = (offsetMs / 3_600_000).toFixed(2);
  console.log(`Emulator time: ${local} (Oslo), offset ${hours} h`);
}

const snap = await ref.get();
const current = snap.exists ? snap.data().offsetMs : 0;
const arg = process.argv[2];
if (arg === undefined) {
  show(current);
  process.exit(0);
}

const offsetMs = Math.round(parse(arg, current));
const doc = { offsetMs, updatedAt: new Date().toISOString() };
const result = validate("devClock", doc);
if (!result.ok) {
  console.error(result.errors.join("; "));
  process.exit(1);
}
await ref.set({ offsetMs, updatedAt: Timestamp.fromDate(new Date(doc.updatedAt)) });
show(offsetMs);
