import { AppError, requireUuid } from './contracts.ts';
import { validateLesson } from './learning-contracts.ts';
import { actor, type RecordData, type Services } from './service.ts';
import { MODES, evaluateActivity, type Activity } from './activities.ts';
import { approvedStarters, STARTER_LESSONS } from './starter-library.ts';

const denied = () => new AppError(403, 'not_allowed', 'Hindi available ang klase o aralin para sa account na ito.');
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
  const lessons = await s.store.many('lw_lessons', { class_id: classId });
  lessons.sort((a, b) => new Date(a.published_at).getTime() - new Date(b.published_at).getTime() || a.id.localeCompare(b.id));
  // Hash the exact UTF-8 payload, rather than a client reserialization of JSONB.
  if (!teacher && ['content_manifest', 'download_content'].includes(body.action)) {
    const encode = async (lesson: RecordData) => {
      const payload = JSON.stringify(lesson);
      const bytes = new TextEncoder().encode(payload);
      const checksum = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)), x => x.toString(16).padStart(2, '0')).join('');
      return { publication_id: lesson.id, schema_version: lesson.content.schema_version ?? 1, checksum, size_bytes: bytes.byteLength, payload };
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
    if (teacher) return { lessons, drafts: await s.store.many('lw_lesson_drafts', { class_id: classId, teacher_id: who.profile.id }), students: (await s.store.many('lw_students', { class_id: classId })).map(x => ({ id: x.id, username: x.username, first_name: x.first_name, last_name: x.last_name, status: x.status, must_change_password: x.must_change_password, enrollment_confirmed: x.enrollment_confirmed })) };
    const reading = await s.store.many('lw_reading', { student_id: who.profile.id });
    const attempts = await s.store.many('lw_attempts', { student_id: who.profile.id });
    const lessonIds = new Set(lessons.filter(x => x.content.kind !== 'game').map(x => x.id));
    const achievement_catalog = await s.store.many('lw_achievement_catalog');
    achievement_catalog.sort((a, b) => a.sort_order - b.sort_order);
    return { lessons, reading, attempts, activity_attempts: await s.store.many('lw_activity_attempts',{student_id:who.profile.id}), achievement_catalog,
      achievements: await s.store.many('lw_student_achievements', { student_id: who.profile.id }),
      achievement_counts: { reading: reading.filter(x => x.complete && lessonIds.has(x.lesson_id)).length,
        activity: attempts.filter(x => x.complete && lessonIds.has(x.lesson_id)).length } };
  }
  if (body.action === 'report' && teacher) {
    if ((body.mode && !MODES.includes(body.mode)) || (body.completion && !['complete','unfinished'].includes(body.completion))) throw new AppError(400,'report_filter','Suriin ang piniling uri ng laro o katayuan.');
    const lesson = lessons.find(x => x.id === requireUuid(body.lesson_id));
    if (!lesson) throw denied();
    let students = await s.store.many('lw_students', { class_id: classId });
    if (body.student_id) students = students.filter(x=>x.id===requireUuid(body.student_id));
    const reading = await s.store.many('lw_reading', { lesson_id: lesson.id });
    const attempts = await s.store.many('lw_attempts', { lesson_id: lesson.id });
    const awards = (await Promise.all(students.map(x => s.store.many('lw_student_achievements', { student_id: x.id })))).flat();
    const achievement_catalog = (await s.store.many('lw_achievement_catalog')).sort((a, b) => a.sort_order - b.sort_order);
    let activityAttempts=await s.store.many('lw_activity_attempts',{lesson_id:lesson.id});
    if (body.mode) activityAttempts=activityAttempts.filter(a=>a.mode===body.mode);
    const rows=students.map(x=>({ id:x.id,first_name:x.first_name,last_name:x.last_name,username:x.username,status:x.status,achievements:awards.filter(a=>a.student_id===x.id),reading:reading.find(r=>r.student_id===x.id)??null,attempt:attempts.find(a=>a.student_id===x.id)??null,activity_attempts:activityAttempts.filter(a=>a.student_id===x.id) }));
    return { lesson,achievement_catalog,students:rows.filter(x=>!body.completion || (body.completion==='complete' ? ((body.mode || lesson.content.kind === 'game') ? x.activity_attempts.some(a=>a.complete) : x.reading?.complete) : body.completion==='unfinished' ? ((body.mode || lesson.content.kind === 'game') ? !x.activity_attempts.some(a=>a.complete) : !x.reading?.complete) : true)) };
  }
  if (!teacher && ['start_activity','submit_activity','advance_activity','pause_activity','resume_activity'].includes(body.action)) {
    requireUuid(body.operation_id); requireUuid(body.lesson_id);
    if (!lessons.some(x=>x.id===body.lesson_id) || typeof body.activity_id!=='string') throw denied();
    const previous=await s.store.one('lw_learning_operations',{id:body.operation_id});
    if (previous) {
      // JSONB canonicalizes keys, so compare objects independent of insertion order.
      const stable=(v:any):string=>JSON.stringify(v && typeof v==='object' ? Array.isArray(v)?v.map(x=>JSON.parse(stable(x))):Object.fromEntries(Object.keys(v).sort().map(k=>[k,JSON.parse(stable(v[k]))])):v);
      if(previous.actor_id!==who.user.id || previous.action!==body.action || stable(previous.body)!==stable(body)) throw new AppError(409,'operation_conflict','Hindi tugma ang kahilingan.');
      return previous.result;
    }
    if (body.practice!==undefined && typeof body.practice!=='boolean') throw new AppError(400,'practice','Hindi wastong pagsasanay.');
    const key=await s.store.one('lw_activity_keys',{lesson_id:body.lesson_id,activity_id:body.activity_id});
    if(!key) throw denied();
    let feedback={};
    if(body.action!=='start_activity') {
      requireUuid(body.attempt_id);
      const attempt=await s.store.one('lw_activity_attempts',{id:body.attempt_id,student_id:who.profile.id,lesson_id:body.lesson_id,activity_id:body.activity_id});
      if(!attempt) throw denied();
      if(body.action==='submit_activity') {
        if(!Number.isInteger(body.index) || body.index!==attempt.answers.length) throw new AppError(409,'operation_conflict','Naitala na o hindi pa handa ang tanong.');
        feedback=evaluateActivity(key.content as Activity,body.index,body.response);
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
