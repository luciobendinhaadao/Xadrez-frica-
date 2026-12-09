-- Followers and rich actor-aware social notifications.
create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint follows_pkey primary key (follower_id, following_id),
  constraint follows_no_self check (follower_id <> following_id)
);
create index if not exists follows_following_created_idx on public.follows(following_id, created_at desc);
create index if not exists follows_follower_created_idx on public.follows(follower_id, created_at desc);
alter table public.follows enable row level security;
drop policy if exists "Anyone authenticated can view follows" on public.follows;
create policy "Anyone authenticated can view follows" on public.follows for select to authenticated using (true);
drop policy if exists "Users can follow as themselves" on public.follows;
create policy "Users can follow as themselves" on public.follows for insert to authenticated with check ((select auth.uid()) = follower_id and follower_id <> following_id);
drop policy if exists "Users can unfollow as themselves" on public.follows;
create policy "Users can unfollow as themselves" on public.follows for delete to authenticated using ((select auth.uid()) = follower_id);
grant select, insert, delete on public.follows to authenticated;

alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
check (type = any (array['challenge','friend_request','friend_accepted','post_like','post_comment','club_invite','club_join','system','follow']::text[]));

create or replace function private.on_social_event_notify()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient uuid;
  v_actor uuid;
  v_type text;
  v_title text;
  v_body text;
  v_entity uuid;
  v_name text;
  v_username text;
  v_country char(2);
  v_flag text;
begin
  if tg_table_name = 'friend_requests' then
    v_actor := new.sender_id; v_recipient := new.recipient_id; v_entity := new.id;
    if tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'accepted' then
      v_actor := new.recipient_id; v_recipient := new.sender_id;
      v_type := 'friend_accepted'; v_title := 'Pedido de amizade aceite'; v_body := 'aceitou o teu pedido de amizade.';
    else
      v_type := 'friend_request'; v_title := 'Novo pedido de amizade'; v_body := 'enviou-te um pedido de amizade.';
    end if;
  elsif tg_table_name = 'challenges' then
    v_actor := new.challenger_id; v_recipient := new.challenged_id; v_entity := new.id;
    v_type := 'challenge'; v_title := 'Novo desafio de xadrez'; v_body := 'desafiou-te para uma partida (' || new.time_control || ').';
  elsif tg_table_name = 'post_likes' then
    select author_id into v_recipient from public.posts where id = new.post_id;
    v_actor := new.user_id; v_entity := new.post_id;
    v_type := 'post_like'; v_title := 'Gostou da tua publicação'; v_body := 'gostou da tua publicação.';
  elsif tg_table_name = 'post_comments' then
    select author_id into v_recipient from public.posts where id = new.post_id;
    v_actor := new.author_id; v_entity := new.post_id;
    v_type := 'post_comment'; v_title := 'Comentou a tua publicação'; v_body := 'comentou a tua publicação: ' || left(new.body, 180);
  elsif tg_table_name = 'follows' then
    v_actor := new.follower_id; v_recipient := new.following_id; v_entity := new.follower_id;
    v_type := 'follow'; v_title := 'Começou a seguir-te'; v_body := 'começou a seguir-te.';
  else
    return new;
  end if;
  if v_recipient is not null and v_actor is distinct from v_recipient then
    select coalesce(display_name, username, 'Jogador'), username, country_code
      into v_name, v_username, v_country
      from public.profiles where id = v_actor;
    v_flag := case upper(coalesce(v_country::text,'')) when 'AO' then '🇦🇴' when 'MZ' then '🇲🇿' when 'CV' then '🇨🇻' when 'NG' then '🇳🇬' when 'ZA' then '🇿🇦' when 'GH' then '🇬🇭' when 'KE' then '🇰🇪' when 'SN' then '🇸🇳' when 'EG' then '🇪🇬' when 'CM' then '🇨🇲' else '🌍' end;
    insert into public.notifications(recipient_id, actor_id, type, entity_id, title, body)
    values (v_recipient, v_actor, v_type, v_entity,
      left(v_flag || ' ' || coalesce(v_name,'Jogador') || ' (@' || coalesce(v_username,'jogador') || ')',120),
      left(v_body,300));
  end if;
  return new;
end;
$$;

drop trigger if exists follows_notify_after_insert on public.follows;
create trigger follows_notify_after_insert after insert on public.follows
for each row execute function private.on_social_event_notify();
