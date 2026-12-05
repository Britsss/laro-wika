import { AppError, requireUuid } from './contracts.ts';
import { validateLesson } from './learning-contracts.ts';
import { actor, type RecordData, type Services, type Store } from './service.ts';
import { evaluateActivity, type Activity } from './activities.ts';
import { approvedStarters, STARTER_LESSONS } from './starter-library.ts';
import { teacherReport } from './teacher-report.ts';

const denied = () => new AppError(403, 'not_allowed', 'Hindi available ang klase o aralin para sa account na ito.');
const conflict = () => new AppError(409, 'operation_conflict', 'Nagbago ang bersiyon. Buksan muli ang aralin para makuha ang kasalukuyang bersiyon.');
const archived = () => new AppError(409, 'lesson_archived', 'Naka-archive ang aralin. Maipapasa ang nakabinbing gawain kapag ibinalik ito.');
const revisionActions = ['save_revision', 'discard_revision', 'publish_revision'];
const studentWrites = ['reading', 'start_attempt', 'answer', 'start_activity', 'submit_activity', 'advance_activity', 'pause_activity', 'resume_activity'];

async function lessonSnapshot(store: Store, lesson: RecordData, revision: number) {
  if ((lesson.lesson_revision ?? 1) === revision) return lesson;
  const row = await store.one('lw_lesson_revisions', { lesson_id: lesson.id, lesson_revision: revision });
  if (!row) throw conflict();
  return { ...lesson, lesson_revision: revision, content: row.content };
}

