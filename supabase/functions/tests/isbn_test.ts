import {
  isbn10To13,
  isbn13To10,
  normalizeIsbn,
} from '../_shared/isbn.ts'

Deno.test('normalizes hyphenated ISBN-13', () => {
  const result = normalizeIsbn('978-0-593-13520-4')
  if (result?.isbn13 !== '9780593135204') {
    throw new Error(`unexpected isbn13: ${result?.isbn13}`)
  }
  if (result.isbn10 !== '0593135202') {
    throw new Error(`unexpected isbn10: ${result.isbn10}`)
  }
})

Deno.test('converts ISBN-10 to ISBN-13', () => {
  const result = normalizeIsbn('0-593-13520-2')
  if (result?.isbn13 !== '9780593135204') {
    throw new Error(`unexpected isbn13: ${result?.isbn13}`)
  }
  if (result.isbn10 !== '0593135202') {
    throw new Error(`unexpected isbn10: ${result.isbn10}`)
  }
})

Deno.test('accepts ISBN-10 check digit X', () => {
  const result = normalizeIsbn('043942089X')
  if (!result) throw new Error('expected a valid ISBN')
  if (result.isbn10 !== '043942089X') {
    throw new Error(`unexpected isbn10: ${result.isbn10}`)
  }
  if (isbn10To13('043942089X') !== result.isbn13) {
    throw new Error('isbn10To13 mismatch')
  }
})

Deno.test('rejects invalid checksums', () => {
  if (normalizeIsbn('9780593135205') !== null) {
    throw new Error('expected invalid ISBN-13 to fail')
  }
  if (normalizeIsbn('0593135203') !== null) {
    throw new Error('expected invalid ISBN-10 to fail')
  }
})

Deno.test('rejects non-book EAN-13 prefixes', () => {
  if (normalizeIsbn('1234567890128') !== null) {
    throw new Error('expected non-978/979 ISBN-13 to fail')
  }
})

Deno.test('round-trips 978 ISBN-13 to ISBN-10', () => {
  const isbn10 = isbn13To10('9780756404741')
  if (isbn10 !== '0756404746') {
    throw new Error(`unexpected isbn10: ${isbn10}`)
  }
  if (isbn10To13(isbn10) !== '9780756404741') {
    throw new Error('round-trip failed')
  }
})
