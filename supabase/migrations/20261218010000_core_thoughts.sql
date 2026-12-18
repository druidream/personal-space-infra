-- P2 extends P1 without changing its mutation API or legacy compatibility.
create function space_private.thought_version(p_id uuid) returns text
language sql stable set search_path = '' as $$
  select md5(jsonb_build_array(t.recorded_at,t.updated_at,t.body,t.versions,
    (select jsonb_agg(jsonb_build_array(e.instance_id,e.revision,e.published) order by e.slot)
      from space_private.expression e where e.thought_id=t.id))::text)
  from public.thoughts t where t.id=p_id
$$;

create function public.space_delete_thought(p_id uuid,p_expected text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  perform 1 from public.thoughts where id=p_id for update;
  if not found or p_expected is null or space_private.thought_version(p_id) is distinct from p_expected then
    raise exception 'Thought changed; review before deleting' using errcode='40001';
  end if;
  delete from public.thoughts where id=p_id;
end $$;

-- The only Public-owner additions are edit identities for already-visible expressions.
-- Guest Public and unmanaged author Public are identical; no private expressions or
-- full-Thought deletion tokens can enter either Public payload.
create function public.space_core_feed(p_scope text default 'public',p_query text default '',
  p_before_time timestamptz default null,p_before_id uuid default null,
  p_epoch text default null,p_limit integer default 25,
  p_from timestamptz default null,p_until timestamptz default null,p_manage boolean default false) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if p_scope is null or p_scope not in ('public','all') or
     (p_before_time is null) <> (p_before_id is null) or
     (p_before_time is not null and p_epoch is null) or length(coalesce(p_query,''))>200
     or (p_from is null) <> (p_until is null)
     or (p_from is not null and p_from>=p_until)
     or p_manage is null then
      raise exception 'Invalid feed request' using errcode='22023'; end if;
  if (p_scope='all' or p_manage) and not public.is_space_owner() then
     raise exception 'Owner only' using errcode='42501'; end if;
  perform set_config('response.headers','[{"Cache-Control":"no-store"}]',true);
  with state as (
    select (case when p_scope='all' then all_rev else public_rev end)::text as revision from space_private.epoch
  ), visible as (
    select t.id,t.recorded_at
    from public.thoughts t
    where (p_from is null or (t.recorded_at>=p_from and t.recorded_at<p_until))
      and exists (
        select 1 from space_private.expression e
        cross join lateral (select case when e.slot='original' then t.body else t.versions->>e.slot end as body) b
        where e.thought_id=t.id and (p_scope='all' or e.published) and b.body is not null
          and (length(btrim(coalesce(p_query,'')))=0 or strpos(lower(b.body),lower(btrim(p_query)))>0)
      )
  ), slice as (
    select * from visible
    where (p_epoch is null or p_epoch=(select revision from state))
      and (p_before_time is null or (recorded_at,id)<(p_before_time,p_before_id))
    order by recorded_at desc,id desc limit least(greatest(coalesce(p_limit,25),1),50)+1
  ), ordered as (
    select slice.*, x.expressions,row_number() over(order by slice.recorded_at desc,slice.id desc) as n
    from slice join public.thoughts t on t.id=slice.id
    cross join lateral (
      select jsonb_agg(jsonb_build_object('slot',e.slot,'body',b.body)
        || case when p_scope='all' or p_manage then jsonb_build_object('instance_id',e.instance_id,
          'revision',e.revision::text,'published',e.published) else '{}'::jsonb end
        order by (e.slot<>'original'),e.slot) as expressions
      from space_private.expression e
      cross join lateral (select case when e.slot='original' then t.body else t.versions->>e.slot end as body) b
      where e.thought_id=t.id and (p_scope='all' or e.published) and b.body is not null
    ) x
  )
  select jsonb_build_object('epoch',state.revision,'restart',p_epoch is not null and p_epoch<>state.revision,
    'total',(select count(*) from visible),
    'more',count(ordered.id)>least(greatest(coalesce(p_limit,25),1),50),
    'items',coalesce(jsonb_agg(jsonb_build_object('id',ordered.id,'recorded_at',ordered.recorded_at,'expressions',ordered.expressions)
          || case when p_scope='all' then jsonb_build_object('delete_token',space_private.thought_version(ordered.id)) else '{}'::jsonb end
          order by ordered.n) filter(where ordered.n<=least(greatest(coalesce(p_limit,25),1),50)),'[]'::jsonb))
  into result from state left join ordered on true group by state.revision;
  return result;
end $$;

revoke all on function public.space_delete_thought(uuid,text),
  public.space_core_feed(text,text,timestamptz,uuid,text,integer,timestamptz,timestamptz,boolean)
  from public, anon, authenticated;
grant execute on function public.space_delete_thought(uuid,text) to authenticated;
grant execute on function public.space_core_feed(text,text,timestamptz,uuid,text,integer,timestamptz,timestamptz,boolean)
  to anon, authenticated;
