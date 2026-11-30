// Shows the latest messages in the emulator: what would have been sent, to
// whom, and the answer link to open in a browser (step 8). Nothing leaves the
// machine in the emulator: every push and SMS goes to the log gateway and is
// stored in the messages collection.
//
// Run from functions/, with the emulators running:
//   npm run messages            the 20 newest
//   npm run messages -- 50      the 50 newest
//
// The answer link points at the functions emulator, since innhopp.no is not
// running on your machine. Only demo- projects.
import { createRequire } from "node:module";
import { join, resolve } from "node:path";

const root = resolve(import.meta.dirname, "..", "..");
const require = createRequire(join(root, "functions", "package.json"));
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { REGION } = require("./lib/config.js");

const projectId = process.env.GCLOUD_PROJECT ?? "demo-innhopp";
if (!projectId.startsWith("demo-")) {
  console.error(`Refusing to read messages in ${projectId}: only demo- projects are allowed.`);
  process.exit(1);
}
process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
const functionsHost = process.env.FUNCTIONS_EMULATOR_HOST ?? "127.0.0.1:5001";

const limit = Number(process.argv[2] ?? 20);
const db = getFirestore(initializeApp({ projectId }));
const snap = await db.collection("messages").orderBy("createdAt", "desc").limit(limit).get();
if (snap.empty) {
  console.log("Ingen meldinger ennå. Kjør npm run tick etter stilletiden.");
  process.exit(0);
}

const oslo = (ts) => ts.toDate().toLocaleString("nb-NO", { timeZone: "Europe/Oslo" });
for (const doc of snap.docs.reverse()) {
  const m = doc.data();
  const to = m.channel === "sms" ? m.to : `push til ${m.recipientId}`;
  console.log(`${oslo(m.createdAt)}  ${m.channel.toUpperCase()}  ${m.status}  ${to}`);
  if (m.title) console.log(`  ${m.title}`);
  console.log(`  ${m.body}`);
  const code = /\/s\/([A-Za-z0-9]{8})$/.exec(m.body)?.[1];
  if (code) {
    console.log(`  Åpne: http://${functionsHost}/${projectId}/${REGION}/answerPage/s/${code}`);
  }
  console.log("");
}
