-- Additive migration. No owner or public expression is provisioned here.
create schema space_private;
revoke all on schema space_private from public, anon, authenticated;
create table space_private.owner_account (singleton boolean primary key default true check(singleton), uid uuid not null unique);
create function public.is_space_owner() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select from space_private.owner_account where uid = auth.uid())
$$;
revoke all on function public.is_space_owner() from public, anon, authenticated;
grant execute on function public.is_space_owner() to authenticated;

-- Restrictive policies are ANDed with existing compatibility policies.
create policy owner_only on public.thoughts as restrictive for all to authenticated
  using (public.is_space_owner()) with check (public.is_space_owner());
create policy owner_only on public.thought_links as restrictive for all to authenticated
  using (public.is_space_owner()) with check (public.is_space_owner());
create policy owner_only on public.books as restrictive for all to authenticated
  using (public.is_space_owner()) with check (public.is_space_owner());
revoke all on public.thoughts, public.thought_links, public.books from anon;
alter table public.thoughts add column recorded_at timestamptz;
-- Keep the original audit timestamp during this migration (the CLI applies it transactionally).
alter table public.thoughts disable trigger thoughts_set_updated_at;
-- Backfill only rows missing their logical timestamp.
update public.thoughts set recorded_at = created_at where recorded_at is null;
alter table public.thoughts enable trigger thoughts_set_updated_at;
alter table public.thoughts alter column recorded_at set default now(), alter column recorded_at set not null;
alter table public.thoughts add constraint recorded_at_finite check (isfinite(recorded_at));
create index thoughts_recorded_order on public.thoughts(recorded_at desc, id desc);

create table space_private.expression (
  thought_id uuid not null references public.thoughts(id) on delete cascade,
  slot text not null check (slot in ('original','zh','ja','en','ko','de')),
  instance_id uuid not null unique default gen_random_uuid(),
  revision bigint not null default 1,
  published boolean not null default false,
  primary key(thought_id, slot)
);
create table space_private.epoch (
  singleton boolean primary key default true check(singleton),
  all_rev bigint not null default 0,
  public_rev bigint not null default 0
);
insert into space_private.epoch default values;
insert into space_private.expression(thought_id,slot)
select t.id,k.slot from public.thoughts t
cross join lateral (select 'original' as slot union all select jsonb_object_keys(t.versions)) k;

create function public.has_published_expression(p_id uuid) returns boolean
language sql volatile security definer set search_path = '' as $$
  select public.is_space_owner() and exists(
    select from space_private.expression e where e.thought_id=p_id and e.published)
$$;
revoke all on function public.has_published_expression(uuid) from public, anon, authenticated;
grant execute on function public.has_published_expression(uuid) to authenticated;

create function space_private.guard_thought() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.created_at := statement_timestamp();
    if current_user = 'authenticated' then new.recorded_at := new.created_at; end if;
    return new;
  end if;
  if tg_op = 'UPDATE' and (new.created_at is distinct from old.created_at or new.id <> old.id) then
    raise exception 'Thought identity and actual creation time are immutable' using errcode='23514';
  end if;
  if current_user = 'authenticated' and
      (public.has_published_expression(old.id) or
        (tg_op = 'UPDATE' and new.recorded_at is distinct from old.recorded_at)) then
    raise exception 'Use the current Space client for this change' using errcode='42501';
  end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end $$;
create trigger p1_guard before insert or update or delete on public.thoughts
for each row execute function space_private.guard_thought();

create function space_private.sync_expressions() returns trigger
language plpgsql security definer set search_path = '' as $$
-- The API session may preload safeupdate, including for nested trigger SQL.
declare public_changed boolean := false;
begin
  if tg_op='DELETE' then
    update space_private.epoch set all_rev = all_rev+1,
      public_rev = public_rev + case when exists(
        select from space_private.expression where thought_id=old.id and published) then 1 else 0 end
    where singleton = true;
    return old;
  end if;
  if tg_op='UPDATE' then
    select exists(select from space_private.expression e where e.thought_id=new.id and e.published
      and (new.recorded_at is distinct from old.recorded_at or
        case when e.slot='original' then new.body is distinct from old.body
             else (new.versions->>e.slot) is distinct from (old.versions->>e.slot) end))
      into public_changed;
    update space_private.expression e set revision=revision+1 where e.thought_id=new.id
      and (case when e.slot='original' then new.body is distinct from old.body
           else (new.versions->>e.slot) is distinct from (old.versions->>e.slot) end);
    delete from space_private.expression where thought_id=new.id and slot<>'original' and not(new.versions ? slot);
  end if;
  insert into space_private.expression(thought_id,slot)
    select new.id,k.slot from (select 'original' as slot union all select jsonb_object_keys(new.versions)) k
    on conflict(thought_id,slot) do nothing;
  update space_private.epoch set all_rev=all_rev+1,public_rev=public_rev+public_changed::int
  where singleton = true;
  return new;
end $$;
create trigger p1_sync after insert or update on public.thoughts
for each row execute function space_private.sync_expressions();
-- BEFORE so cascade has not removed the publication state.
create trigger p1_sync_delete before delete on public.thoughts
for each row execute function space_private.sync_expressions();

create function public.space_create(p_body text, p_recorded_at timestamptz default now()) returns uuid
language plpgsql security definer set search_path = '' as $$
declare tid uuid;
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  insert into public.thoughts(body,recorded_at) values(btrim(p_body),p_recorded_at) returning id into tid;
  return tid;
end $$;

