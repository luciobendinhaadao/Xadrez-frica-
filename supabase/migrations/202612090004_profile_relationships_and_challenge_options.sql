-- Keep profile joins available to PostgREST for social content and chat.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='posts_author_profile_fkey' AND conrelid='public.posts'::regclass) THEN
    ALTER TABLE public.posts ADD CONSTRAINT posts_author_profile_fkey FOREIGN KEY (author_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='post_comments_author_profile_fkey' AND conrelid='public.post_comments'::regclass) THEN
    ALTER TABLE public.post_comments ADD CONSTRAINT post_comments_author_profile_fkey FOREIGN KEY (author_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='messages_sender_profile_fkey' AND conrelid='public.messages'::regclass) THEN
    ALTER TABLE public.messages ADD CONSTRAINT messages_sender_profile_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='messages_recipient_profile_fkey' AND conrelid='public.messages'::regclass) THEN
    ALTER TABLE public.messages ADD CONSTRAINT messages_recipient_profile_fkey FOREIGN KEY (recipient_id) REFERENCES public.profiles(id) ON DELETE CASCADE;
  END IF;
END $$;

-- club_posts.author_id already references public.profiles(id).
ALTER TABLE public.challenges
  ADD COLUMN IF NOT EXISTS preferred_color text NOT NULL DEFAULT 'random'
    CHECK (preferred_color IN ('white','black','random')),
  ADD COLUMN IF NOT EXISTS rematch_of uuid NULL
    REFERENCES public.challenges(id) ON DELETE SET NULL;

NOTIFY pgrst, 'reload schema';
