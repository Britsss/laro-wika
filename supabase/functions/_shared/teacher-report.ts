import { AppError, requireUuid } from './contracts.ts';
import { MODES } from './activities.ts';
import type { RecordData, Store } from './service.ts';

type DateRange = { from?: number; until?: number };
type Topic = { key: string; label: string };
const dayMs = 86_400_000;
const manilaOffsetMs = 8 * 3_600_000;

function parseDate(value: unknown): number | undefined {
  if (value === undefined) return;
  const invalid = () => new AppError(400, 'report_filter', 'Gamitin ang YYYY-MM-DD para sa petsa ng ulat.');
  if (typeof value !== 'string' || !/^(?!0000)\d{4}-\d{2}-\d{2}$/.test(value)) throw invalid();
  const date = new Date(value + 'T00:00:00Z');
  if (!Number.isFinite(date.getTime()) || date.toISOString().slice(0, 10) !== value) throw invalid();
  return date.getTime() - manilaOffsetMs;
}

function inRange(value: string | Date | null | undefined, range: DateRange): boolean {
  if (range.from === undefined && range.until === undefined) return true;
  if (!value) return false;
  const timestamp = new Date(value).getTime();
  return Number.isFinite(timestamp) &&
    (range.from === undefined || timestamp >= range.from) &&
    (range.until === undefined || timestamp < range.until);
}

function topicFor(lesson: RecordData): Topic {
  const label = (lesson.content.topic || lesson.content.title).trim().replace(/\s+/g, ' ').normalize('NFC');
  return { key: label.toLowerCase(), label };
}

function gradedPercentage(attempt: RecordData, possible: number): number | undefined {
  if (!attempt.complete || attempt.pending_sync || !Number.isFinite(attempt.score) ||
      !Number.isFinite(possible) || possible <= 0 || attempt.score < 0 || attempt.score > possible) return;
  return 100 * attempt.score / possible;
}

async function overview(store: Store, classId: string, body: RecordData, range: DateRange) {
  const lessons = await store.many('lw_lessons', { class_id: classId }, 'id');
  lessons.sort((a, b) => a.content.title.localeCompare(b.content.title, 'fil') || a.id.localeCompare(b.id));
  const topics = new Map<string, Topic>();
  const publications = [];
  if (body.topic !== undefined && (typeof body.topic !== 'string' || !body.topic.length || body.topic.length > 320)) {
    throw new AppError(400, 'report_filter', 'Suriin ang piniling paksa.');
  }
  for (const lesson of lessons) {
    const topic = topicFor(lesson);
    if (!topics.has(topic.key)) topics.set(topic.key, topic);
    if (body.topic === undefined || body.topic === topic.key) {
      publications.push({ id: lesson.id, title: lesson.content.title, topic: topic.key });
    }
  }

  const summaries = new Map<string, { sum: number; attempts: number }>();
  // Limit parallel reads as each publication can have multiple pages of attempts.
  const batchSize = 6;
  for (let offset = 0; offset < publications.length; offset += batchSize) {
    const batch = await Promise.all(publications.slice(offset, offset + batchSize).map(async publication => {
      const scope = { lesson_id: publication.id, complete: true };
      const [legacy, activities] = await Promise.all([
        store.many('lw_attempts', scope, 'id'),
        store.many('lw_activity_attempts', { ...scope, kind: 'assessment' }, 'id'),
      ]);
      return { publication, legacy, activities };
    }));
    for (const { publication, legacy, activities } of batch) {
      const mirrored = new Set(activities.map(activity => activity.id));
      const summary = summaries.get(publication.topic) ?? { sum: 0, attempts: 0 };
      const add = (attempt: RecordData, total: number) => {
        const percentage = gradedPercentage(attempt, total);
        if (percentage === undefined) return;
        summary.sum += percentage;
        summary.attempts++;
      };
      for (const activity of activities) {
        if (!inRange(activity.updated_at, range)) continue;
        const total = (activity.answers ?? []).reduce((sum: number, answer: RecordData) => sum + (answer.total ?? 1), 0);
        add(activity, total);
      }
      for (const attempt of legacy) {
        if (!mirrored.has(attempt.id) && inRange(attempt.recorded_at, range)) add(attempt, attempt.total);
      }
      summaries.set(publication.topic, summary);
    }
  }
  const topic_summaries = Array.from(summaries, ([key, {sum, attempts}]) => ({
    ...topics.get(key)!, attempts, average: attempts ? sum / attempts : null,
  })).sort((a, b) => (a.average ?? Infinity) - (b.average ?? Infinity) || a.label.localeCompare(b.label, 'fil'));
  return {
    topics: Array.from(topics.values()).sort((a, b) => a.label.localeCompare(b.label, 'fil')),
    publications, topic_summaries,
  };
}

