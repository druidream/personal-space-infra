import { createServiceClient, readCache, writeCache } from './cache.ts'
import { isFresh } from './freshness.ts'
import { providersFor } from './providers/index.ts'
import type { NormalizedIsbn } from './isbn.ts'
import type { BookMetadata } from './types.ts'

export type LookupResult =
  | { status: 'found'; book: BookMetadata }
  | { status: 'not_found' }
  | { status: 'unavailable' }

export async function lookupBook(isbn: NormalizedIsbn): Promise<LookupResult> {
  const client = createServiceClient()
  const cached = client ? await readCache(client, isbn.isbn13) : null
  if (cached && isFresh(cached.fetched_at)) {
    const { fetched_at: _fetchedAt, ...book } = cached
    return { status: 'found', book }
  }

  let sawSuccess = false
  let sawFailure = false

  for (const provider of providersFor(isbn.isbn13)) {
    try {
      const book = await provider.lookup(isbn)
      sawSuccess = true
      if (book?.title) {
        if (client) await writeCache(client, book)
        return { status: 'found', book }
      }
    } catch (error) {
      sawFailure = true
      console.error(`Provider ${provider.name} failed`, error)
    }
  }

  if (cached) {
    const { fetched_at: _fetchedAt, ...book } = cached
    return { status: 'found', book }
  }

  if (sawSuccess) return { status: 'not_found' }
  if (sawFailure) return { status: 'unavailable' }
  return { status: 'not_found' }
}
