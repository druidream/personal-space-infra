import { blankToNull, fetchJson, positiveInt } from '../http.ts'
import type { NormalizedIsbn } from '../isbn.ts'
import type { BookMetadata } from '../types.ts'
import type { BookProvider } from './types.ts'

type OpenLibraryBook = {
  title?: string
  subtitle?: string
  authors?: Array<{ name?: string }>
  publishers?: Array<{ name?: string }>
  publish_date?: string
  number_of_pages?: number
  excerpts?: Array<{ text?: string }>
  subjects?: Array<{ name?: string } | string>
  cover?: { small?: string; medium?: string; large?: string }
}

export function parseOpenLibrary(
  payload: unknown,
  isbn: NormalizedIsbn,
): BookMetadata | null {
  if (!payload || typeof payload !== 'object') return null
  const records = Object.values(payload as Record<string, OpenLibraryBook>)
  const book = records.find((record) => blankToNull(record?.title))
  if (!book?.title) return null

  const cover =
    book.cover?.large ?? book.cover?.medium ?? book.cover?.small ?? null

  return {
    isbn13: isbn.isbn13,
    isbn10: isbn.isbn10,
    title: book.title.trim(),
    subtitle: blankToNull(book.subtitle),
    authors: (book.authors ?? [])
      .map((author) => author.name?.trim())
      .filter((name): name is string => Boolean(name)),
    publisher: blankToNull(book.publishers?.[0]?.name),
    published_date: blankToNull(book.publish_date),
    description: blankToNull(book.excerpts?.[0]?.text),
    page_count: positiveInt(book.number_of_pages),
    language: null,
    cover_url: cover ?? null,
    categories: (book.subjects ?? [])
      .map((subject) => (typeof subject === 'string' ? subject : subject.name))
      .map((name) => name?.trim())
      .filter((name): name is string => Boolean(name))
      .slice(0, 8),
  }
}

export const openLibrary: BookProvider = {
  name: 'open_library',
  async lookup(isbn) {
    const keys = [`ISBN:${isbn.isbn13}`]
    if (isbn.isbn10) keys.push(`ISBN:${isbn.isbn10}`)
    const params = new URLSearchParams({
      bibkeys: keys.join(','),
      format: 'json',
      jscmd: 'data',
    })
    return parseOpenLibrary(
      await fetchJson(`https://openlibrary.org/api/books?${params}`),
      isbn,
    )
  },
}
