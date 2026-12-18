# Infrastructure operations

## Local development

Install Docker and a [Supabase CLI](https://supabase.com/docs/guides/local-development) compatible with [this checkout's configuration](../supabase/config.toml). Check the project ID and local ports before starting, particularly if other stacks are running.

The checked-in configuration still uses `[inbucket]`. CLI 3.6.0 rejected that section during release verification; the disposable verification stack used `[local_smtp]` instead. Do not assume this checkout starts unchanged on that CLI. Use a compatible CLI/configuration in an isolated checkout. This note is not an instruction to change hosted settings.

From the repository root, on a disposable **local** stack:

```sh
supabase start
supabase status
```

To discard local database changes and replay the tracked migrations and [seed](../supabase/seed.sql), run `supabase db reset --local`. This recreates the tracked Nocturne schema; see [migration coverage](schema.md#migration-coverage) for owner binding and hosted settings. Use `supabase stop` when finished, from the same checkout.

The [Edge Function tests](../supabase/functions/tests/) are separate from database tests:

```sh
deno test supabase/functions/tests
```

See the [ISBN lookup API](isbn-search.md) for optional function secrets and its local contract. It is not required for the Nocturne Thought timeline.

## Migration hygiene

- Add a migration for each schema change. Do not edit an already applied migration or use Dashboard-only changes as a substitute for tracked SQL.
- On a disposable compatible backend, verify clean install, upgrade from the intended baseline, RLS and RPC behavior with anonymous, actual owner, and authenticated non-owner sessions. Test through the Data API as well as SQL.
- Generate types from the intended schema only. For local generation, `supabase gen types typescript --local` writes to stdout; review a temporary output before replacing the [Web type file](https://github.com/druidream/personal-space-web/blob/main/app/types/database.types.ts). Verify frontend RPC contracts separately.
- If the target ledger differs from the repository, reconcile the exact reviewed migration sources and ledger first. Do not use an automatic push or reset to repair drift.

## Hosted changes and releases

Remote migrations, configuration or secret changes, and Edge Function deployments require separate explicit approval after local verification. Confirm the intended project, exact ledger, and recovery plan. Treat production schema changes and frontend deployment as distinct steps: use backward-compatible migrations and verify the real hosted gateway before releasing code that depends on them.

The [Web deployment guide](https://github.com/druidream/personal-space-web/blob/main/docs/DEPLOYMENT.md) owns GitHub Pages and the Dot v3 Probe/Publish protocol. Infra has no equivalent workflow in this repository. A Web release does not apply SQL, change Supabase settings, or deploy Edge Functions.
