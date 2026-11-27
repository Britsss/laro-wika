-- Recover report dates from server receipts rather than lesson publication dates.
alter table public.lw_reading add column completed_at timestamptz;
alter table public.lw_attempts add column recorded_at timestamptz;

with first_completion as (
  select result->'reading'->>'student_id' as student_id,
         result->'reading'->>'lesson_id' as lesson_id,
         min(created_at) as recorded_at
  from public.lw_learning_operations
  where action = 'reading' and body->>'complete' = 'true'
    and result->'reading'->>'complete' = 'true'
  group by 1, 2
)
update public.lw_reading as reading
set completed_at = receipt.recorded_at
from first_completion as receipt
where reading.complete
  and reading.student_id::text = receipt.student_id
  and reading.lesson_id::text = receipt.lesson_id;

with attempt_dates as (
  select result->'attempt'->>'id' as attempt_id,
         min(created_at) filter (where action = 'start_attempt') as started_at,
         max(created_at) filter (where action = 'answer') as answered_at,
         min(created_at) filter (where action = 'answer' and result->'attempt'->>'complete' = 'true') as completed_at
  from public.lw_learning_operations
  where action in ('start_attempt', 'answer') and result ? 'attempt'
  group by 1
)
update public.lw_attempts as attempt
set recorded_at = case when attempt.complete then receipt.completed_at
                       else coalesce(receipt.answered_at, receipt.started_at) end
from attempt_dates as receipt
where attempt.id::text = receipt.attempt_id;

update public.lw_attempts as attempt
set recorded_at = activity.updated_at
from public.lw_activity_attempts as activity
where attempt.id = activity.id and attempt.recorded_at is null
  and activity.complete and activity.kind = 'assessment' and activity.mode = 'multiple_choice';

alter table public.lw_attempts alter column recorded_at set default now();

create function public.lw_stamp_reading_completion() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.complete then
    new.completed_at := old.completed_at;
  elsif new.complete then
    new.completed_at := new.updated_at;
  end if;
  return new;
end;
$$;

create trigger lw_stamp_reading_completion
before insert or update on public.lw_reading
for each row execute function public.lw_stamp_reading_completion();

create function public.lw_stamp_attempt_answer() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  new.recorded_at := now();
  return new;
end;
$$;

create trigger lw_stamp_attempt_answer
before update of answers on public.lw_attempts
for each row when (old.answers is distinct from new.answers)
execute function public.lw_stamp_attempt_answer();

revoke all on function public.lw_stamp_reading_completion(), public.lw_stamp_attempt_answer()
from public, anon, authenticated;

create index lw_lessons_report_class on public.lw_lessons (class_id, id);
create index lw_reading_report_lesson on public.lw_reading (lesson_id, student_id);
create index lw_attempts_report_lesson on public.lw_attempts (lesson_id, id);
create index lw_activity_attempts_report_lesson on public.lw_activity_attempts (lesson_id, id);
