-- Campus Connect: storage buckets.
-- Paste into Supabase -> SQL Editor -> New query -> Run.
--
-- Both buckets are public-READ (so photos and PDFs open from a plain link)
-- but have NO write policies: nobody can upload or delete from the app
-- directly. Only the "upload" Edge Function (which checks the user's
-- Firebase login and role first) can write. File size and type limits are
-- enforced here as a second layer.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('listing-photos', 'listing-photos', true, 5242880,
     array['image/jpeg', 'image/png', 'image/webp']),
  ('documents', 'documents', true, 20971520,
     array['application/pdf'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;
