# Database schema

This document describes the current PostgreSQL schema owned by `personal-space-infra`.
`personal-space-web` consumes this schema through the Supabase client and generated TypeScript types.

The source of truth is always the SQL in `supabase/migrations/`. If documentation and migrations disagree, the migrations win.

## Design principles

- One table per domain. Start with `books`. Add `posts`, `photos`, or `projects` as separate tables when those domains exist.
- Do not store unrelated content in a generic `contents(type, data)` table.
- Keep early tables denormalized and easy to evolve. Split `author` into an `authors` table only when relationships require it.
- Keep external bibliographic cache separate from personal reading rows.
- Every schema change is a new migration. Never edit the live database in the Dashboard.

## Entity relationship

```mermaid
erDiagram
  books {
    uuid id PK
    text title
    text author
    text isbn
    text cover_url
    book_status status
    integer rating
    text notes
    date started_at
    date finished_at
    timestamptz created_at
    timestamptz updated_at
  }

  thoughts {
    uuid id PK
    text body
    jsonb versions
    timestamptz created_at
    timestamptz updated_at
  }

  thought_links {
    uuid thought_a PK
    uuid thought_b PK
    timestamptz created_at
  }

  book_metadata {
    text isbn13 PK
    text isbn10
    text title
    text subtitle
    text[] authors
    text publisher
    text published_date
    text description
    integer page_count
    text language
    text cover_url
    text[] categories
    timestamptz fetched_at
    timestamptz created_at
    timestamptz updated_at
  }
```

`thoughts` is independent of `books`. `books` and `book_metadata` are not related by a foreign key. A personal reading row may copy fields from a lookup. Several `books` rows may share an ISBN. Cache rows may exist with no matching `books` row.

`thought_links` joins two `thoughts` rows. The link is undirected: `thought_a` is the lesser id, and neither thought owns the other.

## Enums

### `book_status`

| Value | Meaning |
| --- | --- |
| `want_to_read` | Saved, not started |
| `reading` | Currently reading |
| `finished` | Completed |

## Tables

### `books`

Personal reading archive. One row per book entry.

| Column | Type | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | `uuid` | yes | `gen_random_uuid()` | Primary key |
| `title` | `text` | yes | | Display title |
| `author` | `text` | no | | Free-text author name |
| `isbn` | `text` | no | | ISBN-10 or ISBN-13, stored as text |
| `cover_url` | `text` | no | | External or future storage URL |
| `status` | `book_status` | yes | `want_to_read` | Reading progress |
| `rating` | `integer` | no | | `1`–`5` when set |
| `notes` | `text` | no | | Free-form notes |
| `started_at` | `date` | no | | Date reading started |
| `finished_at` | `date` | no | | Must be on or after `started_at` when both are set |
| `created_at` | `timestamptz` | yes | `now()` | Insert timestamp |
| `updated_at` | `timestamptz` | yes | `now()` | Maintained by `set_updated_at()` |

Constraints:

- `books_rating_range`: `rating` is null or between 1 and 5
- `books_finished_after_started`: `finished_at >= started_at` when both dates are present

Indexes:

- `books_status_idx` on `status`
- `books_created_at_idx` on `created_at desc`

### `thoughts`

Personal thought captures. One row per note.

| Column | Type | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `id` | `uuid` | yes | `gen_random_uuid()` | Primary key |
| `body` | `text` | yes | | Original note, in whatever language it was written. `thoughts_body_not_blank` rejects blank and whitespace-only values. This text has no language code |
| `versions` | `jsonb` | yes | `'{}'` | Optional handwritten versions. Keys are only `zh`, `ja`, `en`, `ko`, and `de`. Each value is non-blank text. The original is not copied here. Existing rows receive `{}` and keep their `body` and `created_at` |
| `created_at` | `timestamptz` | yes | `now()` | When it was written. List order and activity counts use this column, not a language version |
| `updated_at` | `timestamptz` | yes | `now()` | Maintained by `set_updated_at()`. Changing `versions` updates this column and leaves `created_at` alone |

Constraints:

- `thoughts_body_not_blank`: `body` is not blank or whitespace-only
- `thoughts_versions_valid`: `versions` is an object of the five language keys above, checked by `thought_versions_valid(jsonb)`

Indexes:

- `thoughts_created_at_idx` on `created_at desc`

Search this table with `search_thoughts`, not a PostgREST `ilike` filter. The filter rewrites `*` into a wildcard. A language version is part of the same thought, so it does not add a row to activity counts.

### `thought_links`

One undirected connection between two thoughts. This version stores no relationship kind; a later migration can add one without making either thought a parent.

| Column | Type | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `thought_a` | `uuid` | yes | | Lesser thought id. References `thoughts.id` and deletes the connection when that thought is deleted |
| `thought_b` | `uuid` | yes | | Greater thought id. References `thoughts.id` and deletes the connection when that thought is deleted |
| `created_at` | `timestamptz` | yes | `now()` | When the connection was made |

Constraints:

- Primary key `(thought_a, thought_b)`
- `thought_links_ordered`: `thought_a < thought_b`, so a thought cannot connect to itself
- `thought_links_order()` runs before insert and swaps the two ids when they arrive in the other order

Indexes:

- Primary key on `(thought_a, thought_b)`
- `thought_links_thought_b_idx` on `thought_b`

Deleting a thought removes its connections and leaves the other thought. Deleting a connection deletes only this row.

### `book_metadata`

Cached bibliographic records from external ISBN lookups. This is not user reading data.

The frontend must not query this table. Use the `search-book` Edge Function. See [isbn-search.md](isbn-search.md).

