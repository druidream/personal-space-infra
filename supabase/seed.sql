-- Local development seed only.
-- Applied by `supabase db reset`. Not applied by `supabase db push`.

insert into public.books (title, author, isbn, status, rating, notes, started_at, finished_at)
values
  (
    'The Name of the Wind',
    'Patrick Rothfuss',
    '9780756404741',
    'finished',
    5,
    'First read. Come back for a reread before book three.',
    '2024-01-10',
    '2024-02-02'
  ),
  (
    'Project Hail Mary',
    'Andy Weir',
    '9780593135204',
    'reading',
    null,
    'Halfway through. Notes on the science as I go.',
    '2026-08-01',
    null
  ),
  (
    'The Left Hand of Darkness',
    'Ursula K. Le Guin',
    '9780441478125',
    'want_to_read',
    null,
    null,
    null,
    null
  );
