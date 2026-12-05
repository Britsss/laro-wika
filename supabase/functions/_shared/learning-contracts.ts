import { AppError } from './contracts.ts';
import { publicActivity, validateActivities, type Activity } from './activities.ts';

export type ReadingPage = { text: string };
export type Vocabulary = { word: string; meaning: string };
export type ChoiceQuestion = { prompt: string; choices: string[]; correct: number; explanation: string };
export type LessonContent = { kind?: 'lesson' | 'game'; title: string; description: string; topic?: string; pages: ReadingPage[]; glossary: Vocabulary[]; questions: ChoiceQuestion[]; schema_version?: 2; activities?: Activity[] };
export type ReadingProgress = { page: number; complete: boolean };
export type StudentContentEntry = { publication_id: string; lesson_revision: number; schema_version: number; checksum: string; size_bytes: number };
export type StudentContentManifest = { publications: StudentContentEntry[] };
export type StudentContentDownload = StudentContentEntry & { payload: string };
type GameAchievementCategory = 'flashcard' | 'timed' | 'story' | 'matching' | 'sentence' | 'written' | 'spoken' | 'variety' | 'lesson_pair';
export type AchievementDefinition = { id: string; name: string; category: 'reading' | 'activity' | GameAchievementCategory; threshold: number; description: string; sort_order: number };
export type AchievementAward = { student_id: string; achievement_id: string; awarded_at: string; backfilled: boolean };
export type AchievementCounts = { reading: number; activity: number } & Partial<Record<GameAchievementCategory, number>>;
export type AchievementReceipt = { new_achievements: AchievementAward[] };
export type AssessmentReceipt = { id: string; answers: Array<{ choice: number; correct: boolean; explanation: string; correct_choice: number }>; complete: boolean; score: number | null; total: number };

const invalid = () => new AppError(400, 'lesson_invalid', 'Suriin ang pamagat, mga pahina, at tanong.');
function text(value: unknown, max: number, required = true): string {
  if (typeof value !== 'string' || value.length > max || (required && !value.trim()) || /[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(value)) throw invalid();
  return value.trim();
}
export function validateLesson(raw: any, publishing = false, allowHistoricalPractice = false): LessonContent {
  if (!raw || typeof raw !== 'object' || !Array.isArray(raw.pages) || raw.pages.length > 20 || !Array.isArray(raw.questions) || raw.questions.length > 20 || !Array.isArray(raw.glossary) || raw.glossary.length > 40) throw invalid();
  const result: LessonContent = {
    title: text(raw.title, 160), description: text(raw.description, 1000, false),
    pages: raw.pages.map((p: any) => ({ text: text(p?.text, 8000, publishing) })),
    glossary: raw.glossary.map((v: any) => ({ word: text(v?.word, 100), meaning: text(v?.meaning, 1000) })),
    questions: raw.questions.map((q: any) => {
      if (!Array.isArray(q?.choices) || q.choices.length !== 3 || !Number.isInteger(q.correct) || q.correct < 0 || q.correct > 2) throw invalid();
      const choices = q.choices.map((v: unknown) => text(v, 300));
      if (new Set(choices).size !== 3) throw invalid();
      return { prompt: text(q.prompt, 1000), choices, correct: q.correct, explanation: text(q.explanation, 1500) };
    }),
  };
  if (raw.topic !== undefined) {
    const topic = text(raw.topic, 160, false).replace(/\s+/g, ' ');
    if (topic) result.topic = topic;
  }
  if (raw.activities !== undefined) {
    if (raw.schema_version !== 2 || result.questions.length) throw invalid();
    result.schema_version = 2;
    result.activities = validateActivities(raw.activities, publishing && !allowHistoricalPractice);
  }
  if (raw.kind !== undefined && raw.kind !== 'lesson' && raw.kind !== 'game') throw invalid();
  if (raw.kind !== undefined) result.kind = raw.kind;
  if (result.kind === 'game') {
    if (result.pages.length || result.glossary.length || result.questions.length || result.activities?.length !== 1) throw invalid();
  } else if (publishing && !result.pages.length) throw invalid();
  if (new TextEncoder().encode(JSON.stringify(result)).byteLength > 58000) throw new AppError(400, 'lesson_size', 'Masyadong mahaba ang aralin. Hatiin ito sa mas maiikling aralin.');
  return result;
}
export function publicContent(content: LessonContent) {
  return { ...content, ...(content.activities ? {activities:content.activities.map(publicActivity)} : {}), questions: content.questions.map(q => ({ prompt: q.prompt, choices: q.choices })) };
}
