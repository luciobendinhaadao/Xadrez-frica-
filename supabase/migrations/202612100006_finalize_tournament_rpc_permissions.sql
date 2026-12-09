-- Explicitly remove anonymous RPC execution; only signed-in organizers may call this.
revoke all on function public.finalize_tournament(uuid) from public, anon;
grant execute on function public.finalize_tournament(uuid) to authenticated;
