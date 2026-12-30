-- ============================================================
-- FlexFam Games backend v2 (updated 30 Dec 2026)
-- Covers ALL features: Daily Spin + Streak, Leaderboard,
-- Referral, Daily Quiz, Live Activity, Join Task, BTC
-- Prediction, Tap Tap Coin, Mystery Box, Team Battle,
-- Watch Video, Scratch Card, Level System, Sunday Giveaway,
-- Luck Number, Virtual Pet, Treasure Map, Birthday Bonus,
-- Fam Wall, Best Meme Photo Contest (weekly).
--
-- HOW TO RUN: Supabase Dashboard > SQL Editor > paste > Run.
-- Do NOT share your Supabase password in chat. Paste this yourself.
-- Safe to run again (idempotent): tables/columns/policies are
-- created only if missing, existing data is kept.
-- Points are in-app points only, not guaranteed USDT.
-- ============================================================

-- ---------- 1. Feature config (admin toggles + rewards) ----------
create table if not exists public.game_config (
  feature       text primary key,
  enabled       boolean not null default true,
  reward_points integer not null default 0,
  updated_at    timestamptz not null default now()
);
alter table public.game_config add column if not exists label    text;
alter table public.game_config add column if not exists settings jsonb not null default '{}'::jsonb;

insert into public.game_config (feature, label, reward_points, settings) values
  ('spin',       'Lucky Spin',            50,  '{}'),
  ('leaderboard','Leaderboard',           0,   '{}'),
  ('referral',   'Referral',              100, '{}'),
  ('quiz',       'Daily Quiz',            30,  '{}'),
  ('activity',   'Live Activity',         0,   '{}'),
  ('join',       'Telegram/WhatsApp Join',40,  '{}'),
  ('prediction', 'BTC Price Prediction',  60,  '{}'),
  ('tap',        'Tap Tap Coin',          1,   '{"energy_max":500,"refill_per_min":20,"combo_target":300,"combo_bonus":250,"daily_tap_limit":2000,"watch_refill_energy":100,"watch_refills_per_day":3}'),
  ('mystery',    'Mystery Box',           80,  '{}'),
  ('team',       'Team Battle',           50,  '{}'),
  ('video',      'Watch Video',           25,  '{"watch_seconds":15}'),
  ('scratch',    'Scratch Card',          45,  '{}'),
  ('level',      'Level System',          0,   '{"silver_at":1000,"gold_at":5000}'),
  ('giveaway',   'Sunday Giveaway',       0,   '{"day":"sunday","time":"20:00"}'),
  ('luck',       'Luck Number',           70,  '{"min":1,"max":9}'),
  ('pet',        'Virtual Pet',           20,  '{}'),
  ('treasure',   'Treasure Map',          15,  '{"digs_per_day":5,"coins":3}'),
  ('birthday',   'Birthday Bonus',        200, '{}'),
  ('famwall',    'Fam Wall',              10,  '{}'),
  ('meme',       'Best Meme Photo Contest',500,'{"theme":"When the Wi-Fi goes down","closes":"sunday 20:00"}')
on conflict (feature) do nothing;

-- ---------- 2. Per-user game state ----------
create table if not exists public.game_state (
  user_id       uuid primary key references auth.users(id) on delete cascade,
  points        integer not null default 0,
  streak        integer not null default 0,
  last_day      date,
  spin_day      date,
  quiz_day      date,
  mystery_day   date,
  scratch_day   date,
  video_day     date,
  energy        integer not null default 100,
  team          text,
  referral_code text unique,
  updated_at    timestamptz not null default now()
);

-- v2 columns (added only if missing, old data kept)
alter table public.game_state add column if not exists display_name        text;
alter table public.game_state add column if not exists level               text not null default 'Bronze';
alter table public.game_state add column if not exists prediction_day      date;
alter table public.game_state add column if not exists join_day            date;
alter table public.game_state add column if not exists team_day            date;
alter table public.game_state add column if not exists referred_by         uuid references auth.users(id) on delete set null;
-- Luck Number
alter table public.game_state add column if not exists luck_day            date;
alter table public.game_state add column if not exists luck_number         integer;
-- Virtual Pet
alter table public.game_state add column if not exists pet_type            text;
alter table public.game_state add column if not exists pet_name            text;
alter table public.game_state add column if not exists pet_happiness       integer not null default 50;
alter table public.game_state add column if not exists pet_feed_day        date;
alter table public.game_state add column if not exists pet_streak          integer not null default 0;
-- Treasure Map
alter table public.game_state add column if not exists treasure_day        date;
alter table public.game_state add column if not exists treasure_digs       integer not null default 0;
alter table public.game_state add column if not exists treasure_coins      integer not null default 0;
-- Birthday Bonus
alter table public.game_state add column if not exists birthday            date;
alter table public.game_state add column if not exists birthday_claim_year integer;
-- Fam Wall / Meme Contest
alter table public.game_state add column if not exists wall_day            date;
alter table public.game_state add column if not exists meme_week           text;
-- Tap Tap Coin
alter table public.game_state add column if not exists tap_points          integer not null default 0;
alter table public.game_state add column if not exists tap_level           integer not null default 1;
alter table public.game_state add column if not exists tap_energy          integer not null default 500;
alter table public.game_state add column if not exists tap_energy_at       timestamptz not null default now();
alter table public.game_state add column if not exists tap_day             date;
alter table public.game_state add column if not exists tap_today           integer not null default 0;
alter table public.game_state add column if not exists combo_claim_day     date;
alter table public.game_state add column if not exists watch_refill_day    date;
alter table public.game_state add column if not exists watch_refills       integer not null default 0;
-- Giveaway
alter table public.game_state add column if not exists giveaway_week       text;

