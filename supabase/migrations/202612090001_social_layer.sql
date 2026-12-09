-- Xadrez Africa social layer
-- Apply this migration in Supabase SQL Editor for project reqmzwtktbvysihascrz.
create extension if not exists pgcrypto;

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1200),
  created_at timestamptz not null default now()
);
create index if not exists posts_created_at_idx on public.posts(created_at desc);

create table if not exists public.post_likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(post_id,user_id)
);

create table if not exists public.post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists post_comments_post_created_idx on public.post_comments(post_id,created_at);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  constraint messages_no_self_message check(sender_id <> recipient_id)
);
create index if not exists messages_sender_created_idx on public.messages(sender_id,created_at desc);
create index if not exists messages_recipient_created_idx on public.messages(recipient_id,created_at desc);

create table if not exists public.challenges (
  id uuid primary key default gen_random_uuid(),
  challenger_id uuid not null references auth.users(id) on delete cascade,
  challenged_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check(status in ('pending','accepted','declined','cancelled','completed')),
  time_control text not null default '5+0',
  created_at timestamptz not null default now(),
  constraint challenges_no_self check(challenger_id <> challenged_id)
);

create table if not exists public.tournaments (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  format text,
  prize text,
  starts_at timestamptz,
  status text not null default 'published' check(status in ('draft','published','completed','cancelled')),
  created_at timestamptz not null default now()
);
create table if not exists public.tournament_entries (
  tournament_id uuid not null references public.tournaments(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(tournament_id,user_id)
);

alter table public.posts enable row level security;
alter table public.post_likes enable row level security;
alter table public.post_comments enable row level security;
alter table public.messages enable row level security;
alter table public.challenges enable row level security;
alter table public.tournaments enable row level security;
alter table public.tournament_entries enable row level security;

drop policy if exists "posts public read" on public.posts;
create policy "posts public read" on public.posts for select to anon, authenticated using (true);
drop policy if exists "posts author insert" on public.posts;
create policy "posts author insert" on public.posts for insert to authenticated with check ((select auth.uid()) = author_id);
drop policy if exists "posts author update" on public.posts;
create policy "posts author update" on public.posts for update to authenticated using ((select auth.uid()) = author_id) with check ((select auth.uid()) = author_id);
drop policy if exists "posts author delete" on public.posts;
create policy "posts author delete" on public.posts for delete to authenticated using ((select auth.uid()) = author_id);

drop policy if exists "likes public read" on public.post_likes;
create policy "likes public read" on public.post_likes for select to anon, authenticated using (true);
drop policy if exists "likes own insert" on public.post_likes;
create policy "likes own insert" on public.post_likes for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "likes own delete" on public.post_likes;
create policy "likes own delete" on public.post_likes for delete to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "comments public read" on public.post_comments;
create policy "comments public read" on public.post_comments for select to anon, authenticated using (true);
drop policy if exists "comments own insert" on public.post_comments;
create policy "comments own insert" on public.post_comments for insert to authenticated with check ((select auth.uid()) = author_id);
drop policy if exists "comments own delete" on public.post_comments;
create policy "comments own delete" on public.post_comments for delete to authenticated using ((select auth.uid()) = author_id);

drop policy if exists "messages participants read" on public.messages;
create policy "messages participants read" on public.messages for select to authenticated using ((select auth.uid()) = sender_id or (select auth.uid()) = recipient_id);
drop policy if exists "messages sender insert" on public.messages;
create policy "messages sender insert" on public.messages for insert to authenticated with check ((select auth.uid()) = sender_id);
drop policy if exists "messages sender delete" on public.messages;
create policy "messages sender delete" on public.messages for delete to authenticated using ((select auth.uid()) = sender_id);

drop policy if exists "challenges participants read" on public.challenges;
create policy "challenges participants read" on public.challenges for select to authenticated using ((select auth.uid()) = challenger_id or (select auth.uid()) = challenged_id);
drop policy if exists "challenge sender insert" on public.challenges;
create policy "challenge sender insert" on public.challenges for insert to authenticated with check ((select auth.uid()) = challenger_id);
drop policy if exists "challenge target update" on public.challenges;
create policy "challenge target update" on public.challenges for update to authenticated using ((select auth.uid()) = challenged_id) with check ((select auth.uid()) = challenged_id);

drop policy if exists "tournaments public read" on public.tournaments;
create policy "tournaments public read" on public.tournaments for select to anon, authenticated using (status = 'published');
drop policy if exists "entries own read" on public.tournament_entries;
create policy "entries own read" on public.tournament_entries for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "entries own insert" on public.tournament_entries;
create policy "entries own insert" on public.tournament_entries for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "entries own delete" on public.tournament_entries;
create policy "entries own delete" on public.tournament_entries for delete to authenticated using ((select auth.uid()) = user_id);

grant select on public.posts, public.post_likes, public.post_comments, public.tournaments to anon, authenticated;
grant insert, update, delete on public.posts to authenticated;
grant insert, delete on public.post_likes to authenticated;
grant insert, delete on public.post_comments to authenticated;
grant select, insert, delete on public.messages to authenticated;
grant select, insert, update on public.challenges to authenticated;
grant select on public.tournament_entries to authenticated;
grant insert, delete on public.tournament_entries to authenticated;
