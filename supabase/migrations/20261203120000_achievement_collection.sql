alter table public.lw_achievement_catalog drop constraint lw_achievement_catalog_category_check;
alter table public.lw_achievement_catalog add constraint lw_achievement_catalog_category_check
 check (category in ('reading','activity','flashcard','timed','story','matching','sentence','written','spoken','variety','lesson_pair'));

insert into public.lw_achievement_catalog (id,name,category,threshold,description,sort_order) values
 ('reading_10','10 Araling Binasa','reading',10,'Tapusin ang 10 magkakaibang araling babasahin.',13),
 ('reading_15','15 Araling Binasa','reading',15,'Tapusin ang 15 magkakaibang araling babasahin.',14),
 ('reading_20','20 Araling Binasa','reading',20,'Tapusin ang 20 magkakaibang araling babasahin.',15),
 ('activity_10','10 Pili-salitang Natapos','activity',10,'Tapusin ang 10 magkakaibang Pili-salitang pagtataya.',16),
 ('activity_15','15 Pili-salitang Natapos','activity',15,'Tapusin ang 15 magkakaibang Pili-salitang pagtataya.',17),
 ('flashcard_5','5 Set ng Flashcards','flashcard',5,'Tapusin ang 5 magkakaibang set ng flashcards.',18),
 ('flashcard_10','10 Set ng Flashcards','flashcard',10,'Tapusin ang 10 magkakaibang set ng flashcards.',19),
 ('story_3','Mga Gawaing Kuwento · 3','story',3,'Tapusin ang 3 magkakaibang gawain sa pag-unawa ng kuwento.',20),
 ('story_5','Mga Gawaing Kuwento · 5','story',5,'Tapusin ang 5 magkakaibang gawain sa pag-unawa ng kuwento.',21),
 ('timed_3','3 Hamon sa Oras','timed',3,'Tapusin ang 3 magkakaibang may-markang Oras-salita na may kahit isang naipasang sagot.',22),
 ('timed_5','5 Hamon sa Oras','timed',5,'Tapusin ang 5 magkakaibang may-markang Oras-salita na may kahit isang naipasang sagot.',23),
 ('matching_3','3 Gawaing Pagtutugma','matching',3,'Tapusin ang 3 magkakaibang gawaing pagtutugma o pag-drag ng sagot.',24),
 ('matching_5','5 Gawaing Pagtutugma','matching',5,'Tapusin ang 5 magkakaibang gawaing pagtutugma o pag-drag ng sagot.',25),
 ('sentence_3','Pagbuo ng Pangungusap · 3','sentence',3,'Tapusin ang 3 magkakaibang gawaing pagbuo ng pangungusap.',26),
 ('sentence_5','Pagbuo ng Pangungusap · 5','sentence',5,'Tapusin ang 5 magkakaibang gawaing pagbuo ng pangungusap.',27),
 ('written_1','Isulat ang Sagot · 1','written',1,'Tapusin ang 1 may-markang gawaing Isulat ang Sagot.',28),
 ('written_3','Isulat ang Sagot · 3','written',3,'Tapusin ang 3 magkakaibang may-markang gawaing Isulat ang Sagot.',29),
 ('spoken_1','Sabihin ang Sagot · 1','spoken',1,'Tapusin ang 1 may-markang gawaing Sabihin ang Sagot.',30),
 ('spoken_3','Sabihin ang Sagot · 3','spoken',3,'Tapusin ang 3 magkakaibang may-markang gawaing Sabihin ang Sagot.',31),
 ('variety_3','Iba’t Ibang Laro · 3','variety',3,'Tapusin ang 3 magkakaibang uri ng laro.',32),
 ('variety_5','Iba’t Ibang Laro · 5','variety',5,'Tapusin ang 5 magkakaibang uri ng laro.',33),
 ('variety_7','Iba’t Ibang Laro · 7','variety',7,'Tapusin ang 7 magkakaibang uri ng laro.',34),
 ('lesson_pair_3','Basahin at Magsanay · 3','lesson_pair',3,'Tapusin ang 3 magkakaibang aralin na may natapos na pagbasa at kaugnay na gawain.',35),
 ('lesson_pair_8','Basahin at Magsanay · 8','lesson_pair',8,'Tapusin ang 8 magkakaibang aralin na may natapos na pagbasa at kaugnay na gawain.',36);

