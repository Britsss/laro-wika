import { validateLesson, type LessonContent } from './learning-contracts.ts';
import catalog from '../../../apps/student-godot/content/filipino6.json' with { type: 'json' };

export type StarterLesson = { id:string; grade:6; quarter:number; status:'awaiting_teacher_review'|'approved'; competency:string; curriculum_source:string; curriculum_alignment:{edition:string;page:string;competency:string;quarter_verified:boolean}|null; reviewer:string|null; reviewed_at:string|null; license:string; content:LessonContent };

export const STARTER_LESSONS: StarterLesson[] = catalog.map(({ id, content }) => ({
  id, grade: 6, quarter: 4, status: 'awaiting_teacher_review',
  competency: content.description, curriculum_source: 'Filipino 6 Q4 LAS 1 at LAS 2',
  curriculum_alignment: null, reviewer: null, reviewed_at: null,
  license: 'Original lesson scenarios and games adapted from the supplied learning objectives.',
  content: validateLesson(content, true, true),
}));
export function approvedStarters() { return STARTER_LESSONS.filter(x=>x.status==='approved' && x.reviewer?.trim() && x.reviewed_at && x.curriculum_alignment?.edition.trim() && x.curriculum_alignment.page.trim() && x.curriculum_alignment.competency.trim() && x.curriculum_alignment.quarter_verified); }