| Column | Type | Required | Default | Notes |
| --- | --- | --- | --- | --- |
| `isbn13` | `text` | yes | | Primary key, digits only |
| `isbn10` | `text` | no | | ISBN-10 when the edition maps to one |
| `title` | `text` | yes | | |
| `subtitle` | `text` | no | | |
| `authors` | `text[]` | yes | `'{}'` | Ordered names |
| `publisher` | `text` | no | | |
| `published_date` | `text` | no | | Provider date string; granularity varies |
| `description` | `text` | no | | |
| `page_count` | `integer` | no | | Positive when set |
| `language` | `text` | no | | Usually an ISO 639-1 code |
| `cover_url` | `text` | no | | Remote cover URL |
| `categories` | `text[]` | yes | `'{}'` | |
| `fetched_at` | `timestamptz` | yes | `now()` | Last successful provider refresh |
| `created_at` | `timestamptz` | yes | `now()` | |
| `updated_at` | `timestamptz` | yes | `now()` | Maintained by `set_updated_at()` |

Constraints:

- `book_metadata_isbn13_format`: 13 digits
- `book_metadata_isbn10_format`: 9 digits plus a digit or `X`
- `book_metadata_page_count_positive`: `page_count` is null or greater than 0

## Functions

### `public.set_updated_at()`

Row trigger function that sets `new.updated_at` to the current timestamp.

Reuse this function for future domain tables that have an `updated_at` column. `thoughts` uses it.

### `public.thought_versions_valid(versions jsonb)`

Immutable check used by `thoughts_versions_valid`. Returns true when `versions` is a JSON object whose keys are `zh`, `ja`, `en`, `ko`, or `de` and whose values are non-blank strings. An empty object is valid.

### `public.search_thoughts(query text, result_limit integer)`

Substring search over `thoughts.body` and every text in `thoughts.versions`. Returns at most 50 thoughts, ordered by `created_at` descending. A thought with several matching languages is returned once.

The function escapes `\`, `%`, and `_` before `ILIKE ... ESCAPE '\'`. `*` and other characters stay literal. A blank or whitespace-only `query` returns no rows. `security invoker` so RLS applies. `authenticated` may execute it. `anon` may not.

### `public.thought_links_order()`

Before-insert trigger function. When `thought_a > thought_b`, it swaps them so either client order lands on the same row. A self-link stays equal and fails `thought_links_ordered`.

## Privileges and Row Level Security

Postgres applies two permission layers, in order:

1. **Table GRANT.** Whether the role can touch the table at all. Missing GRANT yields `42501` / `403` (`permission denied for table books`) before RLS runs.
2. **RLS policies.** Which rows that role can see after it is allowed to touch the table. A policy denying rows typically returns `200` with an empty array, not 403.

`authenticated` has `SELECT`, `INSERT`, `UPDATE`, and `DELETE` on `public.books` and `public.thoughts`, `SELECT`, `INSERT`, and `DELETE` on `public.thought_links`, plus `USAGE` on the `book_status` enum and `EXECUTE` on `public.search_thoughts(text, integer)`, `public.thought_versions_valid(jsonb)`, and `public.thought_links_order()`. The `anon` role has none of those grants, so unauthenticated requests are denied.

RLS is enabled on `books`, `thoughts`, and `thought_links`. Authenticated users may select, insert, update, and delete all rows in `books` and `thoughts`. They may select, insert, and delete all rows in `thought_links`. There is no update policy on `thought_links`.

`book_metadata` has RLS enabled and no policies. `anon` and `authenticated` have no GRANT on the table. Only `service_role` (used by `search-book`) reads and writes the cache.

`service_role` bypasses RLS and is reserved for trusted server-side work.

If the archive later needs public read access, grant `SELECT` (and enum `USAGE`) to `anon` and add a matching `SELECT` policy. Do not change Dashboard Privileges without a matching migration.

If the archive later needs per-user isolation, add a `user_id uuid references auth.users(id)` column in a new migration and tighten the policies. Do not do that until there is more than one user.

## Storage

No Storage buckets are provisioned yet. `cover_url` is a text field so covers can be remote URLs.

When covers move into Supabase Storage, add a dedicated migration for the bucket and its policies. Keep bucket names domain-specific, for example `book-covers`, rather than a single mixed-media bucket.

## TypeScript types for `personal-space-web`

Generate types from this schema. Do not hand-write table types in the frontend.

From a running local stack:

```bash
supabase gen types typescript --local > ../personal-space-web/app/types/database.types.ts
```

From a linked remote project:

```bash
supabase gen types typescript --linked > ../personal-space-web/app/types/database.types.ts
```

From a project ref:

```bash
supabase gen types typescript --project-id <project-id> > ../personal-space-web/app/types/database.types.ts
```

Useful aliases in the frontend:

```ts
import type { Database } from './database'

export type Book = Database['public']['Tables']['books']['Row']
export type BookInsert = Database['public']['Tables']['books']['Insert']
export type BookUpdate = Database['public']['Tables']['books']['Update']
export type BookStatus = Database['public']['Enums']['book_status']
```

Do not query `book_metadata` from the client. Use `search-book` instead. The generated `Database` type may still list the table.

Commit generated types in `personal-space-web` after the matching migration has been applied.

## Future domains

Add independent tables as new domains appear:

| Domain | Expected table | Notes |
| --- | --- | --- |
| Books | `books` | Exists |
| Thoughts | `thoughts` | Exists. Short captures. Search with `search_thoughts` |
| Posts | `posts` | Writing / notes |
| Photos | `photos` | Image archive |
| Projects | `projects` | Personal work |

Shared helpers such as `set_updated_at()` may be reused. Domain data must stay in domain tables.

## Intentionally omitted

These are deferred until a real requirement appears:

- `authors`, `publishers`, `editions`
- comments, social features, recommendations
- generic content tables
- storage buckets
- exposing `book_metadata` through the Data API
