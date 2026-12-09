-- Link official Swiss pairings to the live chess game table.
alter table public.games add column if not exists tournament_id uuid references public.tournaments(id) on delete set null;
drop policy if exists "Tournament organizers create paired games" on public.games;
create policy "Tournament organizers create paired games" on public.games
for insert to authenticated with check (
 tournament_id is not null
 and exists(select 1 from public.tournaments t where t.id=games.tournament_id and t.created_by=(select auth.uid()))
 and exists(select 1 from public.tournament_matches m where m.tournament_id=games.tournament_id
  and m.white_player_id=games.white_player_id and m.black_player_id=games.black_player_id and m.game_id is null)
);
grant insert on public.games to authenticated;
