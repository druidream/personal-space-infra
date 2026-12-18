-- Auxiliary projections are owner-only, even for the Public Prompt Generator.
create function space_private.aux_card(p_id uuid,p_public boolean) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_build_object('id',t.id,'recorded_at',t.recorded_at,'expressions',q.items)
  from public.thoughts t cross join lateral (
    select jsonb_agg(jsonb_build_object('slot',e.slot,'body',b.body,
      'instance_id',e.instance_id,'revision',e.revision::text,'published',e.published)
      order by e.slot<>'original',e.slot) as items
    from space_private.expression e
    cross join lateral (select case when e.slot='original' then t.body else t.versions->>e.slot end as body) b
    where e.thought_id=t.id and (not p_public or e.published) and b.body is not null
  ) q where t.id=p_id and q.items is not null
$$;

create function public.space_aux_thought(p_id uuid,p_scope text default 'all') returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  if p_scope is null or p_scope not in ('public','all') then raise exception 'Invalid scope' using errcode='22023'; end if;
  perform set_config('response.headers','[{"Cache-Control":"no-store"}]',true);
  return space_private.aux_card(p_id,p_scope='public');
end $$;

create function public.space_connections(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  perform set_config('response.headers','[{"Cache-Control":"no-store"}]',true);
  select coalesce(jsonb_agg(card.body order by target.recorded_at desc,target.id desc),'[]'::jsonb)
    into result from public.thought_links l
    join public.thoughts target on target.id=case when l.thought_a=p_id then l.thought_b else l.thought_a end
    cross join lateral (select space_private.aux_card(target.id,false) as body) card
    where l.thought_a=p_id or l.thought_b=p_id;
  return result;
end $$;

create function public.space_connection_change(p_id uuid,p_other uuid,p_link boolean) returns void
language plpgsql security invoker set search_path='' as $$
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  if p_id is null or p_other is null or p_id=p_other or p_link is null then
    raise exception 'Choose a different Thought' using errcode='22023'; end if;
  if p_link then
    insert into public.thought_links(thought_a,thought_b)
      values(least(p_id,p_other),greatest(p_id,p_other)) on conflict do nothing;
  else
    delete from public.thought_links where thought_a=least(p_id,p_other) and thought_b=greatest(p_id,p_other);
  end if;
end $$;

-- One transaction: a missing/deleted source rolls creation back, rather than
-- leaving an unlinked private draft. The same P1 create path supplies the defaults.
create function public.space_create_linked(p_source uuid,p_body text,p_recorded_at timestamptz) returns uuid
language plpgsql security invoker set search_path='' as $$
declare tid uuid;
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  if p_source is null then raise exception 'Missing source' using errcode='22023'; end if;
  tid:=public.space_create(p_body,p_recorded_at);
  perform public.space_connection_change(p_source,tid,true);
  return tid;
end $$;

revoke all on function public.space_aux_thought(uuid,text),public.space_connections(uuid),
 public.space_connection_change(uuid,uuid,boolean),public.space_create_linked(uuid,text,timestamptz)
 from public,anon,authenticated;
grant execute on function public.space_aux_thought(uuid,text),public.space_connections(uuid),
 public.space_connection_change(uuid,uuid,boolean),public.space_create_linked(uuid,text,timestamptz)
 to authenticated;
