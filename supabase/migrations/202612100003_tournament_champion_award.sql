-- Award a champion badge only after the organizer closes a completed event.
create or replace function public.finalize_tournament(p_tournament_id uuid)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare v_owner uuid; v_modality text; v_system text; v_round integer; v_total integer; v_winner uuid; v_team uuid;
begin
 select created_by,modality,system,current_round,rounds_total
 into v_owner,v_modality,v_system,v_round,v_total
 from public.tournaments where id=p_tournament_id for update;
 if v_owner is null or v_owner <> (select auth.uid()) then raise exception 'Apenas o organizador pode finalizar este torneio'; end if;
 if exists(select 1 from public.tournament_matches where tournament_id=p_tournament_id and result='*') then raise exception 'Existem partidas sem resultado validado'; end if;
 if v_system='swiss' and v_round < v_total then raise exception 'Ainda existem rondas por disputar'; end if;
 if v_modality='teams' then
  select team_id into v_team from public.tournament_team_standings where tournament_id=p_tournament_id order by team_points desc,club_name asc limit 1;
  select e.user_id into v_winner from public.tournament_entries e where e.tournament_id=p_tournament_id and e.team_id=v_team order by e.points desc,e.buchholz desc,e.board_number asc nulls last limit 1;
 else
  select user_id into v_winner from public.tournament_entries where tournament_id=p_tournament_id and entry_status <> 'withdrawn' order by points desc,buchholz desc limit 1;
 end if;
 if v_winner is null then raise exception 'Não existe vencedor elegível'; end if;
 insert into public.user_badges(user_id,badge_key,title,description,icon,tournament_id,awarded_by,period_start)
 values(v_winner,'tournament-champion:'||p_tournament_id::text,'Campeão de Torneio','Vencedor oficial do torneio '||(select title from public.tournaments where id=p_tournament_id),'trophy',p_tournament_id,(select auth.uid()),current_date)
 on conflict(user_id,badge_key,period_start) do nothing;
 update public.tournaments set status='completed' where id=p_tournament_id;
 return v_winner;
end;
$$;
revoke all on function public.finalize_tournament(uuid) from public;
grant execute on function public.finalize_tournament(uuid) to authenticated;
