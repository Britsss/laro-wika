alter table public.lw_lessons add column archived_at timestamptz;

create policy learning_active_lessons on public.lw_lessons as restrictive for select to authenticated
 using (archived_at is null or public.lw_owns_class(class_id));

create function public.lw_set_lesson_archive(p_actor uuid, p_action text, p_body jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
 op uuid := (p_body->>'operation_id')::uuid;
 cid uuid := (p_body->>'class_id')::uuid;
 lid uuid := (p_body->>'lesson_id')::uuid;
 draft public.lw_lesson_drafts;
 publication public.lw_lessons;
 receipt public.lw_learning_operations;
 result jsonb;
begin
 if p_action not in ('archive_lesson','restore_lesson') then raise exception 'not_owned'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
 perform 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id
  where c.id=cid and c.active and t.id=p_actor and t.active for share of c,t;
 if not found then raise exception 'not_owned'; end if;

 select * into receipt from public.lw_learning_operations where id=op;
 if found then
  if receipt.actor_id<>p_actor or receipt.action<>p_action or receipt.body<>p_body then raise exception 'operation_conflict'; end if;
  return receipt.result;
 end if;

 select * into draft from public.lw_lesson_drafts where id=lid and class_id=cid and teacher_id=p_actor for update;
 if not found or not draft.published or coalesce(draft.content->>'kind','lesson')<>'lesson' then raise exception 'not_owned'; end if;
 if draft.version is distinct from (p_body->>'version')::integer then raise exception 'operation_conflict'; end if;
 select * into publication from public.lw_lessons where id=lid and class_id=cid for no key update;
 if not found then raise exception 'not_owned'; end if;

 if (publication.archived_at is null) = (p_action='archive_lesson') then
  update public.lw_lessons set archived_at=case when p_action='archive_lesson' then now() end
   where id=lid returning * into publication;
  update public.lw_lesson_drafts set version=version+1, updated_at=now() where id=lid returning * into draft;
 end if;
 result:=jsonb_build_object('draft',to_jsonb(draft)||jsonb_build_object('archived_at',publication.archived_at),
  'publication',to_jsonb(publication));
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
 return result;
end;
$$;
revoke all on function public.lw_set_lesson_archive(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.lw_set_lesson_archive(uuid,text,jsonb) to service_role;

-- Writers insert the receipt in the same transaction as progress, answers and awards.
-- Lock against archive and roll back the entire write if archiving won the race.
create function public.lw_guard_archived_lesson() returns trigger
language plpgsql set search_path = '' as $$
declare
 archived timestamptz;
begin
 if new.action in ('reading','start_attempt','answer','start_activity','submit_activity',
                   'advance_activity','pause_activity','resume_activity','publish_revision') then
  select archived_at into archived from public.lw_lessons
   where id=(new.body->>'lesson_id')::uuid for share;
  if archived is not null then raise exception 'lesson_archived'; end if;
 end if;
 return new;
end;
$$;
revoke all on function public.lw_guard_archived_lesson() from public,anon,authenticated;
create trigger lw_guard_archived_lesson before insert on public.lw_learning_operations
 for each row execute function public.lw_guard_archived_lesson();

create or replace function public.lw_guard_lesson_sequence() returns trigger
language plpgsql set search_path = '' as $$
declare
 predecessor uuid;
begin
 if exists (select 1 from public.lw_reading where student_id=new.student_id and lesson_id=new.lesson_id) then
  return new;
 end if;

 select earlier.id into predecessor
 from public.lw_lessons target
 join public.lw_lessons earlier on earlier.class_id=target.class_id
 where target.id=new.lesson_id and target.archived_at is null and earlier.archived_at is null
   and coalesce(target.content->>'kind','lesson')<>'game'
   and coalesce(earlier.content->>'kind','lesson')<>'game'
   and (date_trunc('milliseconds',earlier.published_at),earlier.id) <
       (date_trunc('milliseconds',target.published_at),target.id)
 order by date_trunc('milliseconds',earlier.published_at) desc, earlier.id desc
 limit 1;

 if predecessor is not null and not exists (
  select 1 from public.lw_reading where student_id=new.student_id and lesson_id=predecessor and complete
 ) then raise exception 'lesson_locked'; end if;
 return new;
end;
$$;
