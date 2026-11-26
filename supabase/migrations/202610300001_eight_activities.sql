-- Additive activity storage. Historical learning rows/receipts remain untouched.
create table public.lw_activity_keys (
 lesson_id uuid not null references public.lw_lessons(id), activity_id text not null,
 content jsonb not null, primary key(lesson_id,activity_id)
);
create table public.lw_activity_attempts (
 id uuid primary key, student_id uuid not null references public.lw_students(id),
 lesson_id uuid not null, activity_id text not null, mode text not null,
 kind text not null check(kind in ('assessment','practice')),
 answers jsonb not null default '[]', complete boolean not null default false,
 score integer, total integer not null, state text not null default 'active',
 deadline timestamptz, remaining_ms integer not null default 20000,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 foreign key(lesson_id,activity_id) references public.lw_activity_keys(lesson_id,activity_id)
);
create unique index lw_activity_first_assessment on public.lw_activity_attempts(student_id,lesson_id,activity_id) where kind='assessment';
create index lw_activity_student on public.lw_activity_attempts(student_id,lesson_id);
alter table public.lw_activity_keys enable row level security;
alter table public.lw_activity_attempts enable row level security;
revoke all on public.lw_activity_keys,public.lw_activity_attempts from public,anon,authenticated;
grant all on public.lw_activity_keys,public.lw_activity_attempts to service_role;
grant select on public.lw_activity_attempts to authenticated;
create policy activity_attempt_read on public.lw_activity_attempts for select to authenticated using (
 exists(select 1 from public.lw_students s where s.id=student_id and
 ((s.auth_user_id=auth.uid() and public.lw_student_ready()) or public.lw_owns_class(s.class_id)))
);

-- Legacy publications retain their exact content/results. Add a private replay
-- adapter only; legacy assessments continue to use their original write path.
create function public.lw_legacy_activity(q jsonb) returns jsonb
language sql immutable set search_path='' as $$
 select jsonb_build_object('id','legacy-pili','legacy',true,'mode','multiple_choice','title','Pili-salita',
 'instructions','Magsanay muli. Hindi nito babaguhin ang unang resulta.',
 'items',coalesce(jsonb_agg(jsonb_build_object('id','item-'||e.idx::text,'prompt',e.value->'prompt','choices',e.value->'choices',
 'solution',e.value->'correct','explanation',e.value->'explanation') order by e.idx),'[]'))
 from jsonb_array_elements(q) with ordinality e(value,idx);
$$;
revoke all on function public.lw_legacy_activity(jsonb) from public,anon,authenticated;
grant execute on function public.lw_legacy_activity(jsonb) to service_role;
insert into public.lw_activity_keys(lesson_id,activity_id,content)
 select lesson_id,'legacy-pili',public.lw_legacy_activity(questions) from public.lw_lesson_keys where jsonb_array_length(questions)>0;

-- Sanitize in the publication transaction, before a public snapshot is visible.
alter function public.lw_learning_write(uuid,integer,text,jsonb) rename to lw_learning_write_v1;
create function public.lw_learning_write(p_actor uuid,p_version integer,p_action text,p_body jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb; a jsonb; i jsonb; safe_items jsonb; safe_activities jsonb:='[]'; d public.lw_lesson_drafts;
begin
 result:=public.lw_learning_write_v1(p_actor,p_version,p_action,p_body);
 if p_action='publish' then
  select * into d from public.lw_lesson_drafts where id=(p_body->>'lesson_id')::uuid;
  if d.content ? 'activities' then
   for a in select value from jsonb_array_elements(d.content->'activities') loop
    insert into public.lw_activity_keys(lesson_id,activity_id,content) values(d.id,a->>'id',a) on conflict do nothing;
    safe_items:='[]';
    for i in select value from jsonb_array_elements(a->'items') loop
     safe_items:=safe_items||jsonb_build_array(i-'solution'-'accepted'-'explanation'-'example'-'rationales');
    end loop;
    safe_activities:=safe_activities||jsonb_build_array(jsonb_set(a,'{items}',safe_items));
   end loop;
   update public.lw_lessons set content=jsonb_set(content,'{activities}',safe_activities) where id=d.id;
  elsif jsonb_array_length(d.content->'questions')>0 then
   insert into public.lw_activity_keys(lesson_id,activity_id,content) values(d.id,'legacy-pili',public.lw_legacy_activity(d.content->'questions')) on conflict do nothing;
  end if;
 end if;
 return result;
end; $$;
revoke all on function public.lw_learning_write(uuid,integer,text,jsonb) from public,anon,authenticated;
grant execute on function public.lw_learning_write(uuid,integer,text,jsonb) to service_role;

-- p_feedback is produced by the trusted function, never accepted from clients.
-- Recheck membership and expected answer index under the same lock as receipt writes.
create function public.lw_activity_write(p_actor uuid,p_version integer,p_action text,p_body jsonb,p_feedback jsonb default '{}') returns jsonb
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
 perform 1 from public.lw_reading where student_id=s.id and lesson_id=lid and complete;
 if not found then raise exception 'not_owned'; end if;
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
  if a.complete and a.kind='assessment' and a.mode='multiple_choice' then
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
