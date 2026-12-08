alter table public.lw_students
 add column nickname text not null default ''
 check (length(nickname) <= 120 and nickname = btrim(nickname) and nickname !~ '[[:cntrl:]]');

create or replace function public.lw_update_student_profile(p_actor uuid,p_version integer,p_body jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 s public.lw_students;
 r public.lw_learning_operations;
 result jsonb;
 op uuid := (p_body->>'operation_id')::uuid;
 action_name text := p_body->>'action';
 new_nickname text := btrim(p_body->>'nickname');
 new_avatar text := p_body->>'avatar_id';
begin
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
 select * into s from public.lw_students where auth_user_id=p_actor for update;
 if not found or s.status<>'active' or s.must_change_password or not s.enrollment_confirmed or s.password_version<>p_version then raise exception 'not_owned'; end if;
 perform 1 from public.lw_classes c join public.lw_teachers t on t.id=c.teacher_id
 where c.id=s.class_id and c.active and t.active for share of c,t;
 if not found then raise exception 'not_owned'; end if;

 if action_name = 'update_student_nickname' then
  if jsonb_typeof(p_body->'nickname') is distinct from 'string' or length(new_nickname) > 120 or new_nickname ~ '[[:cntrl:]]' then raise exception 'operation_conflict'; end if;
 elsif action_name = 'update_student_avatar' then
  if new_avatar is null or new_avatar not in ('christian', 'irah', 'jeremia', 'lein', 'mariella', 'addie') then raise exception 'operation_conflict'; end if;
 else
  raise exception 'operation_conflict';
 end if;

 select * into r from public.lw_learning_operations where id=op;
 if found then
  if r.actor_id<>p_actor or r.action<>action_name or r.body<>p_body then raise exception 'operation_conflict'; end if;
  return r.result;
 end if;
 if action_name = 'update_student_nickname' then
  update public.lw_students set nickname=new_nickname where id=s.id;
  result := jsonb_build_object('nickname',new_nickname);
 else
  update public.lw_students set avatar_id=new_avatar where id=s.id;
  result := jsonb_build_object('avatar_id',new_avatar);
 end if;
 insert into public.lw_learning_operations(id,actor_id,action,body,result)
 values(op,p_actor,action_name,p_body,result);
 return result;
end; $$;
revoke all on function public.lw_update_student_profile(uuid,integer,jsonb) from public,anon,authenticated;
grant execute on function public.lw_update_student_profile(uuid,integer,jsonb) to service_role;