-- Retain completed work from archived publications and count each activity once across revisions.
create or replace function public.lw_game_achievement_counts(p_student uuid) returns jsonb
language sql stable security invoker set search_path='' as $$
 with classroom_publications as materialized (
  select l.id, coalesce(l.content->>'kind','lesson') as kind
  from public.lw_students s join public.lw_lessons l on l.class_id=s.class_id
  where s.id=p_student
 ), eligible as materialized (
  select distinct a.lesson_id, a.activity_id,
   case a.mode
    when 'multiple_choice' then 'activity'
    when 'drag_match' then 'matching'
    when 'time_attack' then 'timed'
    when 'typing' then 'sentence'
    when 'typed_answer' then 'written'
    when 'spoken_answer' then 'spoken'
    else a.mode
   end as family
  from public.lw_activity_attempts a join classroom_publications l on l.id=a.lesson_id
  where a.student_id=p_student and a.complete
   and (a.mode in ('flashcard','typing') or
    (a.kind='assessment' and (a.mode in ('multiple_choice','matching','drag_match','story','typed_answer','spoken_answer') or
     (a.mode='time_attack' and exists (
      select 1 from jsonb_array_elements(a.answers) answer where answer->'response'<>'null'::jsonb
     )))))
 ), completed_lessons as (
  select e.lesson_id from eligible e
  union
  select a.lesson_id from public.lw_attempts a join classroom_publications l on l.id=a.lesson_id
  where a.student_id=p_student and a.complete and l.kind='lesson'
 ), families as (
  select family from eligible
  union
  select 'activity' from public.lw_attempts a join classroom_publications l on l.id=a.lesson_id
  where a.student_id=p_student and a.complete and l.kind='lesson'
 )
 select jsonb_build_object(
  'flashcard',count(*) filter (where family='flashcard'),
  'timed',count(*) filter (where family='timed'),
  'story',count(*) filter (where family='story'),
  'matching',count(*) filter (where family='matching'),
  'sentence',count(*) filter (where family='sentence'),
  'written',count(*) filter (where family='written'),
  'spoken',count(*) filter (where family='spoken'),
  'variety',(select count(*) from families),
  'lesson_pair',(
   select count(*) from completed_lessons c
   join classroom_publications l on l.id=c.lesson_id and l.kind='lesson'
   join public.lw_reading r on r.student_id=p_student and r.lesson_id=c.lesson_id and r.complete
  )
 )
 from eligible;
$$;

