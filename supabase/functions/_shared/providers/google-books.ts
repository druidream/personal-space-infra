import { blankToNull, fetchJson, positiveInt, stripHtml } from '../http.ts'
import type { NormalizedIsbn } from '../isbn.ts'
import type { BookMetadata } from '../types.ts'
import type { BookProvider } from './types.ts'

type GoogleBooksResponse = {
  items?: Array<{
    volumeInfo?: {
      title?: string
      subtitle?: string
      authors?: string[]
      publisher?: string
      publishedDate?: string
      description?: string
      pageCount?: number
      language?: string
      categories?: string[]
      imageLinks?: Record<string, string>
      industryIdentifiers?: Array<{ type?: string; identifier?: string }>
    }
  }>
}

const COVER_KEYS = [
  'extraLarge',
  'large',
  'medium',
  'small',
  'thumbnail',
  'smallThumbnail',
] as const

export function parseGoogleBooks(
  payload: unknown,
  isbn: NormalizedIsbn,
): BookMetadata | null {
  if (!payload || typeof payload !== 'object') return null
  const items = (payload as GoogleBooksResponse).items
  const info = items?.[0]?.volumeInfo
  const title = blankToNull(info?.title)
  if (!title) return null

  return {
    isbn13: isbn.isbn13,
    isbn10: isbn.isbn10,
    title,
    subtitle: blankToNull(info?.subtitle),
    authors: (info?.authors ?? []).map((name) => name.trim()).filter(Boolean),
    publisher: blankToNull(info?.publisher),
    published_date: blankToNull(info?.publishedDate),
    description: info?.description ? stripHtml(info.description) : null,
    page_count: positiveInt(info?.pageCount),
    language: blankToNull(info?.language),
    cover_url: pickCover(info?.imageLinks),
    categories: (info?.categories ?? []).map((name) => name.trim()).filter(Boolean),
  }
}

function pickCover(links: Record<string, string> | undefined): string | null {
  if (!links) return null
  for (const key of COVER_KEYS) {
    const url = links[key]
    if (url) return upgradeGoogleCover(url)
  }
  return null
}

function upgradeGoogleCover(url: string): string {
  return url
    .replace(/^http:\/\//, 'https://')
    .replace('zoom=1', 'zoom=2')
    .replace('&edge=curl', '')
}

async function lookupIsbn(isbn: string): Promise<unknown> {
  const params = new URLSearchParams({
    q: `isbn:${isbn}`,
    maxResults: '1',
  })
  const apiKey = Deno.env.get('GOOGLE_BOOKS_API_KEY')
  if (apiKey) params.set('key', apiKey)
  return await fetchJson(
    `https://www.googleapis.com/books/v1/volumes?${params}`,
  )
}

export const googleBooks: BookProvider = {
  name: 'google_books',
  async lookup(isbn) {
    const primary = parseGoogleBooks(await lookupIsbn(isbn.isbn13), isbn)
    if (primary) return primary
    if (isbn.isbn10) {
      return parseGoogleBooks(await lookupIsbn(isbn.isbn10), isbn)
    }
    return null
  },
}
