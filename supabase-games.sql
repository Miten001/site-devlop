-- ============================================================
-- FlexFam · GAMES backend
-- (based on the games draft schema: game_config / game_state /
--  game_events, hardened into server-authoritative RPCs)
--
--   • Daily games: spin, quiz, mystery box, scratch card,
--     video, dice prediction, join bonus, team bonus,
--     activity check-in, referral bonus, tap-to-earn.
--   • Points can ONLY be earned through the games_* RPCs
--     below (security definer, auth.uid() checked, daily
--     claims enforced atomically). Direct insert/update on
--     game_state / game_events is revoked, so a client cannot
--     forge points even though it can read its own row.
--   • Earned points are also credited to public.balances
--     (the shared wallet) when that table exists, and every
--     award is logged in public.game_events.
--
-- Safe to re-run (idempotent).
-- RUN ORDER: after #1 (supabase.sql) and #3 (supabase-wallet.sql).
--            Wallet credit is skipped gracefully if balances
--            does not exist yet.
-- ============================================================

-- 1. Tables (from the games draft) -------------------------------------------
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

-- Extra daily-claim columns for the remaining games.
alter table public.game_state
  add column if not exists prediction_day date,
  add column if not exists join_day date,
  add column if not exists team_day date,
  add column if not exists activity_day date,
  add column if not exists referral_day date;
  add column if not exists energy_day date;

