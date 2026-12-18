# Legacy ISBN lookup

This is the retained Books compatibility API, not a dependency of the Nocturne Thought experience. The Books frontend does not call external book providers directly. `personal-space-web` sends an ISBN to the `search-book` Edge Function. The function normalizes the ISBN, checks a private cache, queries providers with fallback, and returns one internal book shape.

```text
personal-space-web
        |
        |  POST /functions/v1/search-book
        |  { "isbn": "978-0-593-13520-4" }
        v
search-book (Edge Function)
        |
        |  cache miss / stale
        v
Google Books  -->  Open Library  -->  openBD
        |
        v
Normalized BookMetadata
```

Japanese ISBNs (`9784…`) try openBD first. Other ISBNs try Google Books first. Provider names never appear in the response.

## Frontend contract

Function name: `search-book`

The caller needs a valid authenticated user JWT. The [function configuration](../supabase/config.toml) enables gateway JWT verification; the handler also checks the authenticated role. The handler does not check the Nocturne owner binding.

### Request

```ts
const { data, error } = await supabase.functions.invoke('search-book', {
  body: { isbn: rawIsbn },
})
```

`isbn` may include hyphens or spaces. ISBN-10 and ISBN-13 are both accepted.

### Success (HTTP 200)

```json
{
  "book": {
    "isbn13": "9780593135204",
    "isbn10": "0593135202",
    "title": "Project Hail Mary",
    "subtitle": null,
    "authors": ["Andy Weir"],
    "publisher": "Ballantine Books",
    "published_date": "2021-05-04",
    "description": "A lone astronaut...",
    "page_count": 496,
    "language": "en",
    "cover_url": "https://...",
    "categories": ["Fiction"]
  }
}
```

`published_date` is a string. Granularity varies (`2021`, `2021-05`, or `2021-05-04`).

When inserting into `books`, a typical mapping is:

| `books` column | Search result |
| --- | --- |
| `title` | `book.title` |
| `author` | `book.authors.join(', ')` |
| `isbn` | `book.isbn13` |
| `cover_url` | `book.cover_url` |

### Errors

`supabase.functions.invoke` puts non-2xx responses on `error`. Read the body with `await error.context.json()`.

| HTTP | `error.code` | When |
| --- | --- | --- |
| 400 | `invalid_isbn` | Missing, malformed, or checksum-invalid ISBN |
| 401 | `unauthorized` | No signed-in user |
| 404 | `not_found` | No provider had this book |
| 405 | `method_not_allowed` | Not POST |
| 502 | `lookup_failed` | Every provider failed |

```json
{
  "error": {
    "code": "not_found",
    "message": "No book found for this ISBN."
  }
}
```

Do not query `book_metadata` from the client. It is an internal cache.

## Environment variables

Create `supabase/functions/.env` from the example file:

```bash
cp supabase/functions/.env.example supabase/functions/.env
```

| Variable | Required | Purpose |
| --- | --- | --- |
| `GOOGLE_BOOKS_API_KEY` | no | Raises Google Books quota. Lookups work without it. |

Do not prefix custom secrets with `SUPABASE_`. That prefix is reserved.

`SUPABASE_URL` and the service-role key are injected by the Edge runtime. The function uses them only to read and write `book_metadata`.

Production secrets are managed separately under the
[hosted change procedure](OPERATIONS.md#hosted-changes-and-releases).

## Local testing

Start the isolated stack using the [local setup](OPERATIONS.md#local-development).

Run unit tests (no Docker required beyond Deno):

```bash
deno test supabase/functions/tests
```

Serve the function (hot reload). `.env` at `supabase/functions/.env` is loaded automatically by `supabase start`; `functions serve` can also take an env file:

```bash
supabase functions serve search-book --env-file supabase/functions/.env
```

This endpoint (not the public Thought feed) requires authentication. Create a disposable local user, then use that user to obtain an access token:

```bash
# supabase status prints the local anon key and API URL.
curl -s http://127.0.0.1:54321/auth/v1/token?grant_type=password \
  -H "apikey: $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"email":"you@example.com","password":"your-password"}'
```

Call the function with that access token:

```bash
curl -s http://127.0.0.1:54321/functions/v1/search-book \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"isbn":"978-0-593-13520-4"}'
```

The local anon JWT is not enough. The function requires `role=authenticated`.

## Hosted operation

Use the [hosted changes procedure](OPERATIONS.md#hosted-changes-and-releases).
Verify the metadata cache migration and the intended project's JWT
verification setting before deploying or updating this function. Never put
provider or runtime credentials into the Web application.

## Cache

`public.book_metadata` stores the last successful lookup per ISBN-13.

- Separate from `books` (personal reading state)
- RLS enabled, no policies, `anon` / `authenticated` revoked
- Written with the service role from the Edge Function
- Fresh for 30 days; a stale row is returned if every provider fails

## Adding a provider

1. Add `supabase/functions/_shared/providers/<name>.ts` that implements `BookProvider`.
2. Map the upstream payload onto `BookMetadata` in a pure `parse*` function.
3. Register it in `providersFor()` in `providers/index.ts`.
4. Cover the parser with a fixture test in `supabase/functions/tests/`.
5. Keep credentials in Edge Function secrets. Never return provider names or raw upstream payloads.
