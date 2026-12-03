import type { ConfigChange, ConfigRefusal, ConfigSwitches, Instant, SchoolConfig } from "../generated/types";

// An admin turns dispatch or a hard filter on or off in admin web
// (plan 9.3, step 11A, decisions/0020). Pure: updateSchoolConfig in
// services/school_config.ts reads the config, checks the version and writes
// what this returns, both as the new config and as a version in the log.
//
// settings is the whole wanted state of the six switches:
//   dispatchEnabled                     the kill switch, on config itself
//   roleMatch, timeCollision,
//   classBlocks, workingTimeLimits,
//   alreadyAsked                        hard filters, under config.filters
// The police certificate is not a switch at all (rule 10), so it cannot be
// turned off here even by mistake.
//
// The rules, in this order:
//   reason_missing  the reason is empty or only spaces
//   no_change       every switch is as it was
// Otherwise ok, with:
//   config   a copy of current with the six switches from settings, version
//            one up, updatedAt now and updatedBy the admin. Everything else
//            (weights, waves, the other filters) exactly as before.
//   changes  one entry per switch that changed, { setting, from, to }, in the
//            order of SWITCHES below
//   reason   trimmed
//
// Helpers you can use: SWITCHES (the six, in order) and switchesOf(config)
// (the six as they are now, so before[s] and settings[s] can be compared).

/** The six switches, in the order the screen shows them. */
export const SWITCHES = [
  "dispatchEnabled",
  "roleMatch",
  "timeCollision",
  "classBlocks",
  "workingTimeLimits",
  "alreadyAsked",
] as const satisfies readonly (keyof ConfigSwitches)[];

/** The switches as they are in a config. */
export function switchesOf(config: SchoolConfig): ConfigSwitches {
  return {
    dispatchEnabled: config.dispatchEnabled,
    roleMatch: config.filters.roleMatch,
    timeCollision: config.filters.timeCollision,
    classBlocks: config.filters.classBlocks,
    workingTimeLimits: config.filters.workingTimeLimits,
    alreadyAsked: config.filters.alreadyAsked,
  };
}

export type ConfigChangePlan =
  | { ok: true; config: SchoolConfig; changes: ConfigChange[]; reason: string }
  | { ok: false; refusal: Exclude<ConfigRefusal, "stale_version"> };

/** Written by Eirik in step 11A. The tests in config_change.test.ts say what it must do. */
export function planConfigChange(
  current: SchoolConfig,
  settings: ConfigSwitches,
  reason: string,
  by: string,
  now: Instant,
): ConfigChangePlan {
    const why = reason.trim();
  if (why === "") {
    return { ok: false, refusal: "reason_missing" };
  }

  const before = switchesOf(current);
  const changes: ConfigChange[] = SWITCHES.filter((s) => before[s] !== settings[s]).map((s) => ({
    setting: s,
    from: before[s],
    to: settings[s],
  }));
  if (changes.length === 0) {
    return { ok: false, refusal: "no_change" };
  }

  const config: SchoolConfig = {
    ...current,
    version: current.version + 1,
    updatedAt: now,
    updatedBy: by,
    dispatchEnabled: settings.dispatchEnabled,
    filters: {
      ...current.filters,
      roleMatch: settings.roleMatch,
      timeCollision: settings.timeCollision,
      classBlocks: settings.classBlocks,
      workingTimeLimits: settings.workingTimeLimits,
      alreadyAsked: settings.alreadyAsked,
    },
  };
  return { ok: true, config, changes, reason: why };
}
