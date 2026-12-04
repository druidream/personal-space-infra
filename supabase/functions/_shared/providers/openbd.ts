import { blankToNull, fetchJson } from '../http.ts'
import type { NormalizedIsbn } from '../isbn.ts'
import type { BookMetadata } from '../types.ts'
import type { BookProvider } from './types.ts'

type OpenBdRecord = {
  summary?: {
    isbn?: string
    title?: string
    publisher?: string
    pubdate?: string
    cover?: string
    author?: string
  }
  onix?: {
    CollateralDetail?: {
      TextContent?: Array<{
        TextType?: string
        Text?: string
      }>
    }
  }
}

export function parseOpenBd(
  payload: unknown,
  isbn: NormalizedIsbn,
): BookMetadata | null {
  if (!Array.isArray(payload)) return null
  const record = payload[0] as OpenBdRecord | null
  const title = blankToNull(record?.summary?.title)
  if (!title) return null

  const texts = record?.onix?.CollateralDetail?.TextContent ?? []
  const description =
    texts.find((entry) => entry.TextType === '03')?.Text ??
    texts.find((entry) => entry.Text)?.Text

  return {
    isbn13: isbn.isbn13,
    isbn10: isbn.isbn10,
    title,
    subtitle: null,
    authors: (record?.summary?.author ?? '')
      .split('//')
      .map((name) => name.trim())
      .filter(Boolean),
    publisher: blankToNull(record?.summary?.publisher),
    published_date: formatOpenBdDate(record?.summary?.pubdate),
    description: blankToNull(description),
    page_count: null,
    language: 'ja',
    cover_url: blankToNull(record?.summary?.cover),
    categories: [],
  }
}

function formatOpenBdDate(raw: string | undefined): string | null {
  if (!raw) return null
  const digits = raw.replace(/\D/g, '')
  if (digits.length === 8) {
    return `${digits.slice(0, 4)}-${digits.slice(4, 6)}-${digits.slice(6, 8)}`
  }
  if (digits.length === 6) return `${digits.slice(0, 4)}-${digits.slice(4, 6)}`
  if (digits.length === 4) return digits
  return blankToNull(raw)
}

export const openBd: BookProvider = {
  name: 'openbd',
  async lookup(isbn) {
    return parseOpenBd(
      await fetchJson(
        `https://api.openbd.jp/v1/get?isbn=${encodeURIComponent(isbn.isbn13)}`,
      ),
      isbn,
    )
  },
}
