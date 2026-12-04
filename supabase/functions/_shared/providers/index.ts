import { googleBooks } from './google-books.ts'
import { openBd } from './openbd.ts'
import { openLibrary } from './open-library.ts'
import type { BookProvider } from './types.ts'

export type { BookProvider } from './types.ts'

export function providersFor(isbn13: string): BookProvider[] {
  // Japanese ISBNs are covered more reliably by openBD.
  if (isbn13.startsWith('9784')) {
    return [openBd, googleBooks, openLibrary]
  }
  return [googleBooks, openLibrary, openBd]
}