-- Keep the first assessment and later practice as separate attempts.
create or replace function public.lw_activity_write(p_actor uuid,p_version integer,p_action text,p_body jsonb,p_feedback jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 s public.lw_students; a public.lw_activity_attempts; key_content jsonb; lesson public.lw_lessons; revision integer;
 receipt public.lw_learning_operations; op uuid:=(p_body->>'operation_id')::uuid;
 lid uuid:=(p_body->>'lesson_id')::uuid; aid text:=p_body->>'activity_id';
 desired_kind text; result jsonb; feedback jsonb:=p_feedback; awards jsonb:='[]';
 n integer; correct_count integer; measured_total integer; clock_now timestamptz:=clock_timestamp(); timed boolean; practice_only boolean;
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
 select * into lesson from public.lw_lessons where id=lid and class_id=s.class_id;
 if not found then raise exception 'not_owned'; end if;
 if coalesce(lesson.content->>'kind','lesson')<>'game' then
  perform 1 from public.lw_reading where student_id=s.id and lesson_id=lid and complete;
  if not found then raise exception 'not_owned'; end if;
 end if;
 revision:=public.lw_student_lesson_revision(s.id,lid,lesson.lesson_revision,(p_body->>'lesson_revision')::integer);
 if revision=1 then
  select content into key_content from public.lw_activity_keys where lesson_id=lid and activity_id=aid;
 else
  select item into key_content from public.lw_lesson_revisions r
   cross join lateral jsonb_array_elements(r.activities) item
   where r.lesson_id=lid and r.lesson_revision=revision and item->>'id'=aid;
 end if;
 if not found then raise exception 'not_owned'; end if;
 if p_action='start_activity' then
  practice_only := key_content->>'mode' in ('flashcard','typing') and key_content->>'scored' is distinct from 'true';
  desired_kind := case when practice_only or coalesce((p_body->>'practice')::boolean,false) then 'practice' else 'assessment' end;
  if coalesce((key_content->>'legacy')::boolean,false) and desired_kind<>'practice' then raise exception 'not_owned'; end if;
  if desired_kind='practice' and not practice_only then
   perform 1 from public.lw_activity_attempts where student_id=s.id and lesson_id=lid and activity_id=aid and kind='assessment' and complete;
   if not found and not (coalesce((key_content->>'legacy')::boolean,false) and exists(select 1 from public.lw_attempts where student_id=s.id and lesson_id=lid and complete)) then raise exception 'not_owned'; end if;
  end if;
  select * into a from public.lw_activity_attempts where student_id=s.id and lesson_id=lid and activity_id=aid and kind=desired_kind
   and (desired_kind='assessment' or (not complete and lesson_revision=revision)) order by created_at desc limit 1 for update;
  if not found then
   insert into public.lw_activity_attempts(id,student_id,lesson_id,activity_id,mode,kind,total,lesson_revision,deadline)
    values(op,s.id,lid,aid,key_content->>'mode',desired_kind,jsonb_array_length(key_content->'items'),revision,
     case when key_content->>'mode'='time_attack' and desired_kind='assessment' then clock_now+interval '20 seconds' else null end) returning * into a;
  end if;
 else
  select * into a from public.lw_activity_attempts where id=(p_body->>'attempt_id')::uuid and student_id=s.id and lesson_id=lid and activity_id=aid for update;
  if not found or a.complete or a.lesson_revision<>revision then raise exception 'operation_conflict'; end if;
  timed:=a.mode='time_attack' and a.kind='assessment';
  n:=jsonb_array_length(a.answers);
  if p_action='submit_activity' then
   if (p_body->>'index')::integer<>n or a.state<>'active' then raise exception 'operation_conflict'; end if;
   if timed and a.deadline<=clock_now then
    feedback:=jsonb_build_object('item_id',key_content->'items'->n->>'id','response',null,'correct',false,'timeout',true,
     'solution',key_content->'items'->n->'solution','explanation',key_content->'items'->n->>'explanation');
   elsif timed and p_body->'response'='null'::jsonb then raise exception 'operation_conflict';
   end if;
   if feedback->>'item_id' is distinct from key_content->'items'->n->>'id' then raise exception 'operation_conflict'; end if;
   if a.mode in ('typed_answer','spoken_answer') and feedback->>'input_method'='voice'
      and not (feedback->>'correct')::boolean and a.voice_retry_index is distinct from n then
    update public.lw_activity_attempts set voice_retry_index=n,updated_at=clock_now
     where id=a.id returning * into a;
    result:=jsonb_build_object('activity_attempt',to_jsonb(a),'new_achievements','[]'::jsonb,
     'server_time',clock_now,'voice_retry',true);
    insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
    return result;
   end if;
   a.voice_retry_index:=null;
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
   deadline=a.deadline,remaining_ms=a.remaining_ms,voice_retry_index=a.voice_retry_index,updated_at=clock_now where id=a.id returning * into a;
  -- Preserve the original badge definition: distinct completed Pili-salita lessons.
  if a.complete and a.kind='assessment' and a.mode='multiple_choice' and coalesce(lesson.content->>'kind','lesson')<>'game' then
   insert into public.lw_attempts(id,student_id,lesson_id,answers,complete,score,total,lesson_revision)
    values(a.id,s.id,lid,a.answers,true,a.score,a.total,revision) on conflict(student_id,lesson_id) do nothing;
  end if;
  if a.complete then
   awards:=public.lw_award_achievements(s.id,false);
  end if;
 end if;
 result:=jsonb_build_object('activity_attempt',to_jsonb(a),'new_achievements',awards,'server_time',clock_now);
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
 return result;
end; $$;
revoke all on function public.lw_activity_write(uuid,integer,text,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.lw_activity_write(uuid,integer,text,jsonb,jsonb) to service_role;


-- Add milestones supported by confirmed history without modifying past receipts.
select public.lw_award_achievements(id,true) from public.lw_students;
