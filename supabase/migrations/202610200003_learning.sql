-- Learning writes are transactional service-only operations. Answer keys and drafts
-- never receive client table grants. Published snapshots cannot be edited.
create table public.lw_lesson_drafts (
 id uuid primary key, teacher_id uuid not null references public.lw_teachers(id),
 class_id uuid not null references public.lw_classes(id), version integer not null default 1,
 content jsonb not null, published boolean not null default false, updated_at timestamptz not null default now()
);
create table public.lw_lessons (
 id uuid primary key references public.lw_lesson_drafts(id), teacher_id uuid not null references public.lw_teachers(id),
 class_id uuid not null references public.lw_classes(id), content jsonb not null,
 published_at timestamptz not null default now()
);
create table public.lw_lesson_keys (
 lesson_id uuid primary key references public.lw_lessons(id), questions jsonb not null
);
create table public.lw_reading (
 student_id uuid not null references public.lw_students(id), lesson_id uuid not null references public.lw_lessons(id),
 page integer not null default 0 check(page>=0), complete boolean not null default false,
 updated_at timestamptz not null default now(), primary key(student_id,lesson_id)
);
create table public.lw_attempts (
 id uuid primary key default gen_random_uuid(), student_id uuid not null references public.lw_students(id),
 lesson_id uuid not null references public.lw_lessons(id), answers jsonb not null default '[]',
 complete boolean not null default false, score integer, total integer not null,
 unique(student_id,lesson_id)
);
create table public.lw_learning_operations (
 id uuid primary key, actor_id uuid not null references auth.users(id), action text not null,
 body jsonb not null, result jsonb not null, created_at timestamptz not null default now()
);
alter table public.lw_lesson_drafts enable row level security;
alter table public.lw_lessons enable row level security;
alter table public.lw_lesson_keys enable row level security;
alter table public.lw_reading enable row level security;
alter table public.lw_attempts enable row level security;
alter table public.lw_learning_operations enable row level security;
revoke all on public.lw_lesson_drafts,public.lw_lessons,public.lw_lesson_keys,public.lw_reading,public.lw_attempts,public.lw_learning_operations from public,anon,authenticated;
grant all on public.lw_lesson_drafts,public.lw_lessons,public.lw_lesson_keys,public.lw_reading,public.lw_attempts,public.lw_learning_operations to service_role;
grant select on public.lw_lessons,public.lw_reading,public.lw_attempts to authenticated;
create policy learning_lessons on public.lw_lessons for select to authenticated using (
 public.lw_owns_class(class_id) or (public.lw_student_ready() and exists(select 1 from public.lw_students s where s.auth_user_id=auth.uid() and s.class_id=lw_lessons.class_id))
);
create policy learning_reading on public.lw_reading for select to authenticated using (
 exists(select 1 from public.lw_students s where s.id=student_id and ((s.auth_user_id=auth.uid() and public.lw_student_ready()) or public.lw_owns_class(s.class_id)))
);
create policy learning_attempts on public.lw_attempts for select to authenticated using (
 exists(select 1 from public.lw_students s where s.id=student_id and ((s.auth_user_id=auth.uid() and public.lw_student_ready()) or public.lw_owns_class(s.class_id)))
);

create function public.lw_learning_write(p_actor uuid,p_version integer,p_action text,p_body jsonb) returns jsonb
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
   if draft.published or draft.version<>(p_body->>'version')::integer or jsonb_array_length(draft.content->'pages')=0 then raise exception 'operation_conflict'; end if;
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
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
 return result;
end; $$;
revoke all on function public.lw_learning_write(uuid,integer,text,jsonb) from public,anon,authenticated;
grant execute on function public.lw_learning_write(uuid,integer,text,jsonb) to service_role;
