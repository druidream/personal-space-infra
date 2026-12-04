import type { NormalizedIsbn } from '../isbn.ts'
import type { BookMetadata } from '../types.ts'

export type BookProvider = {
  name: string
  lookup(isbn: NormalizedIsbn): Promise<BookMetadata | null>
}
