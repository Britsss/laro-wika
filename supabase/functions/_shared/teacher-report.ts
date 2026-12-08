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

type Grade = { student_id: string; activity_id: string | null; lesson_revision: number; score: number; total: number };

function reportGrades(legacy: RecordData[], activities: RecordData[], range: DateRange): Grade[] {
  const grades: Grade[] = [];
  const mirrored = new Set(activities.filter(row => row.kind === 'assessment' && row.complete).map(row => row.id));
  for (const row of activities) {
    if (row.kind !== 'assessment' || !inRange(row.updated_at, range)) continue;
    const total = (row.answers ?? []).reduce((sum: number, answer: RecordData) => sum + (answer.total ?? 1), 0);
    if (gradedPercentage(row, total) !== undefined)
      grades.push({ student_id: row.student_id, activity_id: row.activity_id, lesson_revision: row.lesson_revision ?? 1, score: row.score, total });
  }
  for (const row of legacy) {
    if (!mirrored.has(row.id) && inRange(row.recorded_at, range) && gradedPercentage(row, row.total) !== undefined)
      grades.push({ student_id: row.student_id, activity_id: null, lesson_revision: row.lesson_revision ?? 1, score: row.score, total: row.total });
  }
  return grades;
}

function learnerIdentity(row: RecordData) {
  const { id, first_name, last_name, username } = row;
  return { id, first_name, last_name, username };
}

async function reportMilestones(store: Store, students: RecordData[], range: DateRange) {
  const catalog = await store.many('lw_achievement_catalog');
  const batches = [];
  for (let offset = 0; offset < students.length; offset += 12) {
    batches.push(...await Promise.all(students.slice(offset, offset + 12)
      .map(student => store.many('lw_student_achievements', { student_id: student.id }, 'achievement_id'))));
  }
  const counts = new Map<string, number>();
  for (const award of batches.flat()) {
    if (inRange(award.awarded_at, range)) counts.set(award.achievement_id, (counts.get(award.achievement_id) ?? 0) + 1);
  }
  return catalog.sort((a, b) => a.sort_order - b.sort_order)
    .filter(item => counts.has(item.id))
    .map(({ id, name }) => ({ id, name, count: counts.get(id) }));
}

async function publicationRecords(store: Store, lessonId: string, studentId?: string) {
  const scope = { lesson_id: lessonId, ...(studentId ? { student_id: studentId } : {}) };
  const [reading, legacy, activities] = await Promise.all([
    store.many('lw_reading', scope, 'student_id'),
    store.many('lw_attempts', scope, 'id'),
    store.many('lw_activity_attempts', scope, 'id'),
  ]);
  return { reading, legacy, activities };
}

function confirmedReadings(reading: RecordData[], range: DateRange) {
  return reading.filter(row => row.complete && !row.pending_sync && inRange(row.completed_at, range));
}

