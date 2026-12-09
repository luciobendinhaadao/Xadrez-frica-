-- Trusted server-side notifications and bidirectional friendship creation.
CREATE OR REPLACE FUNCTION private.on_social_event_notify()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_recipient uuid;
  v_actor uuid;
  v_type text;
  v_title text;
  v_body text;
  v_entity uuid;
BEGIN
  IF TG_TABLE_NAME = 'friend_requests' THEN
    v_actor := NEW.sender_id; v_recipient := NEW.recipient_id; v_entity := NEW.id;
    IF TG_OP = 'UPDATE' AND OLD.status = 'pending' AND NEW.status = 'accepted' THEN
      v_actor := NEW.recipient_id; v_recipient := NEW.sender_id;
      v_type := 'friend_accepted'; v_title := 'Pedido de amizade aceite'; v_body := 'O teu pedido de amizade foi aceite.';
    ELSE
      v_type := 'friend_request'; v_title := 'Novo pedido de amizade'; v_body := 'Alguém quer adicionar-te como amigo.';
    END IF;
  ELSIF TG_TABLE_NAME = 'challenges' THEN
    v_actor := NEW.challenger_id; v_recipient := NEW.challenged_id; v_entity := NEW.id;
    v_type := 'challenge'; v_title := 'Novo desafio de xadrez'; v_body := 'Recebeste um desafio (' || NEW.time_control || ').';
  ELSIF TG_TABLE_NAME = 'post_likes' THEN
    SELECT author_id INTO v_recipient FROM public.posts WHERE id = NEW.post_id;
    v_actor := NEW.user_id; v_entity := NEW.post_id;
    v_type := 'post_like'; v_title := 'Gostaram da tua publicação'; v_body := 'Alguém gostou de uma publicação tua.';
  ELSIF TG_TABLE_NAME = 'post_comments' THEN
    SELECT author_id INTO v_recipient FROM public.posts WHERE id = NEW.post_id;
    v_actor := NEW.author_id; v_entity := NEW.post_id;
    v_type := 'post_comment'; v_title := 'Novo comentário'; v_body := 'Alguém comentou a tua publicação.';
  ELSE RETURN NEW;
  END IF;
  IF v_recipient IS NOT NULL AND v_actor IS DISTINCT FROM v_recipient THEN
    INSERT INTO public.notifications(recipient_id, actor_id, type, entity_id, title, body)
    VALUES (v_recipient, v_actor, v_type, v_entity, v_title, v_body);
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.on_friend_request_accepted()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.status = 'pending' AND NEW.status = 'accepted' THEN
    INSERT INTO public.friendships(user_id, friend_id)
    VALUES (NEW.sender_id, NEW.recipient_id), (NEW.recipient_id, NEW.sender_id)
    ON CONFLICT DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS friend_request_friendship_sync ON public.friend_requests;
CREATE TRIGGER friend_request_friendship_sync AFTER UPDATE OF status ON public.friend_requests
FOR EACH ROW EXECUTE FUNCTION private.on_friend_request_accepted();
DROP TRIGGER IF EXISTS friend_request_notification ON public.friend_requests;
CREATE TRIGGER friend_request_notification AFTER INSERT OR UPDATE OF status ON public.friend_requests
FOR EACH ROW EXECUTE FUNCTION private.on_social_event_notify();
DROP TRIGGER IF EXISTS challenge_notification ON public.challenges;
CREATE TRIGGER challenge_notification AFTER INSERT ON public.challenges
FOR EACH ROW EXECUTE FUNCTION private.on_social_event_notify();
DROP TRIGGER IF EXISTS post_like_notification ON public.post_likes;
CREATE TRIGGER post_like_notification AFTER INSERT ON public.post_likes
FOR EACH ROW EXECUTE FUNCTION private.on_social_event_notify();
DROP TRIGGER IF EXISTS post_comment_notification ON public.post_comments;
CREATE TRIGGER post_comment_notification AFTER INSERT ON public.post_comments
FOR EACH ROW EXECUTE FUNCTION private.on_social_event_notify();
REVOKE ALL ON FUNCTION private.on_social_event_notify() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.on_friend_request_accepted() FROM PUBLIC, anon, authenticated;
NOTIFY pgrst, 'reload schema';
