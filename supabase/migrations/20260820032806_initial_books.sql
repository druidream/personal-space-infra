-- Initial books domain.
-- Future domains (posts, photos, projects) must get their own tables.
-- Do not collapse unrelated content into a generic (type, data) table.

create type public.book_status as enum (
  'want_to_read',
  'reading',
  'finished'
);

create table public.books (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  author text,
  isbn text,
  cover_url text,
  status public.book_status not null default 'want_to_read',
  rating integer,
  notes text,
  started_at date,
  finished_at date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint books_rating_range
    check (rating is null or (rating >= 1 and rating <= 5)),
  constraint books_finished_after_started
    check (
      finished_at is null
      or started_at is null
      or finished_at >= started_at
    )
);

comment on table public.books is
  'Personal reading archive. One row per book entry.';
comment on column public.books.title is
  'Required display title.';
comment on column public.books.author is
  'Free-text author name. Normalize into an authors table only when needed.';
comment on column public.books.isbn is
  'Optional ISBN-10 or ISBN-13. Stored as text to preserve leading zeros.';
comment on column public.books.cover_url is
  'External or storage URL for the cover image.';
comment on column public.books.status is
  'Reading progress: want_to_read, reading, or finished.';
comment on column public.books.rating is
  'Optional 1-5 rating.';
comment on column public.books.started_at is
  'Date reading started.';
comment on column public.books.finished_at is
  'Date reading finished.';

create index books_status_idx on public.books (status);
create index books_created_at_idx on public.books (created_at desc);

-- Reusable timestamp trigger for this and future domain tables.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;

create trigger books_set_updated_at
before update on public.books
for each row
execute function public.set_updated_at();

alter table public.books enable row level security;

create policy "Authenticated users can select books"
  on public.books
  for select
  to authenticated
  using (true);

create policy "Authenticated users can insert books"
  on public.books
  for insert
  to authenticated
  with check (true);

create policy "Authenticated users can update books"
  on public.books
  for update
  to authenticated
  using (true)
  with check (true);

create policy "Authenticated users can delete books"
  on public.books
  for delete
  to authenticated
  using (true);
