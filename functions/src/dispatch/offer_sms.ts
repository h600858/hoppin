import { fitsOneSms, toGsm7 } from "./gsm7";
import { classNames, clockTime, type OfferTextFacts, ROLE_WORDS, shortDate, smsSubjects } from "./texts";

// The SMS that asks a substitute to take a shift (plan 8.3):
//
//   Vikar tor 19.11 kl 08:30-14:00, 5A norsk/matte, Bjørkelia skole. Svar: innhopp.no/s/K7m2pQx4
//
// It must fit in one segment: 160 GSM-7 characters. When it does not, the
// text is shortened in steps, and the first version that fits is used:
//   1. everything
//   2. without the subjects
//   3. without the classes too
// When not even the shortest fits (a very long school name), the shortest is
// sent anyway. Two segments cost more, but a message that never goes out
// costs a lesson without a teacher.
//
// The time is written with a plain hyphen: an en dash is not in GSM-7 and
// would make the message three times as expensive.

export function offerSms(facts: OfferTextFacts, link: string): string {
  const { timeZone } = facts;
  const when = `${ROLE_WORDS[facts.role]} ${shortDate(facts.startsAt, timeZone)} kl ${clockTime(facts.startsAt, timeZone)}-${clockTime(facts.endsAt, timeZone)}`;
  const classes = classNames(facts.lessons).join("/");
  const subjects = smsSubjects(facts.lessons).join("/");
  const ending = `${facts.schoolName}. Svar: ${link}`;

  // Longest first.
  const versions = [
    [when, [classes, subjects].filter((p) => p !== "").join(" "), ending],
    [when, classes, ending],
    [when, ending],
  ].map((parts) => toGsm7(parts.filter((p) => p !== "").join(", ")));

  return versions.find(fitsOneSms) ?? versions[versions.length - 1]!;
}