create index if not exists game_state_points_idx on public.game_state (points desc);

-- ---------- 3. Points history ----------
create table if not exists public.game_events (
  id         bigint generated always as identity primary key,
  user_id    uuid references auth.users(id) on delete set null,
  feature    text not null,
  points     integer not null default 0,
  created_at timestamptz not null default now()
);
alter table public.game_events add column if not exists day  date;
alter table public.game_events add column if not exists meta jsonb not null default '{}'::jsonb;
create index if not exists game_events_user_idx on public.game_events (user_id, created_at desc);
-- One daily claim per user/feature/day (tap excluded by leaving day null there)
create unique index if not exists game_events_daily_unique
  on public.game_events (user_id, feature, day) where day is not null;

-- ---------- 4. Fam Wall ----------
create table if not exists public.fam_wall_posts (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 40),
  message    text not null check (char_length(message) between 1 and 280),
  hidden     boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists fam_wall_created_idx on public.fam_wall_posts (created_at desc);

-- ---------- 5. Weekly Meme Contest ----------
create table if not exists public.meme_entries (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  week       text not null,               -- e.g. 2026-W53
  theme      text,
  caption    text check (char_length(caption) <= 140),
  image_url  text,                        -- Supabase Storage public URL
  hidden     boolean not null default false,
  created_at timestamptz not null default now(),
  unique (user_id, week)
);
create table if not exists public.meme_votes (
  entry_id   bigint not null references public.meme_entries(id) on delete cascade,
  voter_id   uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (entry_id, voter_id)
);

-- ---------- 6. Referrals + Giveaway entries ----------
create table if not exists public.referrals (
  referred_id uuid primary key references auth.users(id) on delete cascade,
  referrer_id uuid not null references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  check (referred_id <> referrer_id)
);
create table if not exists public.giveaway_entries (
  user_id    uuid not null references auth.users(id) on delete cascade,
  week       text not null,
  created_at timestamptz not null default now(),
  primary key (user_id, week)
);

-- ---------- 7. Public leaderboard (name + points only) ----------
create or replace view public.leaderboard as
  select coalesce(nullif(display_name, ''), 'FlexFam Member') as name,
         points, level, streak, tap_points
  from public.game_state
  order by points desc
  limit 100;
grant select on public.leaderboard to anon, authenticated;

-- ---------- 8. updated_at trigger ----------
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

drop trigger if exists game_state_touch on public.game_state;
create trigger game_state_touch before update on public.game_state
  for each row execute function public.touch_updated_at();
drop trigger if exists game_config_touch on public.game_config;
create trigger game_config_touch before update on public.game_config
  for each row execute function public.touch_updated_at();

-- ---------- 9. Safe daily-reward claim (server decides points) ----------
-- Client calls: select public.claim_daily_reward('spin');
-- Reward comes from game_config, once per day per feature,
-- so points cannot be forged from the browser.
create or replace function public.claim_daily_reward(p_feature text)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_reward integer;
  v_total integer;
begin
  if v_uid is null then raise exception 'not signed in'; end if;
  if p_feature not in ('spin','quiz','mystery','scratch','video','join',
                       'prediction','team','luck','pet','famwall') then
    raise exception 'feature not claimable here';
  end if;
  select reward_points into v_reward from public.game_config
   where feature = p_feature and enabled;
  if v_reward is null then raise exception 'feature disabled'; end if;

  insert into public.game_state (user_id) values (v_uid)
    on conflict (user_id) do nothing;
  insert into public.game_events (user_id, feature, points, day)
    values (v_uid, p_feature, v_reward, current_date);
  update public.game_state
     set points = points + v_reward,
         level = case when points + v_reward >= 5000 then 'Gold'
                      when points + v_reward >= 1000 then 'Silver'
                      else 'Bronze' end
   where user_id = v_uid
   returning points into v_total;
  return v_total;
