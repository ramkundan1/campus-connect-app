-- Campus AI: daily question counters. Paste into Supabase -> SQL Editor -> Run.
--
-- The server function counts each question here so nobody (and nothing, if a
-- key leaks) can run up the AI provider's limits. Only the server's key can
-- use it: no policies are created, and the function is not callable by
-- the app's public keys.

create table if not exists public.chat_usage (
  key  text not null,     -- a person's Firebase user id, or '__all__' for everyone together
  day  date not null,
  used int  not null default 0,
  primary key (key, day)
);

alter table public.chat_usage enable row level security;   -- no policies = closed to the public keys

create or replace function public.bump_chat_usage(p_key text, p_day date)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  total int;
begin
  insert into public.chat_usage as u (key, day, used)
  values (p_key, p_day, 1)
  on conflict (key, day) do update set used = u.used + 1
  returning u.used into total;
  return total;
end;
$$;

revoke all on function public.bump_chat_usage(text, date) from public, anon, authenticated;
grant execute on function public.bump_chat_usage(text, date) to service_role;
