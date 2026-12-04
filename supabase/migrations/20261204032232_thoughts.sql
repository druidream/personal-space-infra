-- Personal thought captures. One row per note.
-- Search goes through search_thoughts so LIKE metacharacters stay literal.
-- PostgREST's ilike filter rewrites * to %, which cannot express a literal asterisk.

create table public.thoughts (
  id uuid primary key default gen_random_uuid(),
  body text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint thoughts_body_not_blank
    check (length(btrim(body)) > 0)
);

comment on table public.thoughts is
  'Personal thought captures. One row per note.';
comment on column public.thoughts.body is
  'Required note text. Blank and whitespace-only values are rejected.';
comment on column public.thoughts.created_at is
  'When the thought was written. List order uses this, not updated_at.';

create index thoughts_created_at_idx on public.thoughts (created_at desc);

create trigger thoughts_set_updated_at
before update on public.thoughts
for each row
execute function public.set_updated_at();

alter table public.thoughts enable row level security;

create policy "Authenticated users can select thoughts"
  on public.thoughts
  for select
  to authenticated
  using (true);

create policy "Authenticated users can insert thoughts"
  on public.thoughts
  for insert
  to authenticated
  with check (true);

create policy "Authenticated users can update thoughts"
  on public.thoughts
  for update
  to authenticated
  using (true)
  with check (true);

create policy "Authenticated users can delete thoughts"
  on public.thoughts
  for delete
  to authenticated
  using (true);

grant select, insert, update, delete
  on table public.thoughts
  to authenticated;

-- security invoker so RLS applies. search_path is empty so names are qualified.
-- Escape order is backslash, then percent, then underscore.
-- An empty or whitespace query matches nothing, not the whole table.
create function public.search_thoughts(
  query text,
  result_limit integer default 50
)
returns setof public.thoughts
language sql
stable
security invoker
set search_path = ''
as $$
  select *
  from public.thoughts
  where length(btrim(query)) > 0
    and public.thoughts.body ilike (
      '%'
      || replace(
           replace(
             replace(query, E'\\', E'\\\\'),
             '%',
             E'\\%'
           ),
           '_',
           E'\\_'
         )
      || '%'
    ) escape E'\\'
  order by public.thoughts.created_at desc
  limit least(coalesce(result_limit, 50), 50);
$$;

comment on function public.search_thoughts(text, integer) is
  'Substring search of thought bodies. Escapes LIKE metacharacters so percent, underscore, asterisk, and backslash match literally.';

revoke all on function public.search_thoughts(text, integer) from public;
revoke all on function public.search_thoughts(text, integer) from anon, authenticated;
grant execute on function public.search_thoughts(text, integer) to authenticated;
