# Space Infrastructure

Supabase and PostgreSQL infrastructure for the Space Nocturne writing archive.

## Responsibilities

This repository tracks the database schema, SQL migrations, row-level security (RLS) policies, database functions and Edge Functions. [Space Web](https://github.com/druidream/personal-space-web) owns the browser application and its GitHub Pages release workflow.

## Architecture and security

Nocturne uses a scoped database API. Guests read and search published expressions through an explicit public projection; the owner manages the private archive. RLS and database functions enforce the access boundary. An authenticated session alone does not grant owner access. The retained Books integration uses a separate `search-book` Edge Function and a backend-only metadata cache.

**Migration coverage:** the nine tracked migrations recreate the Nocturne database schema and RPCs. A clean install does not copy production data, Auth users, owner binding or hosted settings. See the [schema and security notes](docs/schema.md) before configuring a local backend.

## Local development

The configuration targets PostgreSQL 17 and a Docker-based Supabase stack. See the [local setup](docs/OPERATIONS.md#local-development) for the CLI compatibility note and safe reset commands. Use disposable local data.

## Documentation

- [Schema, migration coverage and access rules](docs/schema.md)
- [Local setup and infrastructure operations](docs/OPERATIONS.md)
- [Legacy ISBN lookup API](docs/isbn-search.md)
