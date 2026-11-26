-- Preserve every existing derivation, including interrupted provisioning/reset operations.
-- Format is independent of password_version, which remains the session revocation counter.
alter table public.lw_students add column temporary_password_format smallint not null default 1
  check (temporary_password_format in (1,2));
alter table public.lw_password_resets add column temporary_password_format smallint not null default 1
  check (temporary_password_format in (1,2));
alter table public.lw_students alter column temporary_password_format set default 2;
alter table public.lw_password_resets alter column temporary_password_format set default 2;

-- CREATE OR REPLACE preserves the existing service-only function grants.
create or replace function public.lw_take_credentials(p_id uuid, p_teacher uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare receipt jsonb;
begin
  update public.lw_roster_batches set credentials_claimed_at=clock_timestamp()
    where id=p_id and teacher_id=p_teacher and state='complete' and credentials_claimed_at is null;
  if not found then raise exception 'credentials_unavailable'; end if;
  select jsonb_agg(jsonb_build_object('id',id,'username',username,'password_version',password_version,'temporary_password_format',temporary_password_format)) into receipt
    from public.lw_students where batch_id=p_id and status='active' and password_version=1 and must_change_password;
  return coalesce(receipt,'[]'::jsonb);
end;
$$;
create or replace function public.lw_begin_reset(p_id uuid, p_student uuid, p_teacher uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare s public.lw_students; op public.lw_password_resets;
begin
  select * into s from public.lw_students where id=p_student for update;
  if not found or not exists(select 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id
    where c.id=s.class_id and c.active and t.id=p_teacher and t.active) then raise exception 'not_owned'; end if;
  select * into op from public.lw_password_resets where id=p_id;
  if found then
    if op.student_id<>p_student or op.teacher_id<>p_teacher or op.password_version<>s.password_version then raise exception 'operation_conflict'; end if;
    return jsonb_build_object('id',s.id,'auth_user_id',s.auth_user_id,'username',s.username,'password_version',op.password_version,'temporary_password_format',op.temporary_password_format,'state',op.state,'claimed',op.claimed_at is not null);
  end if;
  if s.status<>'active' and not (s.status='resetting' and s.credential_operation_at<clock_timestamp()-interval '120 seconds') then raise exception 'account_busy'; end if;
  update public.lw_students set status='resetting', must_change_password=true, password_version=password_version+1, temporary_password_format=2,
    credential_operation_at=clock_timestamp(),
    credentials_valid_after=extract(epoch from clock_timestamp())::bigint where id=s.id returning * into s;
  insert into public.lw_password_resets(id,student_id,teacher_id,password_version,temporary_password_format) values(p_id,s.id,p_teacher,s.password_version,s.temporary_password_format);
  return jsonb_build_object('id',s.id,'auth_user_id',s.auth_user_id,'username',s.username,'password_version',s.password_version,'temporary_password_format',s.temporary_password_format,'state','pending','claimed',false);
end;
$$;
