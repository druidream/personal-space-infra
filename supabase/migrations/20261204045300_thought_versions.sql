-- Optional handwritten language versions of one thought.
-- The original text stays in thoughts.body, with no language code.
-- versions may contain zh, ja, en, ko, and de. It is not another thought,
-- so created_at, list order, and activity counts stay on the original row.

create function public.thought_versions_valid(versions jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.jsonb_typeof(versions) = 'object'
    and not exists (
      select 1
      from pg_catalog.jsonb_each(versions) as item(key, value)
      where item.key not in ('zh', 'ja', 'en', 'ko', 'de')
         or pg_catalog.jsonb_typeof(item.value) <> 'string'
         or length(pg_catalog.btrim(item.value #>> '{}')) = 0
    );
$$;

comment on function public.thought_versions_valid(jsonb) is
  'True when versions is an object whose keys are zh, ja, en, ko, or de and whose values are non-blank text.';

revoke all on function public.thought_versions_valid(jsonb) from public;
revoke all on function public.thought_versions_valid(jsonb) from anon, authenticated;
grant execute on function public.thought_versions_valid(jsonb) to authenticated;

alter table public.thoughts
  add column versions jsonb not null default '{}'::jsonb;

alter table public.thoughts
  add constraint thoughts_versions_valid
  check (public.thought_versions_valid(versions));

comment on column public.thoughts.versions is
  'Optional handwritten texts in zh, ja, en, ko, and de. The original note stays in body and is not copied here.';

-- Same escape order as before: backslash, percent, underscore.
-- A match in any version still returns the thought once, ordered by created_at.
create or replace function public.search_thoughts(
  query text,
  result_limit integer default 50
)
returns setof public.thoughts
language sql
stable
security invoker
set search_path = ''
as $$
  with escaped as (
    select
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
      || '%' as pattern
  )
  select public.thoughts.*
  from public.thoughts
  cross join escaped
  where length(pg_catalog.btrim(query)) > 0
    and (
      public.thoughts.body ilike escaped.pattern escape E'\\'
      or exists (
        select 1
        from pg_catalog.jsonb_each_text(public.thoughts.versions) as version(language, body)
        where version.body ilike escaped.pattern escape E'\\'
      )
    )
  order by public.thoughts.created_at desc
  limit least(coalesce(result_limit, 50), 50);
$$;

comment on function public.search_thoughts(text, integer) is
  'Substring search of the original body and handwritten language versions. Escapes LIKE metacharacters so percent, underscore, asterisk, and backslash match literally. Returns each thought once.';
