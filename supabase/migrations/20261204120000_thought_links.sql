-- Undirected connection between two thoughts.
-- thought_a is the lesser id, so either insertion order is one row.
-- This version stores no relationship kind. A later migration can add one.
-- Neither thought owns the other. Deleting a thought removes the connection
-- and leaves the other thought.

create table public.thought_links (
  thought_a uuid not null references public.thoughts (id) on delete cascade,
  thought_b uuid not null references public.thoughts (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (thought_a, thought_b),
  constraint thought_links_ordered check (thought_a < thought_b)
);

comment on table public.thought_links is
  'One undirected connection between two thoughts. This version has no relationship kind. Deleting a thought removes the connection and leaves the other thought.';

create index thought_links_thought_b_idx on public.thought_links (thought_b);

create or replace function public.thought_links_order()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  lesser uuid;
begin
  if new.thought_a > new.thought_b then
    lesser := new.thought_a;
    new.thought_a := new.thought_b;
    new.thought_b := lesser;
  end if;
  return new;
end;
$$;

comment on function public.thought_links_order() is
  'Stores the lesser thought id in thought_a so a connection has one row.';

create trigger thought_links_order
before insert on public.thought_links
for each row
execute function public.thought_links_order();

alter table public.thought_links enable row level security;

create policy "Authenticated users can select thought links"
  on public.thought_links
  for select
  to authenticated
  using (true);

create policy "Authenticated users can insert thought links"
  on public.thought_links
  for insert
  to authenticated
  with check (true);

create policy "Authenticated users can delete thought links"
  on public.thought_links
  for delete
  to authenticated
  using (true);

grant select, insert, delete
  on table public.thought_links
  to authenticated;

revoke all on function public.thought_links_order() from public;
revoke all on function public.thought_links_order() from anon, authenticated;
grant execute on function public.thought_links_order() to authenticated;
