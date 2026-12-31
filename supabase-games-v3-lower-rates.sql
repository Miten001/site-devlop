-- FlexFam Games v3: lower earning rates (~70-80% cut). Run AFTER v2.
-- Idempotent: safe to run again. Updates game_config only; no user points changed.
update public.game_config set reward_points = case feature
  when 'spin' then 10 when 'referral' then 25 when 'quiz' then 8
  when 'join' then 10 when 'prediction' then 15 when 'tap' then 1
  when 'mystery' then 20 when 'team' then 10 when 'video' then 5
  when 'scratch' then 10 when 'luck' then 15 when 'pet' then 5
  when 'treasure' then 4 when 'birthday' then 50 when 'famwall' then 3
  when 'meme' then 100 else reward_points end
where feature in ('spin','referral','quiz','join','prediction','tap','mystery','team','video','scratch','luck','pet','treasure','birthday','famwall','meme');
update public.game_config set settings = settings || '{"energy_max":200,"refill_per_min":5,"combo_target":300,"combo_bonus":50,"daily_tap_limit":2000,"watch_refill_energy":25,"watch_refills_per_day":3}'::jsonb where feature='tap';
select feature, reward_points, settings from public.game_config order by feature;
