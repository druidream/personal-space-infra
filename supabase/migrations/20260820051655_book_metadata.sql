-- Cached bibliographic records from external ISBN lookups.
-- Keep this table separate from public.books, which stores personal reading state.
-- search-book (Edge Function) is the supported reader and writer.

create table public.book_metadata (
  isbn13 text primary key,
  isbn10 text,
  title text not null,
  subtitle text,
  authors text[] not null default '{}',
  publisher text,
  published_date text,
  description text,
  page_count integer,
  language text,
  cover_url text,
  categories text[] not null default '{}',
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint book_metadata_isbn13_format
    check (isbn13 ~ '^[0-9]{13}$'),
  constraint book_metadata_isbn10_format
    check (isbn10 is null or isbn10 ~ '^[0-9]{9}[0-9X]$'),
  constraint book_metadata_page_count_positive
    check (page_count is null or page_count > 0)
);

comment on table public.book_metadata is
  'Cached external book metadata keyed by ISBN-13. Not user reading data.';
comment on column public.book_metadata.isbn13 is
  'Canonical ISBN-13, digits only.';
comment on column public.book_metadata.isbn10 is
  'ISBN-10 when the edition maps to one, digits plus optional X.';
comment on column public.book_metadata.authors is
  'Ordered author names from the upstream provider.';
comment on column public.book_metadata.published_date is
  'Provider date string. Granularity varies: YYYY, YYYY-MM, or YYYY-MM-DD.';
comment on column public.book_metadata.fetched_at is
  'When this cache row was last refreshed from an external provider.';

create trigger book_metadata_set_updated_at
before update on public.book_metadata
for each row
execute function public.set_updated_at();

alter table public.book_metadata enable row level security;

-- Internal cache: no Data API access for browser roles.
-- service_role bypasses RLS and is used only by the Edge Function.
revoke all on table public.book_metadata from anon, authenticated;
grant all on table public.book_metadata to service_role;
