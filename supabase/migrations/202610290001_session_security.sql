-- Existing students must sign in again. Never backfill bindings from old tokens.
create table public.lw_student_sessions (
  session_id uuid primary key,
  student_id uuid not null references public.lw_students(id) on delete cascade,
  password_version integer not null,
  created_at timestamptz not null default now()
);
create index lw_student_sessions_student on public.lw_student_sessions(student_id);
alter table public.lw_student_sessions enable row level security;
revoke all on public.lw_student_sessions from public, anon, authenticated;
grant all on public.lw_student_sessions to service_role;

-- Only the service calls this after a password-verified Auth login. Row locking
-- serializes registration against reset/password-version changes.
create function public.lw_bind_student_session(p_student uuid,p_session uuid,p_version integer)
returns boolean language plpgsql security definer set search_path='' as $$
declare s public.lw_students;
begin
  select * into s from public.lw_students where id=p_student for update;
  if not found or s.status<>'active' or s.password_version<>p_version then return false; end if;
  insert into public.lw_student_sessions(session_id,student_id,password_version)
    values(p_session,p_student,p_version) on conflict(session_id) do nothing;
  return exists(select 1 from public.lw_student_sessions where session_id=p_session
    and student_id=p_student and password_version=p_version);
end; $$;

create function public.lw_invalidate_student_sessions() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if NEW.password_version is distinct from OLD.password_version or NEW.status<>'active' then
    delete from public.lw_student_sessions where student_id=NEW.id;
  end if;
  return NEW;
end; $$;
create trigger lw_invalidate_student_sessions after update of password_version,status on public.lw_students
  for each row execute function public.lw_invalidate_student_sessions();

create function public.lw_revoke_student_sessions(p_student uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.lw_students where id=p_student for update;
  delete from public.lw_student_sessions where student_id=p_student;
end; $$;

-- Password/enrollment setup needs the student's own profile, but still requires
-- a bound session. A pre-reset bearer must not bypass the API via the Data API.
create function public.lw_student_session_valid() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.lw_students s
 join public.lw_student_sessions b on b.student_id=s.id and b.password_version=s.password_version
 where s.auth_user_id=auth.uid() and s.status='active'
 and b.session_id::text=auth.jwt()->>'session_id'
 and coalesce((auth.jwt()->'app_metadata'->>'lw_password_version')::integer,0)=s.password_version);
$$;
revoke all on function public.lw_student_session_valid() from public,anon,authenticated;
grant execute on function public.lw_student_session_valid() to authenticated,service_role;
drop policy private_accounts on public.lw_students;
create policy private_accounts on public.lw_students for select to authenticated
 using ((auth_user_id=auth.uid() and public.lw_student_session_valid()) or public.lw_owns_class(class_id));

create or replace function public.lw_student_ready() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.lw_students s join public.lw_classes c on c.id=s.class_id
 join public.lw_teachers t on t.id=c.teacher_id
 join public.lw_student_sessions b on b.student_id=s.id and b.password_version=s.password_version
 where s.auth_user_id=auth.uid() and s.status='active' and not s.must_change_password
 and s.enrollment_confirmed and c.active and t.active
 and b.session_id::text=auth.jwt()->>'session_id'
 and coalesce((auth.jwt()->'app_metadata'->>'lw_password_version')::integer,0)=s.password_version);
$$;
revoke all on function public.lw_bind_student_session(uuid,uuid,integer),
 public.lw_invalidate_student_sessions(),public.lw_revoke_student_sessions(uuid) from public,anon,authenticated;
grant execute on function public.lw_bind_student_session(uuid,uuid,integer),
 public.lw_invalidate_student_sessions(),public.lw_revoke_student_sessions(uuid) to service_role;
