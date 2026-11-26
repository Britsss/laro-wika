-- Native profile and standalone game support; historical publications stay unchanged.
alter table public.lw_students add column display_name text
 check (display_name is null or (length(btrim(display_name)) between 1 and 120 and display_name !~ '[[:cntrl:]]'));
create function public.lw_update_student_profile(p_actor uuid,p_version integer,p_body jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.lw_students; r public.lw_learning_operations; result jsonb;
 op uuid:=(p_body->>'operation_id')::uuid; n text:=btrim(p_body->>'display_name');
begin
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
 select * into s from public.lw_students where auth_user_id=p_actor for update;
 if not found or s.status<>'active' or s.must_change_password or not s.enrollment_confirmed or s.password_version<>p_version then raise exception 'not_owned'; end if;
 perform 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id
 where c.id=s.class_id and c.active and t.active for share of c,t;
 if not found then raise exception 'not_owned'; end if;
 if n is null or length(n) not between 1 and 120 or n ~ '[[:cntrl:]]' or p_body->>'action' is distinct from 'update_student_profile' then raise exception 'operation_conflict'; end if;
 select * into r from public.lw_learning_operations where id=op;
 if found then
  if r.actor_id<>p_actor or r.action<>'update_student_profile' or r.body<>p_body then raise exception 'operation_conflict'; end if;
  return r.result;
 end if;
 update public.lw_students set display_name=n where id=s.id;
 result:=jsonb_build_object('display_name',n);
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,'update_student_profile',p_body,result);
 return result;
