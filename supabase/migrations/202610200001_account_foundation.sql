-- Successor account foundation. No legacy schema or data is imported.
create table public.lw_teachers (
  id uuid primary key references auth.users(id) on delete restrict,
  display_name text not null check (length(display_name) between 1 and 120),
  active boolean not null default true
);
create table public.lw_classes (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.lw_teachers(id),
  name text not null check (length(trim(name)) between 1 and 100),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table public.lw_roster_batches (
  id uuid primary key,
  teacher_id uuid not null references public.lw_teachers(id),
  class_id uuid not null references public.lw_classes(id),
  fingerprint text not null,
  state text not null default 'processing' check (state in ('processing','complete')),
  lease_until timestamptz,
  credentials_claimed_at timestamptz,
  created_at timestamptz not null default now()
);
create table public.lw_students (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid unique references auth.users(id) on delete restrict,
  batch_id uuid not null references public.lw_roster_batches(id),
  class_id uuid not null references public.lw_classes(id),
  username text not null check (username ~ '^[A-Za-z0-9][A-Za-z0-9_.-]{2,31}$'),
  username_key text generated always as (lower(username)) stored unique,
  first_name text not null check (length(trim(first_name)) between 1 and 80),
  last_name text not null check (length(trim(last_name)) between 1 and 80),
  status text not null default 'provisioning' check (status in ('provisioning','active','resetting','inactive')),
  must_change_password boolean not null default true,
  password_version integer not null default 1,
  credential_operation_at timestamptz,
  credentials_valid_after bigint not null default 0,
  provisioning_error text,
  created_at timestamptz not null default now()
);
create index lw_students_class on public.lw_students(class_id);
create table public.lw_password_resets (
  id uuid primary key,
  student_id uuid not null references public.lw_students(id),
  teacher_id uuid not null references public.lw_teachers(id),
  password_version integer not null,
  state text not null default 'pending' check (state in ('pending','complete')),
  claimed_at timestamptz
);
create table public.lw_rate_limits (key text primary key, window_at timestamptz not null, hits integer not null);

create function public.lw_owns_class(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.lw_classes c join public.lw_teachers t on t.id = c.teacher_id
    where c.id = target and t.id = auth.uid() and t.active and c.active);
$$;
create function public.lw_student_ready() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.lw_students s join public.lw_classes c on c.id = s.class_id
    join public.lw_teachers t on t.id = c.teacher_id
    where s.auth_user_id = auth.uid() and s.status = 'active' and not s.must_change_password
    and c.active and t.active
    and coalesce((auth.jwt()->'app_metadata'->>'lw_password_version')::integer,0) = s.password_version);
$$;
alter table public.lw_teachers enable row level security;
alter table public.lw_classes enable row level security;
alter table public.lw_students enable row level security;
alter table public.lw_roster_batches enable row level security;
alter table public.lw_password_resets enable row level security;
alter table public.lw_rate_limits enable row level security;
create policy teacher_self on public.lw_teachers for select to authenticated using (id = auth.uid());
create policy owned_classes on public.lw_classes for select to authenticated using (public.lw_owns_class(id));
create policy private_accounts on public.lw_students for select to authenticated
  using (auth_user_id = auth.uid() or public.lw_owns_class(class_id));
revoke all on public.lw_teachers, public.lw_classes, public.lw_students, public.lw_roster_batches, public.lw_password_resets, public.lw_rate_limits from anon, authenticated;
grant select on public.lw_teachers, public.lw_classes to authenticated;
-- Learners and teachers never receive provisioning internals through the Data API.
grant select (id, auth_user_id, class_id, username, first_name, last_name, status, must_change_password) on public.lw_students to authenticated;
grant all on public.lw_teachers, public.lw_classes, public.lw_students, public.lw_roster_batches, public.lw_password_resets, public.lw_rate_limits to service_role;

