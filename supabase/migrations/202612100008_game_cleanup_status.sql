-- Expand game terminal states and stamp ended_at for one-hour active-opponent cleanup.
alter table public.games drop constraint if exists games_status_check;
alter table public.games add constraint games_status_check
  check (status = any (array[
    'waiting','in_progress','finished','abandoned','cancelled','completed'
  ]::text[]));

create or replace function private.stamp_game_ended_at()
returns trigger
language plpgsql
set search_path = public, private
as $$
begin
  if new.status in ('finished','abandoned','cancelled','completed') then
    if tg_op = 'INSERT' or old.status is distinct from new.status then
      new.ended_at := coalesce(new.ended_at, now());
    end if;
  elsif new.status in ('waiting','in_progress') then
    new.ended_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists games_stamp_ended_at on public.games;
create trigger games_stamp_ended_at
before insert or update of status on public.games
for each row execute function private.stamp_game_ended_at();

create index if not exists games_white_player_ended_at_idx
  on public.games (white_player_id, ended_at desc);
create index if not exists games_black_player_ended_at_idx
  on public.games (black_player_id, ended_at desc);