-- Lock the parent first (same lock order as the legacy write trigger).
create function public.space_expression(p_thought uuid, p_slot text, p_instance uuid, p_revision bigint,
  p_action text, p_body text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare e space_private.expression%rowtype;
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  perform 1 from public.thoughts where id=p_thought for update;
  if not found then raise exception 'Thought changed' using errcode='40001'; end if;
  if p_slot is null or p_slot not in ('original','zh','ja','en','ko','de') then
    raise exception 'Invalid expression slot' using errcode='22023';
  end if;
  select * into e from space_private.expression where thought_id=p_thought and slot=p_slot;
  if p_action='add' then
    if e.instance_id is not null or p_instance is not null or p_revision is not null or p_slot='original' then
      raise exception 'Expression changed' using errcode='40001';
    end if;
    update public.thoughts set versions=jsonb_set(versions,array[p_slot],to_jsonb(btrim(p_body))) where id=p_thought;
    return;
  end if;
  if e.instance_id is null or e.instance_id is distinct from p_instance or e.revision is distinct from p_revision then
    raise exception 'Expression changed; reload before retrying' using errcode='40001';
  end if;
  case p_action
  when 'save' then
    if p_slot='original' then update public.thoughts set body=btrim(p_body) where id=p_thought;
    else update public.thoughts set versions=jsonb_set(versions,array[p_slot],to_jsonb(btrim(p_body))) where id=p_thought; end if;
  when 'delete' then
    if p_slot='original' then raise exception 'Original is required' using errcode='22023'; end if;
    update public.thoughts set versions=versions-p_slot where id=p_thought;
  when 'publish','withdraw' then
    if e.published is distinct from (p_action='publish') then
      update space_private.expression set published=(p_action='publish'),revision=revision+1 where instance_id=e.instance_id;
      update space_private.epoch set all_rev=all_rev+1,public_rev=public_rev+1
      where singleton = true;
    end if;
  else raise exception 'Invalid action' using errcode='22023';
  end case;
end $$;

create function public.space_record_time(p_id uuid,p_expected timestamptz,p_time timestamptz) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not public.is_space_owner() then raise exception 'Owner only' using errcode='42501'; end if;
  update public.thoughts set recorded_at=p_time where id=p_id and recorded_at=p_expected;
  if not found then raise exception 'Record time changed' using errcode='40001'; end if;
end $$;

-- One STABLE SQL statement: epoch and rows share a Postgres statement snapshot.
-- A relevant mutation invalidates traversal; restart instead of silently skipping rows.
create function public.space_feed(p_scope text default 'public',p_query text default '',
  p_before_time timestamptz default null,p_before_id uuid default null,
  p_epoch text default null,p_limit integer default 25) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
  if p_scope is null or p_scope not in ('public','all') or
     (p_before_time is null) <> (p_before_id is null) or
     (p_before_time is not null and p_epoch is null) or length(coalesce(p_query,''))>200 then
      raise exception 'Invalid feed request' using errcode='22023'; end if;
  if p_scope='all' and not public.is_space_owner() then
     raise exception 'Owner only' using errcode='42501'; end if;
  perform set_config('response.headers','[{"Cache-Control":"no-store"}]',true);
  with state as (
    select (case when p_scope='all' then all_rev else public_rev end)::text as revision from space_private.epoch
  ), visible as (
    select t.id,t.recorded_at, jsonb_agg(
      jsonb_build_object('slot',e.slot,'body',b.body)
      || case when p_scope='all' then jsonb_build_object('instance_id',e.instance_id,
        'revision',e.revision::text,'published',e.published) else '{}'::jsonb end
      order by (e.slot<>'original'),e.slot) as expressions
    from public.thoughts t join space_private.expression e on t.id=e.thought_id
    cross join lateral (select case when e.slot='original' then t.body else t.versions->>e.slot end as body) b
    where (p_scope='all' or e.published) and b.body is not null
      and (p_epoch is null or p_epoch=(select revision from state))
      and (p_before_time is null or (t.recorded_at,t.id)<(p_before_time,p_before_id))
    group by t.id,t.recorded_at
    having length(btrim(coalesce(p_query,'')))=0 or
      bool_or(strpos(lower(b.body),lower(btrim(p_query)))>0)
    order by t.recorded_at desc,t.id desc limit least(greatest(coalesce(p_limit,25),1),50)+1
  ), ordered as (
    select *,row_number() over(order by recorded_at desc,id desc) as n from visible
  )
  select jsonb_build_object('epoch',state.revision,'restart',p_epoch is not null and p_epoch<>state.revision,
    'more',count(ordered.id)>least(greatest(coalesce(p_limit,25),1),50),
    'items',coalesce(jsonb_agg(jsonb_build_object('id',ordered.id,'recorded_at',ordered.recorded_at,'expressions',ordered.expressions)
          order by ordered.n) filter(where ordered.n<=least(greatest(coalesce(p_limit,25),1),50)),'[]'::jsonb))
  into result from state left join ordered on true group by state.revision;
  return result;
end $$;

revoke all on function public.space_create(text,timestamptz),
 public.space_expression(uuid,text,uuid,bigint,text,text),
 public.space_record_time(uuid,timestamptz,timestamptz),
 public.space_feed(text,text,timestamptz,uuid,text,integer) from public, anon, authenticated;
grant execute on function public.space_create(text,timestamptz),
 public.space_expression(uuid,text,uuid,bigint,text,text),
 public.space_record_time(uuid,timestamptz,timestamptz) to authenticated;
grant execute on function public.space_feed(text,text,timestamptz,uuid,text,integer) to anon, authenticated;