end; $$;
revoke all on function public.lw_update_student_profile(uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function public.lw_update_student_profile(uuid,integer,jsonb) to service_role;

create or replace function public.lw_learning_write_v1(p_actor uuid,p_version integer,p_action text,p_body jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 op uuid := (p_body->>'operation_id')::uuid;
 lid uuid := (p_body->>'lesson_id')::uuid;
 cid uuid;
 teacher boolean;
 student public.lw_students;
 draft public.lw_lesson_drafts;
 lesson public.lw_lessons;
 attempt public.lw_attempts;
 receipt public.lw_learning_operations;
 result jsonb;
 payload jsonb;
 questions jsonb;
 question jsonb;
 feedback jsonb;
 idx integer;
 choice integer;
 correct_count integer;
begin
 -- Serialize all operations by authenticated account, including identical retries.
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
 select exists(select 1 from public.lw_teachers where id=p_actor and active) into teacher;
 if not teacher then
  select * into student from public.lw_students where auth_user_id=p_actor for share;
  if not found or student.status<>'active' or student.must_change_password or not student.enrollment_confirmed or student.password_version<>p_version then raise exception 'not_owned'; end if;
  perform 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id where c.id=student.class_id and c.active and t.active for share of c,t;
  if not found then raise exception 'not_owned'; end if;
 end if;
 select * into receipt from public.lw_learning_operations where id=op;
 if found then
  if receipt.actor_id<>p_actor or receipt.action<>p_action or receipt.body<>p_body then raise exception 'operation_conflict'; end if;
  return receipt.result;
 end if;
 if teacher then
  if p_action='save_draft' then
   if coalesce(p_body->'content'->>'kind','lesson') not in ('lesson','game') then raise exception 'operation_conflict'; end if;
   if p_body->'content'->>'kind'='game' and
    (jsonb_array_length(p_body->'content'->'pages')<>0 or jsonb_array_length(p_body->'content'->'glossary')<>0 or
     jsonb_array_length(p_body->'content'->'questions')<>0 or coalesce(jsonb_array_length(p_body->'content'->'activities'),0)<>1 or
     p_body->'content'->>'schema_version' is distinct from '2') then raise exception 'operation_conflict'; end if;
   cid := (p_body->>'class_id')::uuid;
   perform 1 from public.lw_classes where id=cid and teacher_id=p_actor and active for share;
   if not found then raise exception 'not_owned'; end if;
   select * into draft from public.lw_lesson_drafts where id=lid for update;
   if found then
    if draft.teacher_id<>p_actor or draft.class_id<>cid then raise exception 'not_owned'; end if;
    if draft.published or draft.version<>(p_body->>'version')::integer then raise exception 'operation_conflict'; end if;
    update public.lw_lesson_drafts set content=p_body->'content',version=version+1,updated_at=now() where id=lid returning * into draft;
   else
    if (p_body->>'version')::integer<>0 then raise exception 'operation_conflict'; end if;
    insert into public.lw_lesson_drafts(id,teacher_id,class_id,content) values(lid,p_actor,cid,p_body->'content') returning * into draft;
   end if;
   result := jsonb_build_object('draft',to_jsonb(draft));
  elsif p_action='publish' then
   select * into draft from public.lw_lesson_drafts where id=lid for update;
   if not found or draft.teacher_id<>p_actor then raise exception 'not_owned'; end if;
   perform 1 from public.lw_classes where id=draft.class_id and teacher_id=p_actor and active for share;
   if not found then raise exception 'not_owned'; end if;
   if draft.published or draft.version<>(p_body->>'version')::integer or (coalesce(draft.content->>'kind','lesson')<>'game' and jsonb_array_length(draft.content->'pages')=0) then raise exception 'operation_conflict'; end if;
   questions := draft.content->'questions';
   select coalesce(jsonb_agg(q - 'correct' - 'explanation'),'[]') into payload from jsonb_array_elements(questions) q;
   insert into public.lw_lessons(id,teacher_id,class_id,content) values(lid,p_actor,draft.class_id,jsonb_set(draft.content,'{questions}',payload));
   insert into public.lw_lesson_keys(lesson_id,questions) values(lid,questions);
   update public.lw_lesson_drafts set published=true where id=lid;
   result := jsonb_build_object('lesson_id',lid,'published',true);
  else raise exception 'not_owned'; end if;
 else
  select * into lesson from public.lw_lessons where id=lid and class_id=student.class_id;
  if not found then raise exception 'not_owned'; end if;
  if p_action='reading' then
   idx := (p_body->>'page')::integer;
   if idx<0 or idx>=jsonb_array_length(lesson.content->'pages') or (coalesce((p_body->>'complete')::boolean,false) and idx<>jsonb_array_length(lesson.content->'pages')-1) then raise exception 'operation_conflict'; end if;
   insert into public.lw_reading(student_id,lesson_id,page,complete) values(student.id,lid,idx,coalesce((p_body->>'complete')::boolean,false))
   on conflict(student_id,lesson_id) do update set page=excluded.page,complete=lw_reading.complete or excluded.complete,updated_at=now();
   select jsonb_build_object('reading',to_jsonb(r)) into result from public.lw_reading r where student_id=student.id and lesson_id=lid;
  elsif p_action in ('start_attempt','answer') then
   perform 1 from public.lw_reading where student_id=student.id and lesson_id=lid and complete;
   if not found then raise exception 'not_owned'; end if;
   select k.questions into questions from public.lw_lesson_keys k where lesson_id=lid;
   if jsonb_array_length(questions)=0 then raise exception 'operation_conflict'; end if;
   insert into public.lw_attempts(student_id,lesson_id,total) values(student.id,lid,jsonb_array_length(questions)) on conflict(student_id,lesson_id) do nothing;
   select * into attempt from public.lw_attempts where student_id=student.id and lesson_id=lid for update;
   if p_action='answer' then
    idx := (p_body->>'index')::integer; choice := (p_body->>'choice')::integer;
    if attempt.complete or idx<>jsonb_array_length(attempt.answers) or choice<0 or choice>2 then raise exception 'operation_conflict'; end if;
    question := questions->idx;
    feedback := jsonb_build_object('choice',choice,'correct',choice=(question->>'correct')::integer,'correct_choice',(question->>'correct')::integer,'explanation',question->>'explanation');
    attempt.answers := attempt.answers || jsonb_build_array(feedback);
    attempt.complete := jsonb_array_length(attempt.answers)=attempt.total;
    select count(*)::integer into correct_count from jsonb_array_elements(attempt.answers) a where (a->>'correct')::boolean;
    update public.lw_attempts set answers=attempt.answers,complete=attempt.complete,score=case when attempt.complete then correct_count else null end where id=attempt.id returning * into attempt;
   end if;
   result := jsonb_build_object('attempt',to_jsonb(attempt));
  else raise exception 'not_owned'; end if;
 end if;
 if not teacher then
  result := result || jsonb_build_object('new_achievements',
   case when (p_action='reading' and (result->'reading'->>'complete')::boolean)
    or (p_action='answer' and (result->'attempt'->>'complete')::boolean)
   then public.lw_award_achievements(student.id,false) else '[]'::jsonb end);
 end if;
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
 return result;
end; $$;


create or replace function public.lw_activity_write(p_actor uuid,p_version integer,p_action text,p_body jsonb,p_feedback jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 s public.lw_students; a public.lw_activity_attempts; k public.lw_activity_keys;
 receipt public.lw_learning_operations; op uuid:=(p_body->>'operation_id')::uuid;
 lid uuid:=(p_body->>'lesson_id')::uuid; aid text:=p_body->>'activity_id';
 desired_kind text; result jsonb; feedback jsonb:=p_feedback; awards jsonb:='[]';
 n integer; correct_count integer; measured_total integer; clock_now timestamptz:=clock_timestamp(); timed boolean;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
 clock_now:=clock_timestamp();
 select * into s from public.lw_students where auth_user_id=p_actor for share;
 if not found or s.status<>'active' or s.must_change_password or not s.enrollment_confirmed or s.password_version<>p_version then raise exception 'not_owned'; end if;
 perform 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id where c.id=s.class_id and c.active and t.active for share of c,t;
 if not found then raise exception 'not_owned'; end if;
 select * into receipt from public.lw_learning_operations where id=op;
 if found then
  if receipt.actor_id<>p_actor or receipt.action<>p_action or receipt.body<>p_body then raise exception 'operation_conflict'; end if;
  return receipt.result;
 end if;
 perform 1 from public.lw_lessons where id=lid and class_id=s.class_id;
 if not found then raise exception 'not_owned'; end if;
 if not exists(select 1 from public.lw_lessons where id=lid and content->>'kind'='game') then
  perform 1 from public.lw_reading where student_id=s.id and lesson_id=lid and complete;
  if not found then raise exception 'not_owned'; end if;
 end if;
 select * into k from public.lw_activity_keys where lesson_id=lid and activity_id=aid;
 if not found then raise exception 'not_owned'; end if;
 if p_action='start_activity' then
  desired_kind:=case when k.content->>'mode' in ('flashcard','typing') or coalesce((p_body->>'practice')::boolean,false) then 'practice' else 'assessment' end;
  if coalesce((k.content->>'legacy')::boolean,false) and desired_kind<>'practice' then raise exception 'not_owned'; end if;
  if desired_kind='practice' and k.content->>'mode' not in ('flashcard','typing','time_attack') then
   perform 1 from public.lw_activity_attempts where student_id=s.id and lesson_id=lid and activity_id=aid and kind='assessment' and complete;
   if not found and not (coalesce((k.content->>'legacy')::boolean,false) and exists(select 1 from public.lw_attempts where student_id=s.id and lesson_id=lid and complete)) then raise exception 'not_owned'; end if;
  end if;
  select * into a from public.lw_activity_attempts where student_id=s.id and lesson_id=lid and activity_id=aid and kind=desired_kind
   and (desired_kind='assessment' or not complete) order by created_at desc limit 1 for update;
  if not found then
   insert into public.lw_activity_attempts(id,student_id,lesson_id,activity_id,mode,kind,total,deadline)
    values(op,s.id,lid,aid,k.content->>'mode',desired_kind,jsonb_array_length(k.content->'items'),
     case when k.content->>'mode'='time_attack' and desired_kind='assessment' then clock_now+interval '20 seconds' else null end) returning * into a;
  end if;
 else
  select * into a from public.lw_activity_attempts where id=(p_body->>'attempt_id')::uuid and student_id=s.id and lesson_id=lid and activity_id=aid for update;
  if not found or a.complete then raise exception 'operation_conflict'; end if;
  timed:=a.mode='time_attack' and a.kind='assessment';
  n:=jsonb_array_length(a.answers);
  if p_action='submit_activity' then
   if (p_body->>'index')::integer<>n or a.state<>'active' then raise exception 'operation_conflict'; end if;
   if timed and a.deadline<=clock_now then
    feedback:=jsonb_build_object('item_id',k.content->'items'->n->>'id','response',null,'correct',false,'timeout',true,
     'solution',k.content->'items'->n->'solution','explanation',k.content->'items'->n->>'explanation');
   elsif timed and p_body->'response'='null'::jsonb then raise exception 'operation_conflict';
   end if;
   if feedback->>'item_id' is distinct from k.content->'items'->n->>'id' then raise exception 'operation_conflict'; end if;
   a.answers:=a.answers||jsonb_build_array(feedback);
   a.complete:=jsonb_array_length(a.answers)=a.total;
   select coalesce(sum(case when x ? 'correct_count' then (x->>'correct_count')::integer when coalesce((x->>'correct')::boolean,false) then 1 else 0 end),0)::integer,
    coalesce(sum(coalesce((x->>'total')::integer,1)),0)::integer into correct_count,measured_total from jsonb_array_elements(a.answers) x;
   a.score:=case when a.complete and a.kind='assessment' then correct_count else null end;
   a.state:=case when a.complete then 'complete' else 'feedback' end; a.deadline:=null;
  elsif p_action='advance_activity' then
   if a.state<>'feedback' then raise exception 'operation_conflict'; end if;
   a.state:='active'; a.remaining_ms:=20000;
   if timed then a.deadline:=clock_now+interval '20 seconds'; end if;
  elsif p_action='pause_activity' then
   if a.state<>'active' then raise exception 'operation_conflict'; end if;
   if timed then a.remaining_ms:=greatest(0,floor(extract(epoch from(a.deadline-clock_now))*1000)::integer); end if;
   a.state:='paused'; a.deadline:=null;
  elsif p_action='resume_activity' then
   if a.state<>'paused' then raise exception 'operation_conflict'; end if;
   a.state:='active';
   if timed then a.deadline:=clock_now+a.remaining_ms*interval '1 millisecond'; end if;
  else raise exception 'not_owned'; end if;
  update public.lw_activity_attempts set answers=a.answers,complete=a.complete,score=a.score,state=a.state,
   deadline=a.deadline,remaining_ms=a.remaining_ms,updated_at=clock_now where id=a.id returning * into a;
  -- Preserve the original badge definition: distinct completed Pili-salita lessons.
  if a.complete and a.kind='assessment' and a.mode='multiple_choice' and not exists(select 1 from public.lw_lessons where id=lid and content->>'kind'='game') then
   insert into public.lw_attempts(id,student_id,lesson_id,answers,complete,score,total)
    values(a.id,s.id,lid,a.answers,true,a.score,a.total) on conflict(student_id,lesson_id) do nothing;
   awards:=public.lw_award_achievements(s.id,false);
  end if;
 end if;
 result:=jsonb_build_object('activity_attempt',to_jsonb(a),'new_achievements',awards,'server_time',clock_now);
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
 return result;
end; $$;
revoke all on function public.lw_activity_write(uuid,integer,text,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.lw_activity_write(uuid,integer,text,jsonb,jsonb) to service_role;
