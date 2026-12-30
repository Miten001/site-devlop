-- FlexFam Games backend (run in Supabase Dashboard > SQL Editor)
-- Do NOT share your Supabase password in chat. Paste this yourself.
-- Review table/column names against your existing schema before running.

create table if not exists public.game_config (
  feature text primary key,
  enabled boolean not null default true,
  reward_points integer not null default 0,
  updated_at timestamptz not null default now()
);

create table if not exists public.game_state (
  user_id uuid primary key references auth.users(id) on delete cascade,
  points integer not null default 0,
  streak integer not null default 0,
  last_day date,
  spin_day date,
  quiz_day date,
  mystery_day date,
  scratch_day date,
  video_day date,
  energy integer not null default 100,
  team text,
  referral_code text unique,
  updated_at timestamptz not null default now()
);

create table if not exists public.game_events (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users(id) on delete set null,
  feature text not null,
  points integer not null default 0,
  created_at timestamptz not null default now()
);

insert into public.game_config (feature, reward_points) values
  ('spin',50),('leaderboard',0),('referral',100),('quiz',30),
  ('activity',0),('join',40),('prediction',60),('tap',1),
  ('mystery',80),('team',50),('video',25),('scratch',45),
  ('level',0),('giveaway',0)
on conflict (feature) do nothing;

alter table public.game_config enable row level security;
alter table public.game_state enable row level security;
alter table public.game_events enable row level security;

-- Public can read feature config; only service role / admin policy should write it.
create policy "game_config_read" on public.game_config
  for select using (true);

-- Users can read/update only their own game state.
create policy "game_state_own_read" on public.game_state
  for select using (auth.uid() = user_id);
create policy "game_state_own_write" on public.game_state
  for insert with check (auth.uid() = user_id);
create policy "game_state_own_update" on public.game_state
  for update using (auth.uid() = user_id);

-- Users can read their own events. Insert via a server-side function
-- in production so points cannot be forged from the client.
create policy "game_events_own_read" on public.game_events
  for select using (auth.uid() = user_id);
