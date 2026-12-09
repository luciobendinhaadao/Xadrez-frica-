-- Online chess: challenge acceptance, live game state, clocks and Realtime.
-- This migration assumes the existing core social schema (challenges, games, game_messages).

alter table public.games
  add column if not exists challenge_id uuid,
  add column if not exists fen text not null default 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
  add column if not exists white_time_ms bigint not null default 600000,
  add column if not exists black_time_ms bigint not null default 600000,
  add column if not exists increment_seconds integer not null default 0,
  add column if not exists active_color text not null default 'w',
  add column if not exists last_move_at timestamptz;

do $$ begin
  alter table public.games add constraint games_challenge_id_fkey
    foreign key (challenge_id) references public.challenges(id) on delete set null;
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.games add constraint games_challenge_id_unique unique (challenge_id);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.games add constraint games_active_color_check check (active_color in ('w','b'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.games add constraint games_clocks_nonnegative check
    (white_time_ms >= 0 and black_time_ms >= 0 and increment_seconds between 0 and 60);
exception when duplicate_object then null; end $$;

create index if not exists challenges_challenger_created_idx on public.challenges(challenger_id, created_at desc);
create index if not exists challenges_challenged_created_idx on public.challenges(challenged_id, created_at desc);
create index if not exists game_messages_game_created_idx on public.game_messages(game_id, created_at);

create or replace function private.start_game_from_accepted_challenge()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_white uuid; v_black uuid; v_base integer; v_increment integer;
begin
  if old.status is distinct from 'pending' or new.status <> 'accepted' then return new; end if;
  if new.preferred_color = 'white' then
    v_white := new.challenger_id; v_black := new.challenged_id;
  elsif new.preferred_color = 'black' then
    v_white := new.challenged_id; v_black := new.challenger_id;
  elsif random() < 0.5 then
    v_white := new.challenger_id; v_black := new.challenged_id;
  else
    v_white := new.challenged_id; v_black := new.challenger_id;
  end if;
  v_base := case new.time_control when '1+0' then 60 when '3+2' then 180
    when '10+0' then 600 when '30+0' then 1800 else 180 end;
  v_increment := case new.time_control when '3+2' then 2 else 0 end;
  insert into public.games
    (challenge_id, white_player_id, black_player_id, result, status, time_control,
     rated, fen, white_time_ms, black_time_ms, increment_seconds, active_color, started_at, last_move_at)
  values
    (new.id, v_white, v_black, 'pending', 'in_progress',
     case new.time_control when '1+0' then 'bullet' when '3+2' then 'blitz'
       when '10+0' then 'rapid' when '30+0' then 'classical' else 'blitz' end,
     true, 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
     v_base * 1000, v_base * 1000, v_increment, 'w', now(), now())
  on conflict (challenge_id) do nothing;
  return new;
end;
$$;
revoke all on function private.start_game_from_accepted_challenge() from public, anon, authenticated;
drop trigger if exists challenge_start_online_game on public.challenges;
create trigger challenge_start_online_game after update of status on public.challenges
for each row execute function private.start_game_from_accepted_challenge();

drop policy if exists "challenge target update" on public.challenges;
create policy "challenge target update" on public.challenges
for update to authenticated
using ((select auth.uid()) = challenged_id and status = 'pending')
with check ((select auth.uid()) = challenged_id and status in ('accepted','declined'));
revoke update on public.challenges from authenticated;
grant update (status) on public.challenges to authenticated;

revoke update on public.games from authenticated;
grant update (fen, pgn, white_time_ms, black_time_ms, active_color, last_move_at, result, status, ended_at)
on public.games to authenticated;

create or replace function private.enforce_live_game_turn()
returns trigger language plpgsql set search_path = ''
as $$
declare v_expected_player uuid; v_elapsed_ms bigint; v_remaining_ms bigint; v_now timestamptz;
begin
  if old.status <> 'in_progress' then raise exception 'This game is not in progress'; end if;
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  v_expected_player := case when old.active_color = 'w' then old.white_player_id else old.black_player_id end;
  if auth.uid() <> v_expected_player then raise exception 'It is not your turn'; end if;
  if new.white_player_id <> old.white_player_id or new.black_player_id <> old.black_player_id
     or new.challenge_id is distinct from old.challenge_id
     or new.time_control <> old.time_control
     or new.increment_seconds <> old.increment_seconds then
    raise exception 'Player identities and time control cannot be changed';
  end if;
  if new.active_color = old.active_color then raise exception 'A move must pass the turn to the opponent'; end if;
  v_now := clock_timestamp();
  v_elapsed_ms := greatest(0, floor(extract(epoch from (v_now - coalesce(old.last_move_at, old.started_at))) * 1000)::bigint);
  if old.active_color = 'w' then
    v_remaining_ms := old.white_time_ms - v_elapsed_ms;
    new.black_time_ms := old.black_time_ms;
    if v_remaining_ms <= 0 then
      new.white_time_ms := 0; new.status := 'finished'; new.result := 'black_win'; new.ended_at := v_now;
    else new.white_time_ms := v_remaining_ms + old.increment_seconds * 1000; end if;
  else
    v_remaining_ms := old.black_time_ms - v_elapsed_ms;
    new.white_time_ms := old.white_time_ms;
    if v_remaining_ms <= 0 then
      new.black_time_ms := 0; new.status := 'finished'; new.result := 'white_win'; new.ended_at := v_now;
    else new.black_time_ms := v_remaining_ms + old.increment_seconds * 1000; end if;
  end if;
  new.last_move_at := v_now;
  return new;
end;
$$;
revoke all on function private.enforce_live_game_turn() from public, anon, authenticated;
drop trigger if exists enforce_live_game_turn on public.games;
create trigger enforce_live_game_turn
before update of fen, pgn, white_time_ms, black_time_ms, active_color, last_move_at, result, status
on public.games for each row execute function private.enforce_live_game_turn();

create or replace function private.complete_challenge_after_game()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if old.status = 'in_progress' and new.status = 'finished' and new.challenge_id is not null then
    update public.challenges set status = 'completed'
    where id = new.challenge_id and status = 'accepted';
  end if;
  return new;
end;
$$;
revoke all on function private.complete_challenge_after_game() from public, anon, authenticated;
drop trigger if exists game_complete_linked_challenge on public.games;
create trigger game_complete_linked_challenge after update of status on public.games
for each row execute function private.complete_challenge_after_game();

do $$ begin alter publication supabase_realtime add table public.challenges;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.games;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.game_messages;
exception when duplicate_object then null; when undefined_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.notifications;
exception when duplicate_object then null; when undefined_object then null; end $$;
