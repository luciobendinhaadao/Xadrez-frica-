-- Xadrez África: tournament windows, PGN posts, spectator reactions, streaks and editorial highlights
alter table public.tournaments add column if not exists ends_at timestamptz;
alter table public.posts add column if not exists content_type text not null default 'text';
alter table public.posts add column if not exists pgn text;
alter table public.posts add column if not exists diagram_fen text;
alter table public.posts add column if not exists diagram_pgn text;
alter table public.profiles add column if not exists win_streak integer not null default 0;
alter table public.profiles add column if not exists best_win_streak integer not null default 0;
alter table public.posts drop constraint if exists posts_content_type_check;
alter table public.posts add constraint posts_content_type_check check (content_type in ('text','game','diagram'));
alter table public.posts add constraint posts_pgn_size_check check (pgn is null or length(pgn)<=30000);
alter table public.posts add constraint posts_diagram_fen_check check (diagram_fen is null or length(diagram_fen)<=200);
alter table public.tournaments drop constraint if exists tournaments_time_range_check;
alter table public.tournaments add constraint tournaments_time_range_check check (ends_at > starts_at);
alter table public.tournaments alter column starts_at set not null;
alter table public.tournaments alter column ends_at set not null;

-- Protect calculated streak fields from profile edits made through the public client.
revoke update on public.profiles from authenticated;
grant update(id,username,display_name,avatar_url,bio,country_code,cover_url) on public.profiles to authenticated;

create table if not exists public.live_game_reactions (
 id uuid primary key default gen_random_uuid(),
 game_id uuid not null references public.games(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 reaction text not null check (reaction in ('🔥','👏','😱')),
 created_at timestamptz not null default now()
);
alter table public.live_game_reactions enable row level security;
grant select,insert on public.live_game_reactions to authenticated;
drop policy if exists "Spectators read live reactions" on public.live_game_reactions;
create policy "Spectators read live reactions" on public.live_game_reactions for select to authenticated using (exists(select 1 from public.games g where g.id=game_id and g.status='in_progress'));
drop policy if exists "Signed in users react to live games" on public.live_game_reactions;
create policy "Signed in users react to live games" on public.live_game_reactions for insert to authenticated with check (user_id=(select auth.uid()) and exists(select 1 from public.games g where g.id=game_id and g.status='in_progress'));

create table if not exists public.game_votes (
 game_id uuid not null references public.games(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(game_id,user_id)
);
alter table public.game_votes enable row level security;
grant select,insert,delete on public.game_votes to authenticated;
drop policy if exists "Authenticated users read game votes" on public.game_votes;
create policy "Authenticated users read game votes" on public.game_votes for select to authenticated using (true);
drop policy if exists "Users vote for games" on public.game_votes;
create policy "Users vote for games" on public.game_votes for insert to authenticated with check (user_id=(select auth.uid()) and exists(select 1 from public.games g where g.id=game_id and g.status='finished'));
drop policy if exists "Users remove own game votes" on public.game_votes;
create policy "Users remove own game votes" on public.game_votes for delete to authenticated using (user_id=(select auth.uid()));

create table if not exists public.external_highlights (
 id uuid primary key default gen_random_uuid(),
 title text not null check (char_length(title) between 3 and 140),
 body text not null default '' check (char_length(body)<=1200),
 category text not null default 'news' check (category in ('champion','news','event')),
 country_code char(2),
 source_url text,
 image_url text,
 published_at timestamptz not null default now(),
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now()
);
alter table public.external_highlights enable row level security;
grant select on public.external_highlights to anon,authenticated;
grant insert,update,delete on public.external_highlights to authenticated;
drop policy if exists "Published external highlights are public" on public.external_highlights;
create policy "Published external highlights are public" on public.external_highlights for select to anon,authenticated using (published_at<=now());
drop policy if exists "Only platform admins publish external highlights" on public.external_highlights;
create policy "Only platform admins publish external highlights" on public.external_highlights for all to authenticated using ((auth.jwt()->'app_metadata'->>'role')='admin') with check ((auth.jwt()->'app_metadata'->>'role')='admin' and created_by=(select auth.uid()));

create index if not exists games_live_feed_idx on public.games(status,started_at desc) where status='in_progress';
create index if not exists posts_created_content_idx on public.posts(created_at desc,content_type);
create index if not exists live_game_reactions_game_time_idx on public.live_game_reactions(game_id,created_at desc);
create index if not exists external_highlights_published_idx on public.external_highlights(published_at desc);

create or replace function private.update_player_win_streaks()
returns trigger language plpgsql security definer set search_path=public,private,pg_temp as $$
begin
 if new.status='finished' and old.status is distinct from 'finished' then
   if new.result='white_win' then
     update public.profiles set win_streak=win_streak+1,best_win_streak=greatest(best_win_streak,win_streak+1) where id=new.white_player_id;
     update public.profiles set win_streak=0 where id=new.black_player_id;
   elsif new.result='black_win' then
     update public.profiles set win_streak=win_streak+1,best_win_streak=greatest(best_win_streak,win_streak+1) where id=new.black_player_id;
     update public.profiles set win_streak=0 where id=new.white_player_id;
   elsif new.result in ('draw','1/2-1/2') then
     update public.profiles set win_streak=0 where id in (new.white_player_id,new.black_player_id);
   end if;
 end if;
 return new;
end $$;
drop trigger if exists games_update_win_streaks on public.games;
create trigger games_update_win_streaks after update of status,result on public.games for each row execute function private.update_player_win_streaks();

do $$
begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='live_game_reactions') then
  alter publication supabase_realtime add table public.live_game_reactions;
 end if;
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='profiles') then
  alter publication supabase_realtime add table public.profiles;
 end if;
end $$;
