-- Preserve existing enrollments; new accounts require explicit code confirmation.
alter table public.lw_classes add column code text;
create function public.lw_class_code() returns text language plpgsql volatile set search_path='' as $$
declare candidate text;
begin
  loop
    candidate := upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));
    if not exists(select 1 from public.lw_classes where code=candidate) then return candidate; end if;
  end loop;
end; $$;
update public.lw_classes set code=public.lw_class_code();
alter table public.lw_classes alter column code set default public.lw_class_code();
alter table public.lw_classes alter column code set not null;
alter table public.lw_classes add constraint lw_class_code_unique unique(code);
alter table public.lw_classes add constraint lw_class_code_format check(code ~ '^[A-Z0-9]{6}$');
alter table public.lw_students add column issuing_teacher_id uuid references public.lw_teachers(id);
alter table public.lw_students add column enrollment_confirmed boolean not null default false;
update public.lw_students s set issuing_teacher_id=c.teacher_id,enrollment_confirmed=true from public.lw_classes c where c.id=s.class_id;
alter table public.lw_students alter column issuing_teacher_id set not null;
create function public.lw_student_issuer() returns trigger language plpgsql set search_path='' as $$
begin
  if TG_OP='INSERT' then
    select teacher_id into NEW.issuing_teacher_id from public.lw_classes where id=NEW.class_id;
  elsif NEW.issuing_teacher_id is distinct from OLD.issuing_teacher_id then raise exception 'not_owned';
  end if;
  return NEW;
end; $$;
create trigger lw_student_issuer before insert or update on public.lw_students for each row execute function public.lw_student_issuer();
create function public.lw_join_class(p_student uuid,p_class uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare s public.lw_students;
begin
  select * into s from public.lw_students where id=p_student for update;
  if not found or s.status<>'active' or s.must_change_password then raise exception 'not_owned'; end if;
  perform 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id
    where c.id=p_class and c.teacher_id=s.issuing_teacher_id and c.active and t.active for share of c,t;
  if not found then raise exception 'not_owned'; end if;
  if s.enrollment_confirmed and s.class_id<>p_class then raise exception 'operation_conflict'; end if;
  update public.lw_students set class_id=p_class,enrollment_confirmed=true where id=p_student;
  return p_class;
end; $$;
create function public.lw_onboard_teacher(p_id uuid,p_name text) returns uuid
language plpgsql security definer set search_path='' as $$
begin
  insert into public.lw_teachers(id,display_name) values(p_id,p_name) on conflict(id) do nothing;
  return p_id;
end; $$;
create or replace function public.lw_student_ready() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.lw_students s join public.lw_classes c on c.id=s.class_id
 join public.lw_teachers t on t.id=c.teacher_id where s.auth_user_id=auth.uid() and s.status='active'
 and not s.must_change_password and s.enrollment_confirmed and c.active and t.active
 and coalesce((auth.jwt()->'app_metadata'->>'lw_password_version')::integer,0)=s.password_version);
$$;
grant select(enrollment_confirmed) on public.lw_students to authenticated;
revoke all on function public.lw_join_class(uuid,uuid),public.lw_onboard_teacher(uuid,text),public.lw_class_code(),public.lw_student_issuer() from public,anon,authenticated;
grant execute on function public.lw_join_class(uuid,uuid),public.lw_onboard_teacher(uuid,text),public.lw_class_code(),public.lw_student_issuer() to service_role;