export async function learningAction(s: Services, token: string, body: RecordData): Promise<RecordData> {
  const who = await actor(s, token);
  const teacher = who.role === 'teacher';
  if (teacher && body.action === 'starter_library') return {lessons:approvedStarters(),pending_review:STARTER_LESSONS.length-approvedStarters().length};
  if (teacher && body.action === 'copy_starter') {
    const source=approvedStarters().find(x=>x.id===body.starter_id);
    if(!source) throw new AppError(404,'starter_unavailable','Hindi pa aprubado o available ang aralin.');
    return await learningAction(s,token,{action:'save_draft',class_id:body.class_id,lesson_id:body.lesson_id,operation_id:body.operation_id,version:0,content:source.content});
  }
  if (!teacher && (who.profile.must_change_password || !who.profile.enrollment_confirmed)) throw denied();
  if (body.action === 'operation_status') {
    const op = await s.store.one('lw_learning_operations', { id: requireUuid(body.operation_id), actor_id: who.user.id });
    return { confirmed: !!op, result: op?.result ?? null };
  }
  const classId = teacher ? requireUuid(body.class_id) : who.profile.class_id;
  const classroom = await s.store.one('lw_classes', teacher && ['workspace','report'].includes(body.action) ? { id: classId } : { id: classId, active: true });
  if (!classroom || (teacher && classroom.teacher_id !== who.profile.id)) throw denied();
  if (body.action === 'report') {
    if (!teacher) throw denied();
    return teacherReport(s.store, classId, body);
  }
  if (teacher && ['archive_lesson', 'restore_lesson'].includes(body.action)) {
    requireUuid(body.lesson_id); requireUuid(body.operation_id);
    if (!Number.isInteger(body.version) || body.version < 1) throw conflict();
    return s.store.rpc('lw_set_lesson_archive', { p_actor: who.user.id, p_action: body.action, p_body: body });
  }
  if (teacher && revisionActions.includes(body.action)) {
    requireUuid(body.lesson_id); requireUuid(body.operation_id);
    if (!Number.isInteger(body.version) || body.version < 1) throw conflict();
    const write = { ...body };
    if (write.action === 'save_revision') {
      write.content = validateLesson(write.content);
      if (write.content.kind === 'game') throw denied();
    } else if (write.action === 'publish_revision') {
      const draft = await s.store.one('lw_lesson_drafts', { id: write.lesson_id, teacher_id: who.profile.id, class_id: classId });
      if (!draft?.published || draft.content.kind === 'game') throw denied();
      // A retry after publication has no private draft. The transaction checks the receipt first.
      if (draft.version === write.version && draft.revision_content) validateLesson(draft.revision_content, true);
    }
    return s.store.rpc('lw_save_lesson_revision', { p_actor: who.user.id, p_action: write.action, p_body: write });
  }

  const publications = await s.store.many('lw_lessons', { class_id: classId }, 'id');
  const archivedIds = new Set(publications.filter(item => item.archived_at != null).map(item => item.id));
  let lessons = publications.filter(item => !archivedIds.has(item.id));
  lessons.sort((a, b) => new Date(a.published_at).getTime() - new Date(b.published_at).getTime() || a.id.localeCompare(b.id));
  if (!teacher && body.lesson_revision !== undefined &&
      (!Number.isInteger(body.lesson_revision) || body.lesson_revision < 1 || body.lesson_revision > 2147483647)) throw conflict();
  const reading = !teacher && ['workspace', 'content_manifest', 'download_content'].includes(body.action)
    ? await s.store.many('lw_reading', { student_id: who.profile.id }, 'lesson_id') : [];
  if (!teacher && ['workspace', 'content_manifest', 'download_content'].includes(body.action)) {
    const pins = new Map(reading.map(row => [row.lesson_id, row.lesson_revision ?? 1]));
    if (body.action === 'download_content') {
      const id = requireUuid(body.lesson_id);
      if (archivedIds.has(id)) throw archived();
      lessons = lessons.filter(lesson => lesson.id === id);
    }
    lessons = await Promise.all(lessons.map(lesson => {
      const selected = pins.get(lesson.id) ?? (body.supports_lesson_revisions === true ? lesson.lesson_revision ?? 1 : 1);
      // Downloads for a stale manifest are rejected so the client can refresh its workspace.
      if (body.action === 'download_content' && body.lesson_revision !== undefined && body.lesson_revision !== selected) throw conflict();
      const { archived_at, ...content } = lesson;
      return lessonSnapshot(s.store, content, selected);
    }));
  }
  // Hash the exact UTF-8 payload, rather than a client reserialization of JSONB.
  if (!teacher && ['content_manifest', 'download_content'].includes(body.action)) {
    const encode = async (lesson: RecordData) => {
      const payload = JSON.stringify(lesson);
      const bytes = new TextEncoder().encode(payload);
      const checksum = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)), x => x.toString(16).padStart(2, '0')).join('');
      return { publication_id: lesson.id, lesson_revision: lesson.lesson_revision ?? 1, schema_version: lesson.content.schema_version ?? 1, checksum, size_bytes: bytes.byteLength, payload };
    };
    if (body.action === 'download_content') {
      const lesson = lessons.find(x => x.id === requireUuid(body.lesson_id));
      if (!lesson) throw denied();
      return await encode(lesson);
    }
    return { publications: await Promise.all(lessons.map(async lesson => {
      const { payload, ...entry } = await encode(lesson);
      return entry;
    })) };
  }
  if (body.action === 'workspace') {
    if (teacher) {
      const drafts = await s.store.many('lw_lesson_drafts', { class_id: classId, teacher_id: who.profile.id });
      const supportsArchive = publications.some(item => 'archived_at' in item);
      const includeArchive = body.supports_lesson_archive === true && supportsArchive;
      const archiveDates = new Map(publications.map(item => [item.id, item.archived_at]));
      return { lessons, supports_lesson_archive: supportsArchive,
        drafts: includeArchive ? drafts.map(draft => ({ ...draft, archived_at: archiveDates.get(draft.id) ?? null })) : drafts.filter(draft => !archivedIds.has(draft.id)),
        students: (await s.store.many('lw_students', { class_id: classId })).map(x => ({ id: x.id, username: x.username, first_name: x.first_name, last_name: x.last_name, status: x.status, must_change_password: x.must_change_password, enrollment_confirmed: x.enrollment_confirmed })) };
    }
    const attempts = await s.store.many('lw_attempts', { student_id: who.profile.id }, 'id');
    const lessonIds = new Set(publications.filter(x => x.content.kind !== 'game').map(x => x.id));
    const [achievement_catalog, gameAchievementCounts] = await Promise.all([
      s.store.many('lw_achievement_catalog'),
      s.store.rpc('lw_game_achievement_counts', { p_student: who.profile.id }),
    ]);
    achievement_catalog.sort((a, b) => a.sort_order - b.sort_order);
    return { lessons, archived_lesson_ids: [...archivedIds], reading, attempts, voice_answers: true, activity_attempts: await s.store.many('lw_activity_attempts', { student_id: who.profile.id }, 'id'), achievement_catalog,
      achievements: await s.store.many('lw_student_achievements', { student_id: who.profile.id }),
      achievement_counts: { ...gameAchievementCounts, reading: reading.filter(x => x.complete && lessonIds.has(x.lesson_id)).length,
        activity: attempts.filter(x => x.complete && lessonIds.has(x.lesson_id)).length } };
  }
  if (!teacher && studentWrites.includes(body.action) && archivedIds.has(body.lesson_id)) {
    const previous = await s.store.one('lw_learning_operations', { id: requireUuid(body.operation_id), actor_id: who.user.id });
    if (!previous) throw archived();
    // Existing receipts remain replayable, with the original payload checks below.
    lessons = publications;
  }
  if (!teacher && ['start_activity','submit_activity','advance_activity','pause_activity','resume_activity'].includes(body.action)) {
    requireUuid(body.operation_id); requireUuid(body.lesson_id);
    if (body.input_method !== undefined && body.action !== 'submit_activity') throw new AppError(400, 'activity_invalid', 'Hindi wastong paraan ng pagsagot.');
    if (!lessons.some(x=>x.id===body.lesson_id) || typeof body.activity_id!=='string') throw denied();
    const previous=await s.store.one('lw_learning_operations',{id:body.operation_id});
    if (previous) {
      // JSONB canonicalizes keys, so compare objects independent of insertion order.
      const stable=(v:any):string=>JSON.stringify(v && typeof v==='object' ? Array.isArray(v)?v.map(x=>JSON.parse(stable(x))):Object.fromEntries(Object.keys(v).sort().map(k=>[k,JSON.parse(stable(v[k]))])):v);
      if(previous.actor_id!==who.user.id || previous.action!==body.action || stable(previous.body)!==stable(body)) throw new AppError(409,'operation_conflict','Hindi tugma ang kahilingan.');
      return previous.result;
    }
    if (body.practice!==undefined && typeof body.practice!=='boolean') throw new AppError(400,'practice','Hindi wastong pagsasanay.');
    let feedback={};
    if(body.action!=='start_activity') {
      requireUuid(body.attempt_id);
      const attempt=await s.store.one('lw_activity_attempts',{id:body.attempt_id,student_id:who.profile.id,lesson_id:body.lesson_id,activity_id:body.activity_id});
      if(!attempt) throw denied();
      if(body.action==='submit_activity') {
        if(!Number.isInteger(body.index) || body.index!==attempt.answers.length) throw new AppError(409,'operation_conflict','Naitala na o hindi pa handa ang tanong.');
        const revision = attempt.lesson_revision ?? 1;
        if (body.lesson_revision !== undefined && body.lesson_revision !== revision) throw conflict();
        const key = revision === 1
          ? (await s.store.one('lw_activity_keys', { lesson_id: body.lesson_id, activity_id: body.activity_id }))?.content
          : (await s.store.one('lw_lesson_revisions', { lesson_id: body.lesson_id, lesson_revision: revision }))
            ?.activities.find((item: Activity) => item.id === body.activity_id);
        if (!key) throw denied();
        feedback=evaluateActivity(key as Activity,body.index,body.response,body.input_method,attempt.kind);
      }
    }
    return await s.store.rpc('lw_activity_write',{p_actor:who.user.id,p_version:who.profile.password_version,p_action:body.action,p_body:body,p_feedback:feedback});
  }
  const write = { ...body };
  requireUuid(write.operation_id); requireUuid(write.lesson_id);
  if (teacher && write.action === 'save_draft') {
    if (!Number.isInteger(write.version) || write.version < 0) throw new AppError(400, 'version', 'Suriin muli ang bersiyon ng draft.');
    write.content = validateLesson(write.content);
  } else if (teacher && write.action === 'publish') {
    const draft = await s.store.one('lw_lesson_drafts', { id: write.lesson_id, teacher_id: who.profile.id, class_id: classId });
    if (!draft) throw denied();
    validateLesson(draft.content, true);
    if (!Number.isInteger(write.version)) throw new AppError(400, 'version', 'Suriin muli ang bersiyon ng draft.');
  } else if (!teacher && ['reading', 'start_attempt', 'answer'].includes(write.action)) {
    if (!lessons.some(x => x.id === write.lesson_id)) throw denied();
    if (write.action === 'reading' && (!Number.isInteger(write.page) || typeof write.complete !== 'boolean')) throw new AppError(400, 'reading', 'Hindi wastong pahina.');
    if (write.action === 'answer' && (!Number.isInteger(write.index) || !Number.isInteger(write.choice))) throw new AppError(400, 'answer', 'Pumili ng sagot.');
  } else throw denied();
  return await s.store.rpc('lw_learning_write', { p_actor: who.user.id, p_version: who.user.app_metadata?.lw_password_version ?? 0, p_action: write.action, p_body: write });
}
