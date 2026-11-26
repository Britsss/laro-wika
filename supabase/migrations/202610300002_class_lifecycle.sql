-- Owner-only lifecycle operations share transactional receipts with learning.
create function public.lw_class_lifecycle(p_actor uuid,p_action text,p_body jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.lw_classes; s public.lw_students; r public.lw_learning_operations; result jsonb;
 op uuid:=(p_body->>'operation_id')::uuid;
begin
 perform pg_advisory_xact_lock(hashtextextended(p_actor::text,0));
 perform 1 from public.lw_teachers where id=p_actor and active for share;
 if not found then raise exception 'not_owned'; end if;
 select * into c from public.lw_classes where id=(p_body->>'class_id')::uuid and teacher_id=p_actor for update;
 if not found then raise exception 'not_owned'; end if;
 select * into r from public.lw_learning_operations where id=op;
 if found then
  if r.actor_id<>p_actor or r.action<>p_action or r.body<>p_body then raise exception 'operation_conflict'; end if;
  return r.result;
 end if;
 if p_action='rename_class' then
  if not c.active or length(trim(p_body->>'name')) not between 1 and 100 then raise exception 'operation_conflict'; end if;
  update public.lw_classes set name=trim(p_body->>'name') where id=c.id returning * into c;
 elsif p_action in ('archive_class','reactivate_class') then
  update public.lw_classes set active=p_action='reactivate_class' where id=c.id returning * into c;
  if not c.active then
   delete from public.lw_student_sessions where student_id in (select id from public.lw_students where class_id=c.id);
  end if;
 elsif p_action in ('deactivate_student','reactivate_student') then
  if not c.active then raise exception 'not_owned'; end if;
  select * into s from public.lw_students where id=(p_body->>'student_id')::uuid and class_id=c.id for update;
  if not found or s.status not in ('active','inactive') then raise exception 'operation_conflict'; end if;
  update public.lw_students set status=case when p_action='deactivate_student' then 'inactive' else 'active' end where id=s.id returning * into s;
  result:=jsonb_build_object('student',jsonb_build_object('id',s.id,'status',s.status));
 else raise exception 'not_owned'; end if;
 result:=coalesce(result,jsonb_build_object('class',to_jsonb(c)));
 insert into public.lw_learning_operations(id,actor_id,action,body,result) values(op,p_actor,p_action,p_body,result);
 return result;
end; $$;
revoke all on function public.lw_class_lifecycle(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.lw_class_lifecycle(uuid,text,jsonb) to service_role;