export async function teacherReport(store: Store, classId: string, body: RecordData) {
  const from = parseDate(body.date_from);
  const to = parseDate(body.date_to);
  if (from !== undefined && to !== undefined && from > to) {
    throw new AppError(400, 'report_filter', 'Dapat mauna ang petsang Mula sa petsang Hanggang.');
  }
  const range = { from, until: to === undefined ? undefined : to + dayMs };
  if (body.lesson_id === undefined) return overview(store, classId, body, range);

  if ((body.mode && !MODES.includes(body.mode)) || (body.completion && !['complete', 'unfinished'].includes(body.completion))) {
    throw new AppError(400, 'report_filter', 'Suriin ang piniling uri ng laro o katayuan.');
  }
  const lesson = await store.one('lw_lessons', { id: requireUuid(body.lesson_id), class_id: classId });
  if (!lesson) throw new AppError(403, 'not_allowed', 'Hindi available ang klase o aralin para sa account na ito.');
  const studentFilter = body.student_id ? { id: requireUuid(body.student_id) } : {};
  const scope = { lesson_id: lesson.id, ...(body.student_id ? { student_id: studentFilter.id } : {}) };
  const [students, reading, attempts, activities, achievement_catalog] = await Promise.all([
    store.many('lw_students', { class_id: classId, ...studentFilter }, 'id'),
    store.many('lw_reading', scope, 'student_id'),
    !body.mode || body.mode === 'multiple_choice' ? store.many('lw_attempts', scope, 'id') : [],
    store.many('lw_activity_attempts', { ...scope, ...(body.mode ? { mode: body.mode } : {}) }, 'id'),
    store.many('lw_achievement_catalog'),
  ]);
  const readingByStudent = new Map(reading.filter(row => inRange(row.complete ? row.completed_at : row.updated_at, range))
    .map(row => [row.student_id, row]));
  const mirroredDates = new Map(activities.filter(row => row.kind === 'assessment' && row.mode === 'multiple_choice' && row.complete)
    .map(row => [row.id, row.updated_at]));
  const attemptByStudent = new Map(attempts.filter(row => inRange(mirroredDates.get(row.id) ?? row.recorded_at, range))
    .map(row => [row.student_id, row]));
  const activitiesByStudent = new Map<string, RecordData[]>();
  for (const row of activities) {
    if (!inRange(row.updated_at, range)) continue;
    const records = activitiesByStudent.get(row.student_id) ?? [];
    records.push(row);
    activitiesByStudent.set(row.student_id, records);
  }
  const rows = students.map(({ id, first_name, last_name, username, status }) => ({
    id, first_name, last_name, username, status,
    reading: readingByStudent.get(id) ?? null, attempt: attemptByStudent.get(id) ?? null,
    activity_attempts: activitiesByStudent.get(id) ?? [],
  })).filter(row => {
    if (!body.completion) return true;
    const complete = body.mode || lesson.content.kind === 'game'
      ? row.activity_attempts.some(activity => activity.complete) || Boolean(row.attempt?.complete)
      : Boolean(row.reading?.complete);
    return complete === (body.completion === 'complete');
  });
  const awards = [];
  const batchSize = 12;
  for (let offset = 0; offset < rows.length; offset += batchSize) {
    const batch = await Promise.all(rows.slice(offset, offset + batchSize).map(async row => ({
      ...row, achievements: await store.many('lw_student_achievements', { student_id: row.id }),
    })));
    awards.push(...batch);
  }
  achievement_catalog.sort((a, b) => a.sort_order - b.sort_order);
  return { lesson, achievement_catalog, students: awards };
}