create table if not exists public.game_events (
  id bigint generated always as identity primary key,
  user_id uuid references auth.users(id) on delete set null,
  feature text not null,
  points integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists game_state_points_idx
  on public.game_state (points desc, streak desc, updated_at asc);
create index if not exists game_events_user_idx
  on public.game_events (user_id, created_at desc);

insert into public.game_config (feature, reward_points) values
  ('spin',50),('leaderboard',0),('referral',100),('quiz',30),
  ('activity',0),('join',40),('prediction',60),('tap',1),
  ('mystery',80),('team',50),('video',25),('scratch',45),
  ('level',0),('giveaway',0)
on conflict (feature) do nothing;

-- 2. Row-level security ---------------------------------------------------------
alter table public.game_config enable row level security;
alter table public.game_state enable row level security;
alter table public.game_events enable row level security;

drop policy if exists "game_config_read" on public.game_config;
drop policy if exists "game_state_own_read" on public.game_state;
drop policy if exists "game_state_own_write" on public.game_state;
drop policy if exists "game_state_own_update" on public.game_state;
drop policy if exists "game_events_own_read" on public.game_events;

-- Public can read feature config; members can read only their own state/events.
-- There are deliberately NO client write policies: all writes go through
-- the security-definer games_* functions below.
create policy "game_config_read" on public.game_config
  for select using (true);
create policy "game_state_own_read" on public.game_state
  for select using (auth.uid() = user_id);
create policy "game_events_own_read" on public.game_events
  for select using (auth.uid() = user_id);

revoke insert, update, delete, truncate on public.game_config, public.game_state, public.game_events from anon, authenticated;
grant select on public.game_config to anon, authenticated;
grant select on public.game_state, public.game_events to authenticated;

-- 3. Internal helpers (not callable by clients) --------------------------------
create or replace function public.games_touch(p_user uuid, p_today date)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  update public.game_state
     set streak = case
           when last_day = p_today then streak
           when last_day = p_today - 1 then streak + 1
           else 1
         end,
         last_day = p_today,
         updated_at = now()
   where user_id = p_user;
end;
$$;

create or replace function public.games_credit_wallet(p_user uuid, p_points integer)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if coalesce(p_points, 0) <= 0 then return; end if;
  if to_regclass('public.balances') is null then return; end if;
  insert into public.balances (user_id) values (p_user) on conflict (user_id) do nothing;
  update public.balances
     set points = points + p_points::bigint,
         updated_at = now()
   where user_id = p_user;
end;
$$;

revoke all on function public.games_touch(uuid, date) from public, anon, authenticated;
revoke all on function public.games_credit_wallet(uuid, integer) from public, anon, authenticated;

-- 4. games_state() — ensure row, refill daily energy, return state+config -----
create or replace function public.games_state()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_row public.game_state;
  v_cfg jsonb;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;

  -- Tap energy refills once per UTC day.
  update public.game_state
     set energy = 100, energy_day = v_today, updated_at = now()
   where user_id = v_user and energy_day is distinct from v_today;

  select * into v_row from public.game_state where user_id = v_user;

  select coalesce(
           jsonb_object_agg(feature, jsonb_build_object('enabled', enabled, 'points', reward_points)),
           '{}'::jsonb)
    into v_cfg
    from public.game_config;

  return jsonb_build_object(
    'state', to_jsonb(v_row),
    'today', v_today,
    'claimed', jsonb_build_object(
      'spin',       v_row.spin_day = v_today,
      'quiz',       v_row.quiz_day = v_today,
      'mystery',    v_row.mystery_day = v_today,
      'scratch',    v_row.scratch_day = v_today,
      'video',      v_row.video_day = v_today,
      'prediction', v_row.prediction_day = v_today,
      'join',       v_row.join_day = v_today,
      'team',       v_row.team_day = v_today,
      'activity',   v_row.activity_day = v_today,
      'referral',   v_row.referral_day is not null
    ),
    'config', v_cfg
  );
end;
$$;

-- 5. games_claim(p_feature) — daily fixed-reward games -------------------------
create or replace function public.games_claim(p_feature text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_feature text := lower(trim(coalesce(p_feature, '')));
  v_col text;
  v_enabled boolean;
  v_reward integer;
  v_row record;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;

  v_col := case v_feature
    when 'spin' then 'spin_day'
    when 'quiz' then 'quiz_day'
    when 'mystery' then 'mystery_day'
    when 'scratch' then 'scratch_day'
    when 'video' then 'video_day'
    when 'prediction' then 'prediction_day'
    when 'join' then 'join_day'
    when 'team' then 'team_day'
    when 'activity' then 'activity_day'
    when 'referral' then 'referral_day'
    else null
  end;
  if v_col is null then
    raise exception 'Unknown game' using errcode = 'P0001';
  end if;

  select enabled, reward_points into v_enabled, v_reward
    from public.game_config where feature = v_feature;
  if not found or not coalesce(v_enabled, false) then
    raise exception 'This game is not available right now' using errcode = 'P0001';
  end if;
  v_reward := coalesce(v_reward, 0);

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;

  execute format(
    'update public.game_state
        set points = points + %s, %I = $2, updated_at = now()
      where user_id = $1
        and (case when $3 then %I is null else %I is distinct from $2 end)
      returning *',
    v_reward, v_col, v_col, v_col)
    into v_row
    using v_user, v_today, (v_feature = 'referral');

  if not found then
    if v_feature = 'referral' then
      raise exception 'Referral bonus already claimed' using errcode = 'P0001';
    end if;
    raise exception 'Already claimed today — come back tomorrow (UTC)' using errcode = 'P0001';
  end if;

  perform public.games_credit_wallet(v_user, v_reward);
  insert into public.game_events (user_id, feature, points) values (v_user, v_feature, v_reward);
  perform public.games_touch(v_user, v_today);

  select * into v_row from public.game_state where user_id = v_user;

  return jsonb_build_object(
    'feature', v_feature,
    'awarded', v_reward,
    'state', to_jsonb(v_row),
    'today', v_today
  );
end;
$$;

-- 6. games_spin() — weighted random prize, once per day -------------------------
-- Prize order must match the wheel in assets/js/games.js:
--   [10, 20, 30, 50, 80, 120] with weights [30, 25, 20, 12, 8, 5] (%)
create or replace function public.games_spin()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_prizes integer[] := array[10, 20, 30, 50, 80, 120];
  v_weights integer[] := array[30, 25, 20, 12, 8, 5];
  v_roll float := random() * 100;
  v_cum integer := 0;
  v_idx integer := 1;
  v_prize integer;
  v_row record;
  i integer;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;

  if not exists (select 1 from public.game_config where feature = 'spin' and enabled) then
    raise exception 'This game is not available right now' using errcode = 'P0001';
  end if;

  for i in 1 .. 6 loop
    v_cum := v_cum + v_weights[i];
    if v_roll < v_cum then v_idx := i; exit; end if;
  end loop;
  v_prize := v_prizes[v_idx];

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;

  update public.game_state
     set points = points + v_prize, spin_day = v_today, updated_at = now()
   where user_id = v_user and spin_day is distinct from v_today
   returning * into v_row;

  if not found then
    raise exception 'Already spun today — come back tomorrow (UTC)' using errcode = 'P0001';
  end if;

  perform public.games_credit_wallet(v_user, v_prize);
  insert into public.game_events (user_id, feature, points) values (v_user, 'spin', v_prize);
  perform public.games_touch(v_user, v_today);

  select * into v_row from public.game_state where user_id = v_user;

  return jsonb_build_object(
    'prize', v_prize,
    'segment', v_idx - 1,
    'awarded', v_prize,
    'state', to_jsonb(v_row),
    'today', v_today
  );
end;
$$;

-- 7. games_quiz_claim(p_answer) — daily question, server-checked answer --------
-- Answer order must match QUESTIONS in assets/js/games.js (index = day-of-year % 5):
--   0 Paris · 1 Mars · 2 120 · 3 H2O · 4 Pacific
create or replace function public.games_quiz_claim(p_answer text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_answers text[] := array['paris', 'mars', '120', 'h2o', 'pacific'];
  v_idx integer := (extract(doy from (now() at time zone 'utc'))::int % 5) + 1;
  v_reward integer;
  v_row record;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;

  if lower(trim(coalesce(p_answer, ''))) <> v_answers[v_idx] then
    raise exception 'Wrong answer — try another option' using errcode = 'P0001';
  end if;

  select reward_points into v_reward
    from public.game_config where feature = 'quiz' and enabled;
  if not found then
    raise exception 'This game is not available right now' using errcode = 'P0001';
  end if;
  v_reward := coalesce(v_reward, 30);

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;

  update public.game_state
     set points = points + v_reward, quiz_day = v_today, updated_at = now()
   where user_id = v_user and quiz_day is distinct from v_today
   returning * into v_row;

  if not found then
    raise exception 'Quiz already claimed today — come back tomorrow (UTC)' using errcode = 'P0001';
  end if;

  perform public.games_credit_wallet(v_user, v_reward);
  insert into public.game_events (user_id, feature, points) values (v_user, 'quiz', v_reward);
  perform public.games_touch(v_user, v_today);

  select * into v_row from public.game_state where user_id = v_user;

  return jsonb_build_object(
    'correct', true,
    'question_index', v_idx - 1,
    'awarded', v_reward,
    'state', to_jsonb(v_row),
    'today', v_today
  );
end;
$$;

-- 8. games_predict(p_guess) — guess the daily dice roll (1-6) -------------------
create or replace function public.games_predict(p_guess integer)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_roll integer := 1 + floor(random() * 6)::int;
  v_reward integer;
  v_awarded integer := 0;
  v_row record;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;
  if p_guess is null or p_guess < 1 or p_guess > 6 then
    raise exception 'Pick a number from 1 to 6' using errcode = 'P0001';
  end if;

  select reward_points into v_reward
    from public.game_config where feature = 'prediction' and enabled;
  if not found then
    raise exception 'This game is not available right now' using errcode = 'P0001';
  end if;
  v_reward := coalesce(v_reward, 60);
  if v_roll = p_guess then v_awarded := v_reward; end if;

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;

  update public.game_state
     set points = points + v_awarded, prediction_day = v_today, updated_at = now()
   where user_id = v_user and prediction_day is distinct from v_today
   returning * into v_row;

  if not found then
    raise exception 'Prediction already played today — come back tomorrow (UTC)' using errcode = 'P0001';
  end if;

  perform public.games_credit_wallet(v_user, v_awarded);
  insert into public.game_events (user_id, feature, points) values (v_user, 'prediction', v_awarded);
  perform public.games_touch(v_user, v_today);

  select * into v_row from public.game_state where user_id = v_user;

  return jsonb_build_object(
    'roll', v_roll,
    'guess', p_guess,
    'correct', v_roll = p_guess,
    'awarded', v_awarded,
    'state', to_jsonb(v_row),
    'today', v_today
  );
end;
$$;

-- 9. games_tap() — 1 point per tap, 100 energy refilled daily (UTC) -------------
create or replace function public.games_tap()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_row record;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;

  update public.game_state
     set energy = 100, energy_day = v_today, updated_at = now()
   where user_id = v_user and energy_day is distinct from v_today;
  perform public.games_touch(v_user, v_today);

  update public.game_state
     set energy = energy - 1, points = points + 1, updated_at = now()
   where user_id = v_user and energy > 0
   returning * into v_row;

  if not found then
    raise exception 'Out of energy — it refills tomorrow (UTC)' using errcode = 'P0001';
  end if;

  perform public.games_credit_wallet(v_user, 1);
  insert into public.game_events (user_id, feature, points) values (v_user, 'tap', 1);

  return jsonb_build_object(
    'awarded', 1,
    'state', to_jsonb(v_row),
    'today', v_today
  );
end;
$$;

-- 10. games_set_team(p_team) — store the member's chosen team -------------------
create or replace function public.games_set_team(p_team text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_team text := left(trim(coalesce(p_team, '')), 20);
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;
  if v_team = '' then
    raise exception 'Pick a team first' using errcode = 'P0001';
  end if;

  insert into public.game_state (user_id, team) values (v_user, v_team)
  on conflict (user_id) do update set team = excluded.team, updated_at = now();

  return jsonb_build_object('team', v_team);
end;
$$;

-- 11. games_leaderboard(p_limit) — top game scores + the caller's rank ---------
create or replace function public.games_leaderboard(p_limit integer default 10)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 10), 1), 50);
  v_leaders jsonb;
  v_my_points integer := 0;
  v_my_streak integer := 0;
  v_my_rank bigint := 1;
begin
  if v_user is null then
    raise exception 'Please log in' using errcode = '42501';
  end if;

  insert into public.game_state (user_id) values (v_user) on conflict (user_id) do nothing;
  select points, streak into v_my_points, v_my_streak
    from public.game_state where user_id = v_user;

  select coalesce(
    jsonb_agg(to_jsonb(s) order by s.points desc, s.streak desc, s.updated_at asc),
    '[]'::jsonb)
    into v_leaders
    from (
      select user_id, points, streak, team
        from public.game_state
       order by points desc, streak desc, updated_at asc
       limit v_limit
    ) s;

  select count(*) + 1 into v_my_rank
    from public.game_state
   where points > v_my_points
      or (points = v_my_points and user_id <> v_user and updated_at < (select updated_at from public.game_state where user_id = v_user));

  return jsonb_build_object(
    'leaders', v_leaders,
    'me', jsonb_build_object('rank', v_my_rank, 'points', v_my_points, 'streak', v_my_streak)
  );
end;
$$;

-- 12. Permissions ----------------------------------------------------------------
revoke all on function public.games_state() from public, anon;
revoke all on function public.games_claim(text) from public, anon;
revoke all on function public.games_spin() from public, anon;
revoke all on function public.games_quiz_claim(text) from public, anon;
revoke all on function public.games_predict(integer) from public, anon;
revoke all on function public.games_tap() from public, anon;
revoke all on function public.games_set_team(text) from public, anon;
revoke all on function public.games_leaderboard(integer) from public, anon;

grant execute on function public.games_state() to authenticated;
grant execute on function public.games_claim(text) to authenticated;
grant execute on function public.games_spin() to authenticated;
grant execute on function public.games_quiz_claim(text) to authenticated;
grant execute on function public.games_predict(integer) to authenticated;
grant execute on function public.games_tap() to authenticated;
grant execute on function public.games_set_team(text) to authenticated;
grant execute on function public.games_leaderboard(integer) to authenticated;

notify pgrst, 'reload schema';