exception when unique_violation then
  raise exception 'already claimed today';
end $$;
revoke all on function public.claim_daily_reward(text) from public, anon;
grant execute on function public.claim_daily_reward(text) to authenticated;

-- ---------- 10. Row Level Security ----------
alter table public.game_config      enable row level security;
alter table public.game_state       enable row level security;
alter table public.game_events      enable row level security;
alter table public.fam_wall_posts   enable row level security;
alter table public.meme_entries     enable row level security;
alter table public.meme_votes       enable row level security;
alter table public.referrals        enable row level security;
alter table public.giveaway_entries enable row level security;

-- Config: everyone reads, nobody writes from the client
-- (admin changes it in Supabase Dashboard / service role).
drop policy if exists "game_config_read" on public.game_config;
create policy "game_config_read" on public.game_config
  for select using (true);

-- Own game state only.
drop policy if exists "game_state_own_read"   on public.game_state;
drop policy if exists "game_state_own_write"  on public.game_state;
drop policy if exists "game_state_own_update" on public.game_state;
create policy "game_state_own_read"   on public.game_state
  for select using (auth.uid() = user_id);
create policy "game_state_own_write"  on public.game_state
  for insert with check (auth.uid() = user_id);
create policy "game_state_own_update" on public.game_state
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Events: read own; inserts only via claim_daily_reward().
drop policy if exists "game_events_own_read" on public.game_events;
create policy "game_events_own_read" on public.game_events
  for select using (auth.uid() = user_id);

-- Fam Wall: public read (not hidden), write own posts.
drop policy if exists "fam_wall_public_read" on public.fam_wall_posts;
drop policy if exists "fam_wall_own_insert"  on public.fam_wall_posts;
drop policy if exists "fam_wall_own_update"  on public.fam_wall_posts;
drop policy if exists "fam_wall_own_delete"  on public.fam_wall_posts;
create policy "fam_wall_public_read" on public.fam_wall_posts
  for select using (hidden = false);
create policy "fam_wall_own_insert" on public.fam_wall_posts
  for insert with check (auth.uid() = user_id);
create policy "fam_wall_own_update" on public.fam_wall_posts
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "fam_wall_own_delete" on public.fam_wall_posts
  for delete using (auth.uid() = user_id);

-- Meme contest: public read, own entry, one vote per entry.
drop policy if exists "meme_public_read"  on public.meme_entries;
drop policy if exists "meme_own_insert"   on public.meme_entries;
drop policy if exists "meme_own_update"   on public.meme_entries;
drop policy if exists "meme_own_delete"   on public.meme_entries;
create policy "meme_public_read" on public.meme_entries
  for select using (hidden = false);
create policy "meme_own_insert" on public.meme_entries
  for insert with check (auth.uid() = user_id);
create policy "meme_own_update" on public.meme_entries
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "meme_own_delete" on public.meme_entries
  for delete using (auth.uid() = user_id);

drop policy if exists "meme_votes_public_read" on public.meme_votes;
drop policy if exists "meme_votes_own_insert"  on public.meme_votes;
drop policy if exists "meme_votes_own_delete"  on public.meme_votes;
create policy "meme_votes_public_read" on public.meme_votes
  for select using (true);
create policy "meme_votes_own_insert" on public.meme_votes
  for insert with check (auth.uid() = voter_id);
create policy "meme_votes_own_delete" on public.meme_votes
  for delete using (auth.uid() = voter_id);

-- Referrals / giveaway: see own, create own.
-- Existing referrals table (supabase-referral-pyramid.sql) uses
-- referred_user/referrer_user columns; policies adapted to the live schema.
drop policy if exists "referrals_own_read"   on public.referrals;
drop policy if exists "referrals_own_insert" on public.referrals;
create policy "referrals_own_read" on public.referrals
  for select using (auth.uid() in (referred_user, referrer_user));
create policy "referrals_own_insert" on public.referrals
  for insert with check (auth.uid() = referred_user);

drop policy if exists "giveaway_own_read"   on public.giveaway_entries;
drop policy if exists "giveaway_own_insert" on public.giveaway_entries;
create policy "giveaway_own_read" on public.giveaway_entries
  for select using (auth.uid() = user_id);
create policy "giveaway_own_insert" on public.giveaway_entries
  for insert with check (auth.uid() = user_id);

-- Done. Next step: tell Muse "SQL thai gayu" and the website
-- will be wired to these tables (points save for real users).
