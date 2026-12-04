import 'jsr:@supabase/functions-js/edge-runtime.d.ts'

import { corsHeaders } from '../_shared/cors.ts'
import { normalizeIsbn } from '../_shared/isbn.ts'
import { lookupBook } from '../_shared/lookup.ts'
import type { ApiErrorBody, SearchBookSuccess } from '../_shared/types.ts'

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  if (req.method !== 'POST') {
    return json(
      {
        error: {
          code: 'method_not_allowed',
          message: 'Use POST with a JSON body.',
        },
      },
      405,
    )
  }

  if (jwtRole(req) !== 'authenticated') {
    return json(
      {
        error: {
          code: 'unauthorized',
          message: 'Sign in to search books.',
        },
      },
      401,
    )
  }

  let body: unknown
  try {
    body = await req.json()
  } catch {
    return json(
      {
        error: {
          code: 'invalid_isbn',
          message: 'Request body must be JSON with an isbn field.',
        },
      },
      400,
    )
  }

  const rawIsbn =
    typeof body === 'object' && body !== null && 'isbn' in body
      ? (body as { isbn: unknown }).isbn
      : undefined

  if (typeof rawIsbn !== 'string' || !rawIsbn.trim()) {
    return json(
      {
        error: {
          code: 'invalid_isbn',
          message: 'Provide a valid ISBN-10 or ISBN-13.',
        },
      },
      400,
    )
  }

  const isbn = normalizeIsbn(rawIsbn)
  if (!isbn) {
    return json(
      {
        error: {
          code: 'invalid_isbn',
          message: 'Provide a valid ISBN-10 or ISBN-13.',
        },
      },
      400,
    )
  }

  try {
    const result = await lookupBook(isbn)
    if (result.status === 'found') {
      return json({ book: result.book }, 200)
    }
    if (result.status === 'not_found') {
      return json(
        {
          error: {
            code: 'not_found',
            message: 'No book found for this ISBN.',
          },
        },
        404,
      )
    }
    return json(
      {
        error: {
          code: 'lookup_failed',
          message: 'Book lookup is temporarily unavailable.',
        },
      },
      502,
    )
  } catch (error) {
    console.error(error)
    return json(
      {
        error: {
          code: 'lookup_failed',
          message: 'Book lookup is temporarily unavailable.',
        },
      },
      502,
    )
  }
})

function json(
  payload: SearchBookSuccess | ApiErrorBody,
  status: number,
): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
}

function jwtRole(req: Request): string | null {
  const header = req.headers.get('Authorization')
  if (!header?.toLowerCase().startsWith('bearer ')) return null
  const token = header.slice(7).trim()
  const parts = token.split('.')
  if (parts.length < 2) return null
  try {
    let base64 = parts[1].replaceAll('-', '+').replaceAll('_', '/')
    const pad = base64.length % 4
    if (pad) base64 += '='.repeat(4 - pad)
    const payload = JSON.parse(atob(base64)) as { role?: unknown }
    return typeof payload.role === 'string' ? payload.role : null
  } catch {
    return null
  }
}
