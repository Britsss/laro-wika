create function public.lw_teacher_session_exists(p_user uuid, p_session uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from auth.sessions
    where id = p_session and user_id = p_user and (not_after is null or not_after > now())
  );
$$;

revoke all on function public.lw_teacher_session_exists(uuid, uuid) from public, anon, authenticated;
grant execute on function public.lw_teacher_session_exists(uuid, uuid) to service_role;

create function public.lw_teacher_password_session()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(auth.jwt()->'amr' @> '[{"method":"password"}]'::jsonb, false)
    and public.lw_teacher_session_exists(auth.uid(), (auth.jwt()->>'session_id')::uuid);
$$;

revoke all on function public.lw_teacher_password_session() from public, anon;
grant execute on function public.lw_teacher_password_session() to authenticated;

create or replace function public.lw_owns_class(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.lw_teacher_password_session() and exists (
    select 1 from public.lw_classes c join public.lw_teachers t on t.id = c.teacher_id
    where c.id = target and t.id = auth.uid() and t.active and c.active
  );
$$;

alter policy teacher_self on public.lw_teachers
  using (id = auth.uid() and active and (select public.lw_teacher_password_session()));
