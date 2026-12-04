import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2'
import type { BookMetadata } from './types.ts'

export type CachedBook = BookMetadata & {
  fetched_at: string
}

export function createServiceClient(): SupabaseClient | null {
  const url = Deno.env.get('SUPABASE_URL')
  const key = serviceRoleKey()
  if (!url || !key) return null
  return createClient(url, key)
}

function serviceRoleKey(): string | undefined {
  const json = Deno.env.get('SUPABASE_SECRET_KEYS')
  if (json) {
    try {
      const keys = JSON.parse(json) as Record<string, string>
      if (keys.default) return keys.default
    } catch {
      // Fall back to the legacy service role secret.
    }
  }
  return Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
}

export async function readCache(
  client: SupabaseClient,
  isbn13: string,
): Promise<CachedBook | null> {
  const { data, error } = await client
    .from('book_metadata')
    .select(
      'isbn13, isbn10, title, subtitle, authors, publisher, published_date, description, page_count, language, cover_url, categories, fetched_at',
    )
    .eq('isbn13', isbn13)
    .maybeSingle()

  if (error) {
    console.error('book_metadata read failed', error.message)
    return null
  }
  if (!data?.title) return null
  return data as CachedBook
}

export async function writeCache(
  client: SupabaseClient,
  book: BookMetadata,
): Promise<void> {
  const { error } = await client.from('book_metadata').upsert(
    {
      ...book,
      fetched_at: new Date().toISOString(),
    },
    { onConflict: 'isbn13' },
  )

  if (error) {
    console.error('book_metadata write failed', error.message)
  }
}