create function public.lw_prepare_roster(p_id uuid, p_teacher uuid, p_class uuid, p_fingerprint text, p_rows jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare old public.lw_roster_batches; item jsonb;
begin
  if not exists(select 1 from public.lw_teachers t join public.lw_classes c on c.teacher_id=t.id
    where t.id=p_teacher and t.active and c.id=p_class and c.active) then raise exception 'not_owned'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_id::text, 0));
  select * into old from public.lw_roster_batches where id=p_id;
  if found then
    if old.teacher_id<>p_teacher or old.class_id<>p_class or old.fingerprint<>p_fingerprint then raise exception 'operation_conflict'; end if;
    return old.id;
  end if;
  if jsonb_typeof(p_rows)<>'array' or jsonb_array_length(p_rows) not between 1 and 100 then raise exception 'invalid_roster'; end if;
  insert into public.lw_roster_batches(id,teacher_id,class_id,fingerprint) values(p_id,p_teacher,p_class,p_fingerprint);
  for item in select * from jsonb_array_elements(p_rows) loop
    insert into public.lw_students(batch_id,class_id,username,first_name,last_name)
      values(p_id,p_class,trim(item->>'username'),trim(item->>'first_name'),trim(item->>'last_name'));
  end loop;
  return p_id;
end;
$$;
create function public.lw_claim_batch(p_id uuid, p_teacher uuid, p_lease uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  -- A short worker lease serializes Auth side effects; the operation ID survives retries.
  update public.lw_roster_batches set lease_until=clock_timestamp()+interval '120 seconds', fingerprint=fingerprint
    where id=p_id and teacher_id=p_teacher and state='processing' and (lease_until is null or lease_until<clock_timestamp());
  return found;
end;
$$;
-- Lease identity prevents an expired worker releasing its successor's lease.
alter table public.lw_roster_batches add column lease_id uuid;
create or replace function public.lw_claim_batch(p_id uuid, p_teacher uuid, p_lease uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  update public.lw_roster_batches set lease_until=clock_timestamp()+interval '120 seconds', lease_id=p_lease
    where id=p_id and teacher_id=p_teacher and state='processing' and (lease_until is null or lease_until<clock_timestamp());
  return found;
end;
$$;
create function public.lw_finish_account(p_id uuid, p_auth uuid, p_batch uuid, p_lease uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists(select 1 from public.lw_roster_batches where id=p_batch and lease_id=p_lease and lease_until>clock_timestamp()) then raise exception 'lease_expired'; end if;
  update public.lw_students set auth_user_id=p_auth, status='active', provisioning_error=null where id=p_id and batch_id=p_batch and status='provisioning';
end;
$$;
create function public.lw_release_batch(p_id uuid, p_lease uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.lw_roster_batches set lease_until=null, lease_id=null,
    state=case when not exists(select 1 from public.lw_students where batch_id=p_id and status='provisioning') then 'complete' else 'processing' end
    where id=p_id and lease_id=p_lease;
end;
$$;
create function public.lw_find_auth(p_email text) returns uuid
language sql security definer set search_path = '' as $$ select id from auth.users where lower(email)=lower(p_email) limit 1; $$;
create function public.lw_username_conflicts(p_keys jsonb) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(username_key),'[]'::jsonb) from public.lw_students
    where username_key in (select jsonb_array_elements_text(p_keys));
$$;
create function public.lw_take_credentials(p_id uuid, p_teacher uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare receipt jsonb;
begin
  update public.lw_roster_batches set credentials_claimed_at=clock_timestamp()
    where id=p_id and teacher_id=p_teacher and state='complete' and credentials_claimed_at is null;
  if not found then raise exception 'credentials_unavailable'; end if;
  select jsonb_agg(jsonb_build_object('id',id,'username',username,'password_version',password_version)) into receipt
    from public.lw_students where batch_id=p_id and status='active' and password_version=1 and must_change_password;
  return coalesce(receipt,'[]'::jsonb);
end;
$$;
create function public.lw_begin_reset(p_id uuid, p_student uuid, p_teacher uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare s public.lw_students; op public.lw_password_resets;
begin
  select * into s from public.lw_students where id=p_student for update;
  if not found or not exists(select 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id
    where c.id=s.class_id and c.active and t.id=p_teacher and t.active) then raise exception 'not_owned'; end if;
  select * into op from public.lw_password_resets where id=p_id;
  if found then
    if op.student_id<>p_student or op.teacher_id<>p_teacher or op.password_version<>s.password_version then raise exception 'operation_conflict'; end if;
    return jsonb_build_object('id',s.id,'auth_user_id',s.auth_user_id,'username',s.username,'password_version',op.password_version,'state',op.state,'claimed',op.claimed_at is not null);
  end if;
  if s.status<>'active' and not (s.status='resetting' and s.credential_operation_at<clock_timestamp()-interval '120 seconds') then raise exception 'account_busy'; end if;
  update public.lw_students set status='resetting', must_change_password=true, password_version=password_version+1,
    credential_operation_at=clock_timestamp(),
    credentials_valid_after=extract(epoch from clock_timestamp())::bigint where id=s.id returning * into s;
  insert into public.lw_password_resets(id,student_id,teacher_id,password_version) values(p_id,s.id,p_teacher,s.password_version);
  return jsonb_build_object('id',s.id,'auth_user_id',s.auth_user_id,'username',s.username,'password_version',s.password_version,'state','pending','claimed',false);
end;
$$;
create function public.lw_reserve_password(p_id uuid, p_version integer) returns integer
language plpgsql security definer set search_path = '' as $$
declare version integer;
begin
  update public.lw_students set status='resetting', must_change_password=true,
    password_version=password_version+1, credential_operation_at=clock_timestamp()
    where id=p_id and status='active' and password_version=p_version returning password_version into version;
  if not found then raise exception 'account_busy'; end if;
  return version;
end;
$$;
create function public.lw_finish_reset(p_id uuid, p_teacher uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare op public.lw_password_resets;
begin
  select * into op from public.lw_password_resets where id=p_id and teacher_id=p_teacher for update;
  if not found then raise exception 'not_owned'; end if;
  update public.lw_students set status='active' where id=op.student_id and password_version=op.password_version;
  update public.lw_password_resets set state='complete' where id=p_id;
end;
$$;
create function public.lw_take_reset(p_id uuid, p_teacher uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  update public.lw_password_resets r set claimed_at=clock_timestamp() where r.id=p_id and r.teacher_id=p_teacher
    and r.state='complete' and r.claimed_at is null
    and exists(select 1 from public.lw_students s where s.id=r.student_id and s.password_version=r.password_version);
  return found;
end;
$$;
create function public.lw_rate_limit(p_key text, p_limit integer) returns boolean
language plpgsql security definer set search_path = '' as $$
declare count integer;
begin
  delete from public.lw_rate_limits where window_at<clock_timestamp()-interval '1 hour';
  insert into public.lw_rate_limits(key,window_at,hits) values(p_key,clock_timestamp(),1)
  on conflict(key) do update set
    hits=case when lw_rate_limits.window_at<clock_timestamp()-interval '15 minutes' then 1 else lw_rate_limits.hits+1 end,
    window_at=case when lw_rate_limits.window_at<clock_timestamp()-interval '15 minutes' then clock_timestamp() else lw_rate_limits.window_at end
  returning hits into count;
  return count<=p_limit;
end;
$$;

revoke all on function public.lw_owns_class(uuid), public.lw_student_ready() from public;
grant execute on function public.lw_owns_class(uuid), public.lw_student_ready() to authenticated, service_role;
revoke all on function public.lw_prepare_roster(uuid,uuid,uuid,text,jsonb), public.lw_claim_batch(uuid,uuid,uuid),
  public.lw_finish_account(uuid,uuid,uuid,uuid), public.lw_release_batch(uuid,uuid), public.lw_find_auth(text),
  public.lw_take_credentials(uuid,uuid), public.lw_begin_reset(uuid,uuid,uuid), public.lw_finish_reset(uuid,uuid),
  public.lw_take_reset(uuid,uuid), public.lw_rate_limit(text,integer) from public, anon, authenticated;
revoke all on function public.lw_reserve_password(uuid,integer) from public, anon, authenticated;
grant execute on function public.lw_reserve_password(uuid,integer) to service_role;
revoke all on function public.lw_username_conflicts(jsonb) from public, anon, authenticated;
grant execute on function public.lw_username_conflicts(jsonb) to service_role;
grant execute on function public.lw_prepare_roster(uuid,uuid,uuid,text,jsonb), public.lw_claim_batch(uuid,uuid,uuid),
  public.lw_finish_account(uuid,uuid,uuid,uuid), public.lw_release_batch(uuid,uuid), public.lw_find_auth(text),
  public.lw_take_credentials(uuid,uuid), public.lw_begin_reset(uuid,uuid,uuid), public.lw_finish_reset(uuid,uuid),
  public.lw_take_reset(uuid,uuid), public.lw_rate_limit(text,integer) to service_role;
