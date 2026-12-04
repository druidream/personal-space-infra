export const CACHE_TTL_MS = 1000 * 60 * 60 * 24 * 30

export function isFresh(fetchedAt: string, now = Date.now()): boolean {
  const fetched = Date.parse(fetchedAt)
  if (Number.isNaN(fetched)) return false
  return now - fetched < CACHE_TTL_MS
}
