-- Rolling 7-day and 30-day competition MVP badges.
alter table public.tournament_matches add column if not exists resulted_at timestamptz;
create or replace function private.stamp_tournament_result()
returns trigger language plpgsql set search_path=''
as $$ begin
 if new.result is distinct from old.result and new.result <> '*' then new.resulted_at := now(); end if;
 return new;
end; $$;
drop trigger if exists tournament_match_result_stamp on public.tournament_matches;
create trigger tournament_match_result_stamp before update of result on public.tournament_matches
for each row execute function private.stamp_tournament_result();
create or replace function private.refresh_competition_mvp_badges()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_week date := current_date-6; v_month date := current_date-29; v_winner uuid;
begin
 if new.result='*' then return new; end if;
 with scores as (
  select user_id,sum(points) pts,count(*) played from (
   select white_player_id user_id,white_points points from public.tournament_matches where result<>'*' and white_player_id is not null and coalesce(resulted_at,created_at)>=now()-interval '7 days'
   union all
   select black_player_id,black_points from public.tournament_matches where result<>'*' and black_player_id is not null and coalesce(resulted_at,created_at)>=now()-interval '7 days'
  ) x group by user_id
 ) select user_id into v_winner from scores order by pts desc,played desc,user_id limit 1;
 delete from public.user_badges where badge_key='weekly_champion' and period_start=v_week;
 if v_winner is not null then insert into public.user_badges(user_id,badge_key,title,description,icon,period_start,period_end) values(v_winner,'weekly_champion','Campeão da Semana','Melhor pontuação competitiva nos últimos 7 dias.','trophy',v_week,current_date); end if;
 v_winner := null;
 with scores as (
  select user_id,sum(points) pts,count(*) played from (
   select white_player_id user_id,white_points points from public.tournament_matches where result<>'*' and white_player_id is not null and coalesce(resulted_at,created_at)>=now()-interval '30 days'
   union all
   select black_player_id,black_points from public.tournament_matches where result<>'*' and black_player_id is not null and coalesce(resulted_at,created_at)>=now()-interval '30 days'
  ) x group by user_id
 ) select user_id into v_winner from scores order by pts desc,played desc,user_id limit 1;
 delete from public.user_badges where badge_key='monthly_mvp' and period_start=v_month;
 if v_winner is not null then insert into public.user_badges(user_id,badge_key,title,description,icon,period_start,period_end) values(v_winner,'monthly_mvp','MVP do Mês','Melhor pontuação competitiva nos últimos 30 dias.','medal',v_month,current_date); end if;
 return new;
end; $$;
drop trigger if exists tournament_match_award_period_badges on public.tournament_matches;
create trigger tournament_match_award_period_badges after insert or update of result,white_points,black_points on public.tournament_matches
for each row execute function private.refresh_competition_mvp_badges();
create or replace view public.community_competition_leaders with (security_invoker=true) as
 select m.tournament_id,m.white_player_id as user_id,m.white_points as points,coalesce(m.resulted_at,m.created_at) as created_at,p.display_name,p.username,p.country_code,p.avatar_url
 from public.tournament_matches m join public.profiles p on p.id=m.white_player_id where m.white_player_id is not null and m.result<>'*'
 union all
 select m.tournament_id,m.black_player_id as user_id,m.black_points as points,coalesce(m.resulted_at,m.created_at) as created_at,p.display_name,p.username,p.country_code,p.avatar_url
 from public.tournament_matches m join public.profiles p on p.id=m.black_player_id where m.black_player_id is not null and m.result<>'*';