async function learnerReport(store: Store, classId: string, id: string, range: DateRange, topic?: string) {
  const learner = await store.one('lw_students', { class_id: classId, id });
  if (!learner) throw new AppError(403, 'not_allowed', 'Hindi available ang mag-aaral sa klaseng ito.');
  const lessons = (await store.many('lw_lessons', { class_id: classId }, 'id'))
    .filter(lesson => topic === undefined || topicFor(lesson).key === topic);
  let reading_count = 0;
  const assessments = [];
  for (let offset = 0; offset < lessons.length; offset += 6) {
    const batch = await Promise.all(lessons.slice(offset, offset + 6).map(async lesson => ({
      lesson, ...await publicationRecords(store, lesson.id, id),
    })));
    for (const { lesson, reading, legacy, activities } of batch) {
      if (lesson.content.kind !== 'game') reading_count += confirmedReadings(reading, range).length;
      const grades = reportGrades(legacy, activities, range);
      const current = lesson.lesson_revision ?? 1;
      const historical = new Set(grades.map(grade => grade.lesson_revision).filter(revision => revision !== current));
      const contentByRevision = new Map([[current, lesson.content]]);
      for (const revision of historical) {
        const snapshot = await store.one('lw_lesson_revisions', { lesson_id: lesson.id, lesson_revision: revision });
        if (snapshot) contentByRevision.set(revision, snapshot.content);
      }
      for (const { activity_id, lesson_revision, score, total } of grades) {
        const content = contentByRevision.get(lesson_revision) ?? lesson.content;
        const activity = content.activities?.find((item: RecordData) => item.id === activity_id);
        assessments.push({ lesson_id: lesson.id, lesson_revision, title: content.title,
          activity_title: activity?.title ?? 'Pili-salita', mode: activity?.mode ?? 'multiple_choice', score, total });
      }
    }
  }
  assessments.sort((a, b) => a.title.localeCompare(b.title, 'fil') || a.activity_title.localeCompare(b.activity_title, 'fil'));
  const milestones = await reportMilestones(store, [learner], range);
  return { learner: learnerIdentity(learner), reading_count, assessments, milestones };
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

  const roster = await store.many('lw_students', { class_id: classId }, 'id');
  const learners = new Map(roster.map(student => [student.id, {
    ...learnerIdentity(student), reading_count: 0, graded_count: 0, has_records: false,
  }]));
  const summaries = new Map<string, { sum: number; attempts: number }>();
  // Bound concurrent reads for classes with many publications.
  for (let offset = 0; offset < publications.length; offset += 6) {
    const batch = await Promise.all(publications.slice(offset, offset + 6).map(async publication => ({
      publication, ...await publicationRecords(store, publication.id),
    })));
    for (const { publication, reading, legacy, activities } of batch) {
      const summary = summaries.get(publication.topic) ?? { sum: 0, attempts: 0 };
      for (const entry of confirmedReadings(reading, range)) {
        const learner = learners.get(entry.student_id);
        if (learner) learner.reading_count++;
      }
      for (const row of reading) {
        const learner = learners.get(row.student_id);
        if (learner && inRange(row.complete ? row.completed_at : row.updated_at, range)) learner.has_records = true;
      }
      const mirroredDates = new Map(activities.filter(row => row.kind === 'assessment' && row.complete).map(row => [row.id, row.updated_at]));
      for (const row of legacy) {
        const learner = learners.get(row.student_id);
        if (learner && inRange(mirroredDates.get(row.id) ?? row.recorded_at, range)) learner.has_records = true;
      }
      for (const row of activities) {
        const learner = learners.get(row.student_id);
        if (learner && inRange(row.updated_at, range)) learner.has_records = true;
      }
      for (const grade of reportGrades(legacy, activities, range)) {
        const learner = learners.get(grade.student_id);
        if (!learner) continue;
        learner.graded_count++;
        summary.sum += 100 * grade.score / grade.total;
        summary.attempts++;
      }
      summaries.set(publication.topic, summary);
    }
  }
  const learner_list = Array.from(learners.values()).sort((a, b) =>
    a.first_name.localeCompare(b.first_name, 'fil') || a.last_name.localeCompare(b.last_name, 'fil') || a.id.localeCompare(b.id));
  const topic_summaries = Array.from(summaries, ([key, {sum, attempts}]) => ({
    ...topics.get(key)!, attempts, average: attempts ? sum / attempts : null,
  })).sort((a, b) => (a.average ?? Infinity) - (b.average ?? Infinity) || a.label.localeCompare(b.label, 'fil'));
  return {
    topics: Array.from(topics.values()).sort((a, b) => a.label.localeCompare(b.label, 'fil')),
    publications, topic_summaries, learner_list,
    class_progress: { total: learner_list.length, reading: learner_list.filter(row => row.reading_count > 0).length,
      graded: learner_list.filter(row => row.graded_count > 0).length },
    milestones: await reportMilestones(store, roster, range),
  };
}

export async function teacherReport(store: Store, classId: string, body: RecordData) {
  const from = parseDate(body.date_from);
  const to = parseDate(body.date_to);
  if (from !== undefined && to !== undefined && from > to) {
    throw new AppError(400, 'report_filter', 'Dapat mauna ang petsang Mula sa petsang Hanggang.');
  }
  const range = { from, until: to === undefined ? undefined : to + dayMs };
  if (body.learner_id !== undefined) {
    if (body.lesson_id !== undefined) throw new AppError(400, 'report_filter', 'Pumili ng ulat ng mag-aaral o aralin.');
    if (body.topic !== undefined && (typeof body.topic !== 'string' || !body.topic.length || body.topic.length > 320)) {
      throw new AppError(400, 'report_filter', 'Suriin ang piniling paksa.');
    }
    return learnerReport(store, classId, requireUuid(body.learner_id), range, body.topic);
  }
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
  // Choice indexes, pair IDs and word tokens only have meaning within the graded revision.
  const historical = new Set<number>();
  for (const student of rows) {
    for (const attempt of [student.attempt, ...student.activity_attempts]) {
      if (!attempt?.answers?.length || attempt.kind === 'practice') continue;
      const revision = attempt.lesson_revision ?? 1;
      if (revision !== (lesson.lesson_revision ?? 1)) historical.add(revision);
    }
  }
  const review_revisions: Record<string, RecordData> = {};
  for (const revision of historical) {
    const snapshot = await store.one('lw_lesson_revisions', { lesson_id: lesson.id, lesson_revision: revision });
    if (snapshot) {
      const { questions, activities } = snapshot.content;
      review_revisions[revision] = { questions, activities };
    }
  }
  return { lesson, achievement_catalog, students: awards, review_revisions };
}
