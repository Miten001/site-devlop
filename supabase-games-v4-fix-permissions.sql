-- ============================================================
-- FlexFam Games v4: fix "permission denied for table game_state"
-- Run: Supabase Dashboard > SQL Editor > paste > Run.
-- Safe to run again (idempotent). Keeps all data.
--
-- Cause: v2 created RLS policies but no table GRANTs.
-- PostgREST roles (anon/authenticated) need GRANT first,
-- then RLS decides which rows. Without GRANT -> permission denied.
-- ============================================================

-- game_state: logged-in users only, own row via RLS below. Anon: none.
revoke all on table public.game_state from anon;
grant select, insert, update on table public.game_state to authenticated;

alter table public.game_state enable row level security;
drop policy if exists "game_state_own_read"   on public.game_state;
drop policy if exists "game_state_own_write"  on public.game_state;
drop policy if exists "game_state_own_update" on public.game_state;
create policy "game_state_own_read" on public.game_state
  for select to authenticated using (auth.uid() = user_id);
create policy "game_state_own_write" on public.game_state
  for insert to authenticated with check (auth.uid() = user_id);
create policy "game_state_own_update" on public.game_state
  for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Same missing-GRANT fix for the other game tables the site uses,
-- so prediction/spin/quiz/wall/meme do not hit the same error.
grant select on table public.game_config to anon, authenticated;
grant select on table public.game_events to authenticated;
grant select, insert, update, delete on table public.fam_wall_posts to authenticated;
grant select on table public.fam_wall_posts to anon;
grant select, insert, update, delete on table public.meme_entries to authenticated;
grant select on table public.meme_entries to anon;
grant select, insert, delete on table public.meme_votes to authenticated;
grant select on table public.meme_votes to anon;
grant select, insert on table public.referrals to authenticated;
grant select, insert on table public.giveaway_entries to authenticated;
grant select on public.leaderboard to anon, authenticated;

-- Identity columns (game_events/fam_wall_posts/meme_entries id)
-- need sequence usage for inserts from authenticated.
grant usage, select on all sequences in schema public to authenticated;

-- claim_daily_reward stays authenticated-only.
revoke all on function public.claim_daily_reward(text) from public, anon;
grant execute on function public.claim_daily_reward(text) to authenticated;

-- Tell PostgREST to reload its schema cache.
notify pgrst, 'reload schema';
