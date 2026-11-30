import type { Lesson } from "../generated/types";

// A shift is a list of lessons (decisions/0010). Several parts of the engine
// ask the same question for every lesson ("does the substitute teach this
// subject?", "do they know this class?") and need one number for the whole
// shift. This is that one number: the average, weighted by how long each
// lesson is, so a double lesson counts twice.

/**
 * The average of value(lesson) over the lessons, weighted by duration.
 *
 * - A 90 minute lesson counts twice as much as a 45 minute one.
 * - Lessons without length (startsAt equal to endsAt) get no weight.
 * - If no lesson has a length, every lesson counts the same.
 * - An empty list gives 0. The schema requires at least one lesson, so this
 *   only protects against broken input.
 */
export function byLessonDuration(lessons: readonly Lesson[], value: (lesson: Lesson) => number): number {
  if (lessons.length === 0) {
    return 0;
  }

  let totalMinutes = 0;
  let weightedSum = 0;

  for (const lesson of lessons) {
    const minutes = (Date.parse(lesson.endsAt) - Date.parse(lesson.startsAt)) / 60000;
    if (minutes > 0) {
      totalMinutes += minutes;
      weightedSum += value(lesson) * minutes;
    }
  }
  if (totalMinutes ===0){
    const sum = lessons.reduce((acc, lesson) => acc + value(lesson), 0);
    return sum / lessons.length;
  }
  return weightedSum / totalMinutes;
}
