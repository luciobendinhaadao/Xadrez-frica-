-- Team competition scoring: aggregate the configured number of best boards.
alter table public.tournaments add column if not exists team_board_count integer not null default 4;
do $$ begin
 if not exists(select 1 from pg_constraint where conname='tournaments_team_board_count_check') then
  alter table public.tournaments add constraint tournaments_team_board_count_check check(team_board_count between 1 and 12);
 end if;
end $$;
create or replace view public.tournament_team_standings with (security_invoker=true) as
 select ranked.tournament_id,ranked.team_id,ranked.club_id,ranked.club_name,
        sum(ranked.points)::numeric(7,2) as team_points,count(*)::integer as boards_count
 from (
  select e.tournament_id,e.team_id,tt.club_id,c.name as club_name,e.points,
         row_number() over(partition by e.team_id order by e.points desc,e.board_number asc nulls last,e.created_at asc) as board_rank,
         t.team_board_count
  from public.tournament_entries e
  join public.tournament_teams tt on tt.id=e.team_id
  join public.clubs c on c.id=tt.club_id
  join public.tournaments t on t.id=e.tournament_id
  where e.entry_status <> 'withdrawn'
 ) ranked
 where ranked.board_rank <= ranked.team_board_count
 group by ranked.tournament_id,ranked.team_id,ranked.club_id,ranked.club_name;
grant select on public.tournament_team_standings to authenticated;
