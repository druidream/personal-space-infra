import { parseGoogleBooks } from '../_shared/providers/google-books.ts'
import { parseOpenBd } from '../_shared/providers/openbd.ts'
import { parseOpenLibrary } from '../_shared/providers/open-library.ts'
import { providersFor } from '../_shared/providers/index.ts'
import { isFresh } from '../_shared/freshness.ts'
import { stripHtml } from '../_shared/http.ts'

const hailMary = {
  isbn13: '9780593135204',
  isbn10: '0593135202',
}

Deno.test('parses Google Books volume payload', () => {
  const book = parseGoogleBooks(
    {
      items: [
        {
          volumeInfo: {
            title: 'Project Hail Mary',
            authors: ['Andy Weir'],
            publisher: 'Ballantine Books',
            publishedDate: '2021-05-04',
            description: '<p>A lone astronaut.</p>',
            pageCount: 496,
            language: 'en',
            categories: ['Fiction'],
            imageLinks: {
              thumbnail:
                'http://books.google.com/books/content?id=abc&zoom=1&edge=curl',
            },
          },
        },
      ],
    },
    hailMary,
  )

  if (book?.title !== 'Project Hail Mary') {
    throw new Error(`unexpected title: ${book?.title}`)
  }
  if (book.isbn13 !== hailMary.isbn13) {
    throw new Error('cache key must stay on the requested ISBN-13')
  }
  if (book.description !== 'A lone astronaut.') {
    throw new Error(`unexpected description: ${book.description}`)
  }
  if (!book.cover_url?.startsWith('https://')) {
    throw new Error('cover URL should be upgraded to https')
  }
  if (book.cover_url?.includes('zoom=1') || book.cover_url?.includes('edge=curl')) {
    throw new Error('cover URL should drop curl edge and use zoom=2')
  }
})

Deno.test('parses Open Library payload', () => {
  const book = parseOpenLibrary(
    {
      'ISBN:9780593135204': {
        title: 'Project Hail Mary',
        authors: [{ name: 'Andy Weir' }],
        publishers: [{ name: 'Ballantine Books' }],
        publish_date: 'May 4, 2021',
        number_of_pages: 496,
        cover: { large: 'https://covers.openlibrary.org/b/id/1-L.jpg' },
      },
    },
    hailMary,
  )

  if (book?.authors[0] !== 'Andy Weir') {
    throw new Error(`unexpected authors: ${book?.authors}`)
  }
})

Deno.test('parses openBD Japanese payload', () => {
  const isbn = { isbn13: '9784101010014', isbn10: '4101010013' }
  const book = parseOpenBd(
    [
      {
        summary: {
          isbn: '9784101010014',
          title: 'ノルウェイの森',
          author: '村上春樹',
          publisher: '講談社',
          pubdate: '20040915',
          cover: 'https://cover.openbd.jp/9784101010014.jpg',
        },
        onix: {
          CollateralDetail: {
            TextContent: [{ TextType: '03', Text: 'A novel.' }],
          },
        },
      },
    ],
    isbn,
  )

  if (book?.title !== 'ノルウェイの森') {
    throw new Error(`unexpected title: ${book?.title}`)
  }
  if (book.published_date !== '2004-09-15') {
    throw new Error(`unexpected date: ${book.published_date}`)
  }
  if (book.language !== 'ja') {
    throw new Error(`unexpected language: ${book.language}`)
  }
})

Deno.test('ignores zero page counts', () => {
  const book = parseGoogleBooks(
    {
      items: [
        {
          volumeInfo: {
            title: 'Untitled',
            pageCount: 0,
          },
        },
      ],
    },
    hailMary,
  )
  if (book?.page_count !== null) {
    throw new Error('page_count 0 must become null')
  }
})

Deno.test('treats empty provider payloads as misses', () => {
  if (parseGoogleBooks({ totalItems: 0 }, hailMary) !== null) {
    throw new Error('Google miss should be null')
  }
  if (parseOpenLibrary({}, hailMary) !== null) {
    throw new Error('Open Library miss should be null')
  }
  if (parseOpenBd([null], hailMary) !== null) {
    throw new Error('openBD miss should be null')
  }
})

Deno.test('prefers openBD first for Japanese ISBNs', () => {
  const japanese = providersFor('9784101010014').map((provider) => provider.name)
  const english = providersFor('9780593135204').map((provider) => provider.name)
  if (japanese[0] !== 'openbd') {
    throw new Error(`unexpected Japanese order: ${japanese}`)
  }
  if (english[0] !== 'google_books') {
    throw new Error(`unexpected English order: ${english}`)
  }
})

Deno.test('cache freshness window', () => {
  const now = Date.parse('2026-08-20T00:00:00Z')
  if (!isFresh('2026-08-10T00:00:00Z', now)) {
    throw new Error('10-day-old cache should still be fresh')
  }
  if (isFresh('2026-06-01T00:00:00Z', now)) {
    throw new Error('stale cache should not be fresh')
  }
})

Deno.test('strips simple HTML from descriptions', () => {
  if (stripHtml('<p>Hello&nbsp;world</p>') !== 'Hello world') {
    throw new Error('HTML was not stripped')
  }
})
