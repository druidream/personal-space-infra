-- Table GRANT is a separate layer from RLS.
-- Without it, PostgREST returns 42501 / 403 before any policy is evaluated.
-- The books archive is login-only, so grant the authenticated role only.

grant select, insert, update, delete
  on table public.books
  to authenticated;

grant usage
  on type public.book_status
  to authenticated;
