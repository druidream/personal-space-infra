export type BookMetadata = {
  isbn13: string
  isbn10: string | null
  title: string
  subtitle: string | null
  authors: string[]
  publisher: string | null
  published_date: string | null
  description: string | null
  page_count: number | null
  language: string | null
  cover_url: string | null
  categories: string[]
}

export type ApiErrorCode =
  | 'invalid_isbn'
  | 'method_not_allowed'
  | 'unauthorized'
  | 'not_found'
  | 'lookup_failed'

export type ApiErrorBody = {
  error: {
    code: ApiErrorCode
    message: string
  }
}

export type SearchBookSuccess = {
  book: BookMetadata
}
