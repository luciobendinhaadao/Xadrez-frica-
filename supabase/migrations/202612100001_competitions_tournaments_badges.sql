-- Xadrez África: competition foundation (Swiss/arena, clubs, standings and badges)
alter table public.tournaments
 add column if not exists created_by uuid references public.profiles(id) on delete set null,
 add column if not exists modality text not null default 'individual',
 add column if not exists system text not null default 'swiss',
 add column if not exists rounds_total integer not null default 5,
 add column if not exists time_control text not null default '10+0',
 add column if not exists capacity integer,
 add column if not exists entry_fee_type text not null default 'free',
 add column if not exists entry_fee_amount numeric(12,2) not null default 0,
 add column if not exists current_round integer not null default 0,
 add column if not exists registration_closes_at timestamptz,
 add column if not exists rules_text text;
do $$ begin
 if not exists(select 1 from pg_constraint where conname='tournaments_modality_check') then alter table public.tournaments add constraint tournaments_modality_check check(modality in ('individual','teams')); end if;
 if not exists(select 1 from pg_constraint where conname='tournaments_system_check') then alter table public.tournaments add constraint tournaments_system_check check(system in ('swiss','arena')); end if;
 if not exists(select 1 from pg_constraint where conname='tournaments_rounds_check') then alter table public.tournaments add constraint tournaments_rounds_check check(rounds_total in (3,5,7,9)); end if;
 if not exists(select 1 from pg_constraint where conname='tournaments_time_control_check') then alter table public.tournaments add constraint tournaments_time_control_check check(time_control in ('1+0','3+2','5+0','10+0','15+10')); end if;
 if not exists(select 1 from pg_constraint where conname='tournaments_fee_type_check') then alter table public.tournaments add constraint tournaments_fee_type_check check(entry_fee_type in ('free','paid')); end if;
 if not exists(select 1 from pg_constraint where conname='tournaments_fee_amount_check') then alter table public.tournaments add constraint tournaments_fee_amount_check check(entry_fee_amount>=0); end if;
end $$;
create table if not exists public.tournament_teams (
 id uuid primary key default gen_random_uuid(), tournament_id uuid not null references public.tournaments(id) on delete cascade,
 club_id uuid not null references public.clubs(id) on delete restrict, captain_id uuid not null references public.profiles(id) on delete restrict,
 created_at timestamptz not null default now(), unique(tournament_id,club_id)
);
alter table public.tournament_entries
 add column if not exists team_id uuid references public.tournament_teams(id) on delete set null,
 add column if not exists points numeric(5,1) not null default 0,
 add column if not exists buchholz numeric(7,2) not null default 0,
 add column if not exists seed integer,
 add column if not exists board_number integer,
 add column if not exists entry_status text not null default 'registered';
