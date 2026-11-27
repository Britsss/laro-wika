-- The reading RPC checks ownership and replays existing receipts before inserting.
-- An existing bookmark keeps the lesson open, including on INSERT ... ON CONFLICT.
create function public.lw_guard_lesson_sequence() returns trigger
language plpgsql set search_path = '' as $$
declare
 predecessor uuid;
begin
 if exists (
  select 1 from public.lw_reading
  where student_id = new.student_id and lesson_id = new.lesson_id
 ) then
  return new;
 end if;

 -- Match the workspace's millisecond publication timestamps and UUID tie-break.
 select earlier.id into predecessor
 from public.lw_lessons target
 join public.lw_lessons earlier on earlier.class_id = target.class_id
 where target.id = new.lesson_id
   and coalesce(target.content->>'kind', 'lesson') <> 'game'
   and coalesce(earlier.content->>'kind', 'lesson') <> 'game'
   and (date_trunc('milliseconds', earlier.published_at), earlier.id) <
       (date_trunc('milliseconds', target.published_at), target.id)
 order by date_trunc('milliseconds', earlier.published_at) desc, earlier.id desc
 limit 1;

 if predecessor is not null and not exists (
  select 1 from public.lw_reading
  where student_id = new.student_id and lesson_id = predecessor and complete
 ) then
  raise exception 'lesson_locked';
 end if;
 return new;
end;
$$;

revoke all on function public.lw_guard_lesson_sequence() from public, anon, authenticated;
create trigger lw_guard_lesson_sequence
before insert on public.lw_reading
for each row execute function public.lw_guard_lesson_sequence();
