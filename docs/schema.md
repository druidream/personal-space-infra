# Space database schema and access model

## Migration coverage

The nine SQL files under [supabase/migrations](../supabase/migrations/) recreate the Nocturne database schema, including the legacy tables and the Nocturne RPCs. The final three migrations match the SQL recorded in the production migration ledger.

| Migration | Role |
| --- | --- |
| `20261218000000_thought_publication` | Owner binding, logical record time, expression identity and publication. |
| `20261218010000_core_thoughts` | Scoped, paginated feed and search; guarded Thought deletion. |
| `20261218020000_auxiliary_thoughts` | Owner-only auxiliary reads, connections and linked writing. |

The production cutover bound the owner separately. A clean environment needs an explicit owner binding to its own Auth user before owner features work. Neither dataset nor hosted configuration is copied by replaying the tracked SQL. Do not replay already applied migrations against production.

## Data model

| Object | Responsibilities |
| --- | --- |
| `public.thoughts` | Original text in `body` and additional expressions in `versions` JSONB. Nocturne adds editable `recorded_at` separately from actual `created_at`. |
| `public.thought_links` | Undirected connections between existing thoughts. The tracked schema canonicalizes endpoints and prevents self-links and duplicate pairs. |
| `space_private.owner_account` | Production singleton binding to the owner Auth UID. |
| `space_private.expression` | Production identity, revision and visibility for each current expression. It does not duplicate text. New or recreated expressions are private by default. |
| `space_private.epoch` | Production revisions used to detect a stale feed cursor. |
| `public.books` | Retained personal library data. Not part of the public Thought feed. |
| `public.book_metadata` | Backend lookup cache, separate from personal library data. |

## API and authorization

- The earlier migrations grant business-table operations via RLS to `authenticated`. The Nocturne migrations add restrictive owner policies to `thoughts`, `thought_links` and `books`. Anonymous users cannot directly read those tables. The `space_private` schema is not available to browser roles.
- In production, [the Web adapter](https://github.com/druidream/personal-space-web/blob/main/app/publication/repository.ts) uses `space_core_feed`. Public search matches only visible expressions and returns only the authorized expressions for each result. All scope and management reads require the owner; Public management fields are only for already-public expressions. Standard public reads do not return expression edit identities, private links or deletion tokens.
- The feed orders by `recorded_at` and ID. The cursor also carries the scope revision so the client can restart after relevant changes rather than continue on stale order. Owner mutations verify the owner and use revision or version checks where applicable.
- Publication and withdrawal apply to a specific expression. Legacy JSONB writes remain compatible with the expression ledger; deleting and re-adding a language does not automatically recover its former public authorization.
- The retained [ISBN function](isbn-search.md) has its own authenticated-role check. It is not a Nocturne owner RPC. Its service-role cache credential must remain in the Edge runtime; direct browser access to `book_metadata` is revoked.

See [Operations](OPERATIONS.md) for local setup and hosted-change safeguards.