do $$ begin if not exists(select 1 from pg_constraint where conname='tournament_entries_status_check') then alter table public.tournament_entries add constraint tournament_entries_status_check check(entry_status in ('registered','withdrawn','active','eliminated')); end if; end $$;
create table if not exists public.tournament_rounds (
 id uuid primary key default gen_random_uuid(), tournament_id uuid not null references public.tournaments(id) on delete cascade,
 round_number integer not null, status text not null default 'pending' check(status in ('pending','paired','in_progress','completed')),
 paired_at timestamptz, completed_at timestamptz, created_at timestamptz not null default now(), unique(tournament_id,round_number)
);
create table if not exists public.tournament_matches (
 id uuid primary key default gen_random_uuid(), tournament_id uuid not null references public.tournaments(id) on delete cascade,
 round_id uuid not null references public.tournament_rounds(id) on delete cascade, board_number integer not null,
 white_player_id uuid references public.profiles(id) on delete set null, black_player_id uuid references public.profiles(id) on delete set null,
 game_id uuid references public.games(id) on delete set null, result text not null default '*',
 white_points numeric(2,1) not null default 0, black_points numeric(2,1) not null default 0,
 created_at timestamptz not null default now(), unique(round_id,board_number),
 check(white_player_id is null or black_player_id is null or white_player_id<>black_player_id),
 check(result in ('*','1-0','0-1','1/2-1/2','bye'))
);
create index if not exists tournament_matches_round_idx on public.tournament_matches(round_id,board_number);
create index if not exists tournament_entries_standings_idx on public.tournament_entries(tournament_id,points desc,buchholz desc);
create index if not exists tournament_rounds_lookup_idx on public.tournament_rounds(tournament_id,round_number);
create table if not exists public.user_badges (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 badge_key text not null, title text not null, description text, icon text not null default 'trophy',
 tournament_id uuid references public.tournaments(id) on delete set null, awarded_by uuid references public.profiles(id) on delete set null,
 awarded_at timestamptz not null default now(), period_start date, period_end date,
 unique(user_id,badge_key,period_start)
);
create index if not exists user_badges_user_awarded_idx on public.user_badges(user_id,awarded_at desc);
alter table public.tournament_teams enable row level security;
alter table public.tournament_rounds enable row level security;
alter table public.tournament_matches enable row level security;
alter table public.user_badges enable row level security;
drop policy if exists "Tournament teams are readable" on public.tournament_teams;
create policy "Tournament teams are readable" on public.tournament_teams for select to authenticated using (true);
drop policy if exists "Tournament teams captains create" on public.tournament_teams;
create policy "Tournament teams captains create" on public.tournament_teams for insert to authenticated with check (captain_id=(select auth.uid()) and exists(select 1 from public.club_members cm where cm.club_id=tournament_teams.club_id and cm.user_id=(select auth.uid())));
drop policy if exists "Tournament rounds readable" on public.tournament_rounds;
create policy "Tournament rounds readable" on public.tournament_rounds for select to authenticated using (true);
drop policy if exists "Tournament matches readable" on public.tournament_matches;
create policy "Tournament matches readable" on public.tournament_matches for select to authenticated using (true);
drop policy if exists "User badges readable" on public.user_badges;
create policy "User badges readable" on public.user_badges for select to authenticated using (true);
drop policy if exists "entries own read" on public.tournament_entries;
create policy "entries standings read" on public.tournament_entries for select to authenticated using (true);
drop policy if exists "tournaments owner insert" on public.tournaments;
create policy "tournaments owner insert" on public.tournaments for insert to authenticated with check ((select auth.uid())=created_by);
drop policy if exists "tournaments owner update" on public.tournaments;
create policy "tournaments owner update" on public.tournaments for update to authenticated using ((select auth.uid())=created_by) with check ((select auth.uid())=created_by);
drop policy if exists "Tournament rounds owner insert" on public.tournament_rounds;
create policy "Tournament rounds owner insert" on public.tournament_rounds for insert to authenticated with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid())));
drop policy if exists "Tournament rounds owner update" on public.tournament_rounds;
create policy "Tournament rounds owner update" on public.tournament_rounds for update to authenticated using (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid()))) with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid())));
drop policy if exists "Tournament matches owner insert" on public.tournament_matches;
create policy "Tournament matches owner insert" on public.tournament_matches for insert to authenticated with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid())));
drop policy if exists "Tournament matches owner update" on public.tournament_matches;
create policy "Tournament matches owner update" on public.tournament_matches for update to authenticated using (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid()))) with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid())));
drop policy if exists "Tournament entries owner update" on public.tournament_entries;
create policy "Tournament entries owner update" on public.tournament_entries for update to authenticated using (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid()))) with check (exists(select 1 from public.tournaments t where t.id=tournament_id and t.created_by=(select auth.uid())));
grant select,insert,update on public.tournaments to authenticated;
grant select,insert,delete,update on public.tournament_entries to authenticated;
grant select,insert on public.tournament_teams to authenticated;
grant select,insert,update on public.tournament_rounds,public.tournament_matches to authenticated;
grant select on public.user_badges to authenticated;
create or replace view public.tournament_standings with (security_invoker=true) as
 select e.tournament_id,e.user_id,e.team_id,e.points,e.buchholz,e.seed,e.board_number,e.entry_status,
        p.username,p.display_name,p.country_code,p.avatar_url
 from public.tournament_entries e join public.profiles p on p.id=e.user_id
 where e.entry_status <> 'withdrawn';
create or replace view public.community_competition_leaders with (security_invoker=true) as
 select m.tournament_id,m.white_player_id as user_id,m.white_points as points,m.created_at,p.display_name,p.username,p.country_code,p.avatar_url
 from public.tournament_matches m join public.profiles p on p.id=m.white_player_id
 where m.white_player_id is not null and m.result <> '*'
 union all
 select m.tournament_id,m.black_player_id as user_id,m.black_points as points,m.created_at,p.display_name,p.username,p.country_code,p.avatar_url
 from public.tournament_matches m join public.profiles p on p.id=m.black_player_id
 where m.black_player_id is not null and m.result <> '*';
grant select on public.tournament_standings,public.community_competition_leaders to authenticated;
