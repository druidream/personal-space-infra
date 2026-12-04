# personal-space-infra

Backend infrastructure for the personal digital archive.

This repository is the source of truth for:

- Supabase / PostgreSQL schema
- SQL migrations
- Row Level Security policies
- database functions
- Edge Functions
- storage configuration
- infrastructure documentation

It does not contain frontend code, UI components, or application business logic. Those live in the sibling repository `personal-space-web`.

## Relationship with personal-space-web

```text
personal-space-infra                         personal-space-web
(schema, migrations, RLS, Edge Functions) --> (UI, generated types, invoke)
```

1. Schema changes are designed and migrated here.
2. Migrations are applied to the local stack, then to the linked Supabase project.
3. TypeScript types are generated from the applied schema.
4. `personal-space-web` commits those types and consumes the new shape.

Frontend developers should not create tables, policies, or functions in the Supabase Dashboard. If the UI needs a new column or constraint, open a change in this repository first.

## Repository layout

```text
personal-space-infra/
├── supabase/
│   ├── functions/      # Edge Functions and shared backend code
│   ├── migrations/     # ordered SQL migrations
│   ├── seed.sql        # local-only sample data
│   └── config.toml     # local Supabase configuration
├── docs/
│   ├── schema.md       # human-readable schema reference
│   └── isbn-search.md  # ISBN lookup API for the frontend
└── README.md
```

## Prerequisites

- [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started) v2+
- Docker, for the local stack
- [Deno](https://deno.com/) 2, only for Edge Function unit tests

## How migrations work

Every database change is a new file in `supabase/migrations/`.

Filenames are created by the CLI and sort lexicographically:

```text
supabase/migrations/
  20260820032806_initial_books.sql
  20260901120000_add_reading_logs.sql
```

Rules:

- Never change a migration that has already been applied.
- Never rely on manual Dashboard edits. Anything done there will drift from this repository.
- Prefer additive changes: new columns, tables, indexes, and policies.
- Destructive changes (drop column, rename, tighten a constraint) get their own migration and a note in `docs/schema.md`.

Create a migration:

```bash
supabase migration new add_reading_logs
```

Then edit the generated SQL file.

## Local development

Start the local stack:

```bash
supabase start
```

Replay all migrations and load `supabase/seed.sql`:

```bash
supabase db reset
```

`seed.sql` runs only on local reset. It is not applied by `supabase db push`.

Stop the stack:

```bash
supabase stop
```

## Apply migrations to a remote project

Link once:

```bash
supabase link --project-ref <project-id>
```

Preview and apply pending migrations:

```bash
supabase db push
```

Confirm the remote history:

```bash
supabase migration list
```

## Database naming conventions

| Kind | Convention | Example |
| --- | --- | --- |
| Tables | plural, `snake_case` | `books`, `posts`, `photos` |
| Columns | `snake_case` | `cover_url`, `started_at` |
| Primary keys | `id uuid` | `id uuid primary key default gen_random_uuid()` |
| Timestamps | `timestamptz`, `*_at` | `created_at`, `updated_at` |
| Enums | singular `{entity}_{attribute}` | `book_status` |
| Indexes | `{table}_{columns}_idx` | `books_status_idx` |
| Triggers | `{table}_{purpose}` | `books_set_updated_at` |
| Functions | verb, `snake_case` | `set_updated_at` |
| RLS policies | descriptive sentence | `Authenticated users can select books` |
| Migrations | `{timestamp}_{description}.sql` | `20260820032806_initial_books.sql` |

Domain tables stay independent. Do not introduce a generic `contents(type, data)` table.

## Current schema

The first domain is **books**. See [docs/schema.md](docs/schema.md) for columns, constraints, RLS, and TypeScript usage.

ISBN lookup is an Edge Function, not a table the frontend queries. See [docs/isbn-search.md](docs/isbn-search.md) for the API contract, secrets, local testing, and deploy steps.

Intentionally omitted for now: authors, publishers, editions, comments, social features, and recommendations.

## Generating TypeScript types

Run these commands after the target database has the latest migrations.

Local:

```bash
supabase gen types typescript --local > ../personal-space-web/app/types/database.types.ts
```

Linked remote:

```bash
supabase gen types typescript --linked > ../personal-space-web/app/types/database.types.ts
```

Project ref:

```bash
supabase gen types typescript --project-id <project-id> > ../personal-space-web/app/types/database.types.ts
```

Frontend workflow after a schema change:

1. Land and apply the migration in this repository.
2. Generate types into `personal-space-web`.
3. Update queries and UI against the new types.
4. Do not edit the generated `database.ts` by hand.

## Storage

This repository will own Storage buckets and policies when they exist.

`books.cover_url` is currently a text URL. When file uploads are needed, add a domain-specific bucket (for example `book-covers`) in a new migration rather than a catch-all media bucket.

## Edge Functions

Functions live in `supabase/functions/`. Shared code goes in `supabase/functions/_shared/`.

Serve one function:

```bash
supabase functions serve search-book --env-file supabase/functions/.env
```

Deploy:

```bash
supabase functions deploy search-book
```

ISBN search is documented in [docs/isbn-search.md](docs/isbn-search.md).

## Future expansion

Expected domains, each as its own table:

- `books`
- `posts`
- `photos`
- `projects`

Shared helpers such as `set_updated_at()` may be reused. Domain data must not be mixed.
