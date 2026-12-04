export type NormalizedIsbn = {
  isbn13: string
  isbn10: string | null
}

const ISBN10_RE = /^[0-9]{9}[0-9X]$/
const ISBN13_RE = /^[0-9]{13}$/

export function normalizeIsbn(input: string): NormalizedIsbn | null {
  const compact = input.replace(/[-–—\s]/g, '').toUpperCase()

  if (ISBN10_RE.test(compact)) {
    if (!isValidIsbn10(compact)) return null
    return { isbn13: isbn10To13(compact), isbn10: compact }
  }

  if (ISBN13_RE.test(compact)) {
    if (!isValidIsbn13(compact)) return null
    if (!compact.startsWith('978') && !compact.startsWith('979')) return null
    return {
      isbn13: compact,
      isbn10: compact.startsWith('978') ? isbn13To10(compact) : null,
    }
  }

  return null
}

export function isValidIsbn10(isbn: string): boolean {
  if (!ISBN10_RE.test(isbn)) return false
  let sum = 0
  for (let i = 0; i < 10; i++) {
    const char = isbn[i]
    const value = char === 'X' ? 10 : Number(char)
    if (char === 'X' && i !== 9) return false
    sum += value * (10 - i)
  }
  return sum % 11 === 0
}

export function isValidIsbn13(isbn: string): boolean {
  if (!ISBN13_RE.test(isbn)) return false
  let sum = 0
  for (let i = 0; i < 13; i++) {
    sum += Number(isbn[i]) * (i % 2 === 0 ? 1 : 3)
  }
  return sum % 10 === 0
}

export function isbn10To13(isbn10: string): string {
  const body = `978${isbn10.slice(0, 9)}`
  return `${body}${isbn13CheckDigit(body)}`
}

export function isbn13To10(isbn13: string): string | null {
  if (!isbn13.startsWith('978')) return null
  const body = isbn13.slice(3, 12)
  return `${body}${isbn10CheckDigit(body)}`
}

function isbn13CheckDigit(body12: string): string {
  let sum = 0
  for (let i = 0; i < 12; i++) {
    sum += Number(body12[i]) * (i % 2 === 0 ? 1 : 3)
  }
  return String((10 - (sum % 10)) % 10)
}

function isbn10CheckDigit(body9: string): string {
  let sum = 0
  for (let i = 0; i < 9; i++) {
    sum += Number(body9[i]) * (10 - i)
  }
  const digit = (11 - (sum % 11)) % 11
  return digit === 10 ? 'X' : String(digit)
}
