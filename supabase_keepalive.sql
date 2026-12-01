-- Campus Connect: keep-alive table.
-- Paste into Supabase -> SQL Editor -> New query -> Run.
--
-- Supabase pauses free projects that show low activity over 7 days. An outside
-- scheduler will read this one row a few times a day, which counts as real
-- database activity. The table holds nothing private, and the public key can
-- only READ it (no insert, update or delete).

create table if not exists public.keepalive (
  id   int  primary key,
  note text not null default 'ok'
);

insert into public.keepalive (id) values (1) on conflict (id) do nothing;

alter table public.keepalive enable row level security;

drop policy if exists "keepalive is readable" on public.keepalive;
create policy "keepalive is readable" on public.keepalive
  for select to anon using (true);

grant select on public.keepalive to anon;
