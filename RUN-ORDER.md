# FlexFam — Supabase SQL run order

Ye site bina Supabase ke bhi chalti hai (browser-only / localStorage fallback). Server mode chahiye — jahan balances, mining, wallet, escrow sab **Postgres** enforce kare — tab neeche diye gaye SQL scripts **isi order me** Supabase SQL editor me run karo. Har file ek hi baar poori select karke (Ctrl+A) Run karo, individual lines alag mat chalao. **Saari files idempotent hain — dobara run karna safe hai.**

| # | File | Kya banata / karta hai | Depends on |
|---|------|------------------------|------------|
| 1 | [`supabase.sql`](supabase.sql) | `public.admins`, profiles, `public.is_admin()` | — |
| 2 | [`supabase-mining.sql`](supabase-mining.sql) | `public.balances` table, cloud mining (`mining_config`, `mining_plans`, accrual, payouts) | 1 |
| 3 | [`supabase-wallet.sql`](supabase-wallet.sql) | USDT wallet, task marketplace, escrow, `wallet_*` RPCs | 1, 2 |
| 4 | [`supabase-points-import.sql`](supabase-points-import.sql) | *Optional:* `wallet_import_points()` — browser points ko server ledger me import | 1, 2, 3 |
| 5 | [`supabase-campaigns.sql`](supabase-campaigns.sql) | Point campaigns (Add Page → Earn page) server-sync — `market_campaigns` tables + `campaigns_*` RPCs. Iske bina user-posted campaigns sirf poster ke browser me dikhte the | 1, 2, 3 |
| 6 | [`supabase-proof-storage.sql`](supabase-proof-storage.sql) | Proof **screenshot attach** ke liye Storage bucket (`proofs`) + policies (images + short videos, 8 MB) — Task Market aur Earn campaigns dono me file upload; owner "View full proof" me full screenshot dekh sakta hai. **Dobara run karo** (naye extensions add karta hai). Bucket na ho to site compressed screenshot proof me embed kar deti hai — proof kabhi gayab nahi hota | — |
| 8 | [`supabase-campaigns-public.sql`](supabase-campaigns-public.sql) | **Public campaign listing** — demo/offline members ko bhi campaigns dikhti hain (bina login ke read-only listing). Complete karne ke liye real account | 5 |
| 9  | supabase-admin-member-detail.sql | Admin panel: member pe click → uski campaigns + Task Market tasks + completed tasks (points AUR USDT dono ke proofs/screenshot ke saath — `jobSubs`) | admin.html |
| 10 | supabase-campaigns-autoapprove.sql | Campaign auto-approve — proof submit karte hi points turant, owner review nahi | 5 |
| 7 | [`supabase-member-messages.sql`](supabase-member-messages.sql) | **Support message box** — member admin ko message bhej sake (site par 💬 button). Reply member ke dashboard inbox me aata hai. Depends on 1 + `supabase-community.sql` (messages tables) | — |
| 11 | supabase-campaigns-watch.sql | **Watch/View/Read timer earn** — `watch_secs` column + timer-mode campaigns (proof nahi, countdown → instant credit) | 5, 10 |
| 12 | supabase-admin-campaigns.sql | **Admin campaign manager** — admin.html me SAARI campaigns (kisne banayi — name + email), koi bhi edit (title/link/platform/action/payout/watch/pause) ya delete | 1, 5 |
| 13 | supabase-campaigns-limit.sql | **Engagement limit** — "kitne user tak campaign chalegi": Add Page par limit (0 = no limit), full hone par submit reject + "Limit reached ⛔" card, progress X/Y (Earn/Dashboard/Admin). Admin edit me bhi limit | 5, 12 |
| 14 | supabase-daily-streak.sql | **Daily streak — 90 day (TimeBucks style + earn rule)** — roz check-in → USDT (Day 1: $0.001 → Day 90: $5.50, Day 91+ $5.50/day; 9 ranks Rookie→Godlike; miss = reset). **Day 1-10 free, Day 11+ TimeBucks rule:** check-in se pehle window me earning chahiye (Day 11-50 = 24h, Day 51+ = 12h; na ho to streak Day 1 se restart) ($0.02→$5.00 rank ladder; tasks + mining + campaigns + referrals count, streak/deposit/convert nahi). Condition box Day 10 ke baad hi dikhta hai. Dashboard panel + countdown + coin sound; wallet history me "Daily streak" | 3 |
| 15 | supabase-campaign-quota.sql | **Campaign quota** — har platform par max 3 active campaigns per member (Add Page par live counter + submit block; server par post/toggle guard) | 13 |
| 16 | supabase-referral-pyramid.sql | **Referral pyramid** — 3-level referral income (L1 10% / L2 3% / L3 1%) har earning par (campaigns points, tasks/streak/mining USDT); Refer page par pyramid panel + income; wallet history me 'L1/L2/L3 referral income' entries | 3, 5, 13, 14, 15 (sab latest, sabse aakhir) |
| 17 | [`supabase-campaigns-url-fix.sql`](supabase-campaigns-url-fix.sql) | **URL fix** — `ff_normalize_url()` + `campaigns_post` ab link ko khud saaf karta hai (`t.me/x`, `www.foo.com/y`, extra space/zero-width/brackets sab chalte hain). Isse Add Page ka galat "Please enter a valid URL (https://...)" error khatam | 15 |
| 18 | [`supabase-admin-task-runners.sql`](supabase-admin-task-runners.sql) | **Admin task runners list** — admin.html ka naya "⚡ Tasks" section + Members table ka "Tasks running" column: har member ka scorecard (live/paused/total campaigns, posted Task Market tasks, tasks approved + pending proofs — points campaigns AUR USDT Task Market dono taraf se — aur coins spent) bina click kiye dikhta hai. `admin_task_runners()` RPC | 1, 3, 5 |
| 19 | [`supabase-admin-proofs.sql`](supabase-admin-proofs.sql) | **Admin proof review** — USDT Task Market + point campaign proofs ka unified review, View proof, approve/reject | 1, 3, 5 |
| 20 | [`supabase-member-warnings.sql`](supabase-member-warnings.sql) | **Member warnings** — admin warning/final warning, dashboard acknowledgement banner aur inbox message | 1 |
| 21 | [`supabase-post-task-admin.sql`](supabase-post-task-admin.sql) | **Post task quota + admin task manager** — ek member ek category (type) me max **3 live tasks**; Post a Task page par live counter; admin.html ka naya "📝 Posted tasks" section: edit / approve / pause / delete (delete par bacha hua escrow owner ko refund) + har task me **kaun member use run kar raha hai** (worker naam + status — `workers` field); Task Market me jyada reward wali task pehle | 3 |
| 22 | [`supabase-campaigns-top-bid.sql`](supabase-campaigns-top-bid.sql) | **Top bid first** — jis campaign par jyada coin/USDT bid hai wo Earn page par sabse pehle (payout desc, phir newest) | 13 |
| 23 | [`supabase-site-stats.sql`](supabase-site-stats.sql) | **Dashboard site overview** — Visitors today / Registered today ke saath Total views / Total registered / Running tasks / Completed tasks. `site_stats()` aggregate RPC; dono task markets ke live listings aur approved submissions | 1; task totals ke liye 3 + 5 |
| 24 | [`supabase-admin-member-earnings.sql`](supabase-admin-member-earnings.sql) | **Withdrawal review — "How earned"** — every payment row in `admin.html → 💳 Payments` and `admin-payments.html` gets a **🔍 How earned** button: where the member's USDT and coins came from (tasks, streak, referrals, mining, deposits, conversions), a balance check, every past request, who paid them and the full money ledger. One read-only, admins-only function `admin_member_earnings()` — no table, no data change | 1, 2, 3 (#5, #14 and #16 are optional) |
| 25 | [`supabase-withdraw-one-at-a-time.sql`](supabase-withdraw-one-at-a-time.sql) | **One withdrawal at a time** — a member can have only one withdrawal waiting for approval; the next one is accepted after the admin approves it (or rejects it, which returns the money). Adds one check to `wallet_create_withdraw()` — no table, no data change, existing pending requests stay as they are | 1, 2, 3 |
| 26 | [`supabase-hide-completed-tasks.sql`](supabase-hide-completed-tasks.sql) | **Hide completed tasks for the worker** — `campaigns_feed()` omits Add Page campaigns the signed-in member already completed or submitted from `open`, and `jobs_feed()` omits submitted or escrow-exhausted micro-jobs from `open`. Rejected campaign proofs stay visible for retry and owners still see their own campaigns. Idempotent — no table or data change | 1, 3, 5, 21, 22 |
| 27 | [`supabase-quests-badges.sql`](supabase-quests-badges.sql) | **Daily Quests & Profile Badges** — creates `public.quest_claims` + `quests_state()` / `quests_claim()` RPCs for 6 daily quests (UTC midnight reset) and 8 lifetime milestones with unlockable badges. Server-verifies real progress across tasks, campaigns, streaks, mining and referrals, locks `balances` to prevent double-claims, credits points or USDT and logs USDT claims in `wallet_txns`. Idempotent | 1, 2, 3 (optional: 5, 14, 16) |
| 28 | [`supabase-rewards-hub.sql`](supabase-rewards-hub.sql) | **Rewards Hub & Public Showcase Profile** — creates `spin_logs`, `promo_codes`, `promo_redemptions`, `vip_daily_claims`, `leaderboard_claims` + server RPCs for **Lucky Spin / Daily Wheel** (`spin_state`, `spin_play`), **Weekly Leaderboard & Prize Pool** (`leaderboard_state`, `leaderboard_claim`), **Promo / Gift Codes** (`promo_redeem`, `promo_history`, `admin_promo_*`), **VIP Membership Tiers** (`vip_state`, `vip_claim_daily`), and anon-safe **Public Showcase Card** (`public_profile_card`). Idempotent | 1, 2, 3 (optional: 5, 14, 16, 27) |
| 29 | [`supabase-games.sql`](supabase-games.sql) | **Games** — creates `game_config` / `game_state` / `game_events` + server-authoritative RPCs (`games_state`, `games_claim`, `games_spin`, `games_quiz_claim`, `games_predict`, `games_tap`, `games_set_team`, `games_leaderboard`) for daily spin, quiz, mystery box, scratch card, video, dice prediction, join/team/activity/referral bonuses and tap-to-earn (100 energy/day). Direct table writes are revoked so points cannot be forged; rewards credit the shared wallet `balances`. Frontend is `games.html` + `assets/js/games.js` with demo-mode fallback. Idempotent | 1, 2, 3 |

> ⚠️ **Order zaroori hai:** `public.balances` table `supabase-mining.sql` (#2) me banti hai, isliye ye `supabase-wallet.sql` (#3) se **pehle** chalna chahiye. `supabase-points-import.sql` (#4) `wallet_state()` / `wallet_tx()` use karta hai jo `supabase-wallet.sql` (#3) me define hote hain, isliye wo sabse aakhir me.

---

## One withdrawal at a time (#25)

A member can have **only one withdrawal waiting for approval**. While it is pending, `wallet.html → Withdraw` shows that request (amount, payout method, address, what the member receives) instead of the form. Once the admin **approves** it, the form is back and the next withdrawal can be requested — on the next visit to the wallet, or straight away with the card's **Check status** button. A **rejected** request also frees the member: the money returns to the available balance and they can request again.

**On the live server, once:** run the whole [`supabase-withdraw-one-at-a-time.sql`](supabase-withdraw-one-at-a-time.sql) (#25) script in the Supabase SQL Editor. It is idempotent and replaces exactly one function, `wallet_create_withdraw()`, adding one check before a request is created. No table, balance or existing request is touched. It needs #1, #2 and #3.

| Situation | What happens |
|---|---|
| No withdrawal pending | The request is accepted as before (minimum, balance, payout method and address checks are unchanged) |
| One withdrawal pending | Refused: `You already have a withdrawal of $12.46 waiting for approval. You can request the next one after it is approved.` — nothing is locked, no request is created |
| Two requests sent at the same moment (double tap, two tabs, two devices) | Exactly one is accepted. The check runs after the member's balance row is locked, so the second request waits and then sees the first |
| The admin approves or rejects the pending one | The next request is accepted |
| A deposit is pending | Not part of the rule — deposits are never limited, and a pending deposit does not block a withdrawal |
| Withdrawals that were already pending before this file was run | They stay in the queue and are approved / rejected as usual. A member who has several is told `You already have 3 withdrawals ($33.16 in total) waiting for approval…` and can request again once **all** of them are settled |

The rule is enforced **on the server**; the page only shows it nicely. A request sent from an old cached page, another tab or straight to the API gets the same refusal.

**Fresh installs** get the rule from [`supabase-wallet.sql`](supabase-wallet.sql). [`supabase-fix-balance-rounding.sql`](supabase-fix-balance-rounding.sql) carries the same function, so re-running either of them later does not remove the rule.

**Without the migration** the page still hides the form while a withdrawal is pending, and the browser-only (demo) wallet already applies the rule — but only the SQL above makes it impossible to get around.

Regression tests: `node tests/withdraw-one-at-a-time.test.js` (included in the full suite).

---

## Admin: how did a withdrawing member earn? (#24)

When a member asks for a withdrawal, the admin can now see where that money came from **before** approving it. Every row of the payments queue — `admin.html → 💳 Payments` and `admin-payments.html` — has a **🔍 How earned** button; the same breakdown is in every member modal of `admin.html`.

**On the live server, once:** run the whole [`supabase-admin-member-earnings.sql`](supabase-admin-member-earnings.sql) (#24) script in the Supabase SQL Editor. It is idempotent. It adds exactly one function, `admin_member_earnings(p_user, p_request, p_limit)`, and nothing else: no table, no policy, no change to any balance, request or task. It needs #1, #2 and #3; campaigns (#5), daily streak (#14) and the referral pyramid (#16) are optional — their lines simply stay empty without them.

| The admin sees | Real source |
|---|---|
| Request under review + **Approve / Reject** | `pay_requests` |
| USDT in / out by source | `wallet_txns` (tasks, streak, referral, conversions, deposits, escrow, withdrawals), `mining_ledger` (claims, admin edits), `mining_contracts` (rigs paid in USDT) |
| Coins in / out by source | `market_campaign_subs` / `market_campaigns`, coin referral rows and browser imports in `wallet_txns`, mining claims paid in coins, rigs paid in coins |
| **Balance check** | money in − money out compared with `balances.usdt` (the withdrawable balance) |
| Every deposit / withdrawal request | `pay_requests` |
| Who paid this member | approved `job_subs`, grouped by task poster |
| Whose activity paid referral income | referral rows in `wallet_txns`, grouped by invited member and level |
| Money ledger | `wallet_txns` + `mining_ledger` + `mining_contracts`, newest first (300 at first, **Load all** up to 5,000) |

Rows that never moved the spendable balance are **not** counted and are greyed in the ledger: pending / rejected deposits, rejected withdrawals, and the task owner's "Paid … from escrow" notes (that money already left with the escrow row).

The balance check is green when the difference is under 5 cents (purchases compare at cent precision) and red otherwise. Only admins in `public.admins` can call the function; a signed-in member gets `Admins only` and the `anon` role cannot execute it at all.

**Without the migration** the button still works: it opens the request with Approve / Reject and a note that names this file; `admin.html` also lists the latest raw ledger entries.

Regression tests: `node tests/admin-earnings.test.js` (included in the full suite).

---

## Dashboard: daily ke saath total views / registrations / tasks

Dashboard ke **Site activity — real data** card me ab chhe counters hain: **Visitors today, Registered today, Total views, Total registered, Running tasks, Completed tasks**. Mobile par do columns, tablet par teen aur desktop par chhah — sab ek hi section me.

**Live server par ek baar:** [`supabase-site-stats.sql`](supabase-site-stats.sql) (#23) ka poora script Supabase SQL Editor me Run karo. File idempotent hai; existing data delete/update nahi hoti. Task totals ke liye `supabase-wallet.sql` (#3) aur `supabase-campaigns.sql` (#5) installed hone chahiye. Migration ke bina purane daily counters fallback se chalte rahenge; missing totals `—` dikhenge, fake zero nahi.

| Counter | Real source |
|---|---|
| Visitors today | Aaj ke distinct non-empty visitor IDs (`events.vid`) |
| Registered today | Aaj bane `profiles` accounts |
| Total views | Sab recorded `page_view` events (repeat visits included) |
| Total registered | Sab server-registered `profiles` accounts |
| Running tasks | Active points campaigns + active USDT Task Market listings |
| Completed tasks | Dono markets ki approved worker submissions; pending/rejected proofs excluded |

Daily boundary **UTC midnight** hai (browser timezone nahi). Counts page load par, visible tab me har 60 seconds par, tab wapas visible hone par aur Refresh button se update hote hain. Campaign sync ke baad bhi refresh hota hai. Sirf signed-in server accounts aggregate counts dekh sakte hain; demo/localStorage activity site totals me mix nahi hoti. Network error par last successful snapshot clearly labelled rehta hai.

Regression tests: `node tests/site-stats.test.js` (full suite me included).

---

## 🧾 Proof: typed text + screenshot (2026-11 update)

Worker ko ab **dono option hamesha milte hain** — `tasks.html` (USDT Task Market) aur `earn.html` (point campaigns) dono me:

`post-task.html` me poster ko bhi **dono** milte hain: `#j-proof` typing box (proof instructions) aur `#j-proof-file` example screenshot attach. Example worker ko task modal me "Example screenshot from the buyer" ke taur par dikhta hai (aur admin edit me preserve hota hai).

| Option | Field | Kahan save |
|---|---|---|
| ✍️ Typed text (multi-line) | `#jm-proof` / `#cm-text` — textarea | `proof` column ki pehli lines |
| 🔗 Proof link (optional) | `#jm-link` / `#cm-proof` | `🔗 Proof link: <url>` line |
| 📎 Screenshot / short video | `#jm-file` / `#cm-file` — file attach | `📎 Screenshot: <url>` line |
| 📝 Note | note textarea | `note` column (alag) |

Sab ek hi submission me jaate hain, koi overwrite nahi hota. `post-task.html` ka "Proof workers must submit" ab ek bada typing box hai jisme poster likhta hai ki worker kya proof bheje.

**Dekhne wale:**

* **Task poster** — `my-tasks.html → 👁 View proof` me typed text, link, note aur full-size screenshot ek card me; naya **All submissions & proofs** panel me approve/reject ke baad bhi proof dikhta hai.
* **Admin** — `admin.html → 🧾 Proofs` (pending/approved/rejected filters), `admin-payments.html` ke dono pending-proof tables, aur member detail modal me **View full proof** lightbox.
* **Worker** — `tasks.html → My submissions` aur `dashboard.html → Pending campaign proofs` me apna proof + thumbnail.
* Shared helper [`assets/js/proof.js`](assets/js/proof.js) purane `"text | https://...png"` proofs, plain URLs, data URLs aur naye marker wale proofs — sab parse karta hai. XSS-safe (sab text escape hota hai), aur data URL ko raw view me `[embedded screenshot]` se mask karta hai.

**Server mode me live karne ke liye (ek baar, idempotent):**

1. [`supabase-proof-storage.sql`](supabase-proof-storage.sql) (#6) **dobara run karo** — bucket me `avif / bmp / mp4 / webm / mov` extensions aur 8 MB limit add hoti hai. Ye bucket full-quality screenshots ke liye hai.
2. Agar task poster ko **reviewed (approved/rejected) proofs bhi** `All submissions` me dikhane hain: [`supabase-wallet.sql`](supabase-wallet.sql) (#3) aur [`supabase-post-task-admin.sql`](supabase-post-task-admin.sql) (#21) **dono dobara run karo** — `jobs_feed()` me naya `history` key add hota hai. Ye na karne par bhi page chalta hai (sirf pending proofs dikhte hain).

> Koi naya table/column nahi chahiye: text, link aur screenshot sab existing `proof TEXT` column me human-readable lines me rehte hain, isliye purane data safe hain aur admin SQL editor me bhi proof padha ja sakta hai. Agar Storage bucket abhi run nahi hua hai ya network offline hai, to site screenshot ko canvas se chhota karke proof ke andar embed kar deti hai — buyer/admin ko screenshot phir bhi dikhta hai.

Tests: `npm test` me [`tests/proof.test.js`](tests/proof.test.js) — build/parse, legacy proofs, XSS, poster modal, history panel aur admin queue ka end-to-end local flow.

---

## Daily streak earn rule live karne ke liye (TimeBucks rule update)

Day 11+ par **check-in se pehle earning window** (`streak_earn_req` ladder + `streak_earn_window_hrs` 24h/12h + `streak_earned_window` check + Dashboard condition box). Earning poori na ho aur check-in kare to **streak Day 1 se restart** hota hai deploy karne ke liye, Supabase SQL editor me **isi order me dobara run karo** (dono idempotent hain, data safe):

1. [`supabase-daily-streak.sql`](supabase-daily-streak.sql) (#14) — earn ladder + window check + `streak_state`/`streak_claim` update (adds `daily_streaks.last_claim_at`)
2. [`supabase-referral-pyramid.sql`](supabase-referral-pyramid.sql) (#16) — `streak_claim()` ki earn-rule wali copy (ye file claim ko overwrite karti hai, isliye #14 ke baad chalana **zaroori** hai warna rule bypass ho jayega)

Ladder: Day 1-10 free · 11-20 $0.02 · 21-30 $0.05 · 31-40 $0.10 · 41-50 $0.20 · 51-60 $0.40 · 61-70 $0.80 · 71-80 $1.50 · 81-90 $3.00 · 91+ $5.00. Count hota hai: tasks + mining claims + campaigns (points→USDT) + referrals. Window: Day 11-50 = last 24h · Day 51+ = last 12h, pichle check-in ke baad se (is se pehle ki earning nahi ginti). Streak bonus khud, deposits aur converts count nahi hote.

Restart rule: check-in ke time earning window me requirement poori na ho → `streak_claim` `ok:false, reset:true` return karta hai, streak 0 (agla check-in Day 1), koi reward nahi.

---

## Cloud mining ke naye numbers live karne ke liye (2026 update)

Latest mining changes — global gross rate **0.00105**, **+20% invest boost** ($10+ purchase wale contracts pe permanent), aur naye **Emerald ($10), Diamond (6 TH/s) aur Quantum (12 TH/s)** plans — front-end (`assets/js/mining.js`) me included hain. Diamond/Quantum ki estimated earning $5/day se aage jaati hai.

**Server mode** me ye numbers Postgres se aate hain, isliye deploy/merge ke baad ek baar [`supabase-mining.sql`](supabase-mining.sql) (#2) **dobara run karo**. Wo purane installs ko safely upgrade karta hai, naye plan rows add karta hai, aur agar rate abhi kisi purane shipped default par hai tabhi usko badalta hai. Admin ka custom rate overwrite nahi hota:

```sql
alter table public.mining_config add column if not exists invest_boost_min_usd numeric not null default 10;
alter table public.mining_config add column if not exists invest_boost_pct     numeric not null default 20;
update public.mining_config
   set usd_per_ghs_day = 0.00105, updated_at = now()
 where id = 1 and usd_per_ghs_day in (0.000826, 0.00095);
```

---

## Admin panel: member coin activity + payments (2026-09 update)

`admin.html` ab in-panel **payments approve/reject**, har member ke **coins**, aur email click karke **coin activity + coin editor** dikhata hai. Ye sab server RPCs (`wallet_admin_queue`, `wallet_admin_settle`, `mining_admin_adjust`) aur admin read policies par chalta hai. Naye feature use karne se pehle migrations ko latest version par lao:

1. [`supabase.sql`](supabase.sql) (#1) — pehle se run hai to skip kar sakte ho
2. [`supabase-mining.sql`](supabase-mining.sql) (#2) — **dobara run karo** (naye `admins read all mining accounts` / `admins read all mining logs` policies add karta hai)
3. [`supabase-wallet.sql`](supabase-wallet.sql) (#3) — **dobara run karo** (payment queue + settle RPCs)

Saari files idempotent hain — dobara run karne se data delete nahi hota. Agar in-panel kisi section me "run the migration" wala warning dikhe, iska matlab corresponding file abhi run nahi hui.

---

## Referral free rig + messages + coin editor (2026-09 update)

Naya file: [`supabase-community.sql`](supabase-community.sql) — ise **#4 ke baad, sabse aakhir me** ek baar run karo (idempotent hai).

| # | File | Kya add karta hai |
|---|------|-------------------|
| 5 | [`supabase-community.sql`](supabase-community.sql) | `referral_codes` / `referrals` + `referral_stats()`, free rig ka referral gate (`mining_buy_plan` update), `messages` + `message_reads` (`messages_admin_send`, `messages_admin_recent`, `messages_inbox`, `messages_mark_read`), aur `mining_admin_set()` (exact coin/USDT value) |

Kya badla:

* **Free Starter Rig ab referral se unlock hota hai.** Pehle sabko milta tha; ab har **successful signup** (koi aapke `signup.html?ref=FF-XXXXXXXX` link se account banata hai) ek free rig unlock karta hai. Sirf link click karne se kuch nahi hota.
* Free rig ka output thoda badha diya: **30 GH/s / 7 din → 60 GH/s / 10 din**.
* **Messages:** admin panel se poore members ko **broadcast** ya kisi ek member ko **direct message** bhejo. Member ko wo dashboard ke "Messages" panel me dikhta hai, unread badge ke saath.
* **Admin coin editor:** ab `± Add / subtract` ke saath `= Set exact value` mode bhi hai, aur coins pe galat `$` sign nahi lagta (coins = coins, USDT = USDT alag dikhte hain).
* Dashboard se **Quick earning modes** panel hata diya, **Recent activity** ab points + wallet + mining sab merge karke dikhata hai, aur **"Site today — real data"** card page ke sabse neeche chala gaya hai.

> Bina Supabase ke bhi sab kaam karta hai (browser-only fallback): referrals `ff_referrals` me, messages `ff_messages` me local store hote hain.

---

## Fix: UPI withdraw — "invalid regular expression: invalid repetition count(s)"

`wallet_request_withdraw()` me UPI ID validate karne wala regex `{2,256}` use kar raha tha. **Postgres regex me repetition count 255 se zyada nahi ho sakta**, isliye har UPI withdrawal pe ye error aata tha. Ab wo `{2,255}` hai (UPI ID waise bhi itni lambi hoti hi nahi).

Fix live karne ke liye [`supabase-wallet.sql`](supabase-wallet.sql) ko **ek baar dobara run karo** (idempotent hai, data safe rehta hai).

---

## UPI deposit + withdraw live (2026-09)

UPI ab **deposit aur withdraw dono** me enabled hai.

* **Deposit UPI ID:** `ravanyt001-2@okaxis`
* **QR:** `assets/img/deposit-upi-qr.png` — standard UPI intent URI (`upi://pay?pa=ravanyt001-2@okaxis&pn=FlexFam&cu=INR`), GPay / PhonePe / Paytm / BHIM sab me scan hota hai
* Deposit form UPI choose karne par TXID ki jagah **UTR / reference number** maangta hai, aur warning list bhi UPI wali dikhati hai
* Withdraw pehle se UPI support karta tha — wahan member apni khud ki UPI ID daalta hai

Server pe live karne ke liye [`supabase-wallet.sql`](supabase-wallet.sql) **ek baar dobara run karo** (`wallet_networks` ka UPI row update ho jayega + UTR wala error message).

---

## Admin "kaun activity kar raha hai" + USDT → Points (2026-09)

### 1. Recent events me member ka naam
`events` table me ab do naye columns hain — `email` aur `user_name`. Logged-in member ka event uske naam/email ke saath record hota hai; signed-out visitor sirf anonymous visitor id dikhata hai (privacy same rehti hai).

Admin panel me:
* **Recent events** table me naya **"Who"** column — member ka naam click karke seedha uska coin activity + coin editor modal khul jata hai
* **Referrers** panel (jo khali tha) ki jagah ab **"Most active members"** — kaun sabse zyada use kar raha hai, event count ke saath

Run karo: [`supabase.sql`](supabase.sql) **dobara** (sirf `alter table ... add column if not exists` add karta hai, data safe).

### 2. USDT → Points (reverse convert)
Wallet ka "Points → USDT" tab ab **"Convert"** hai, jisme dono direction ka toggle hai:
* **Points → USDT** (pehle wala)
* **USDT → Points** — naya. Same rate, koi fee nahi, minimum $1. Isse member apne USDT se campaigns fund kar sakta hai, task workers ko pay kar sakta hai ya mining hashrate khareed sakta hai.

Run karo: [`supabase-wallet.sql`](supabase-wallet.sql) **dobara** (naya `wallet_convert_usdt()` RPC + `min_usdt_convert` config column).

Agar sirf ye exact error aa raha ho — **“Could not find the function public.wallet_convert_usdt(p_amount) in the schema cache”** — to chhota focused hotfix [`supabase-wallet-convert-usdt-fix.sql`](supabase-wallet-convert-usdt-fix.sql) SQL Editor me poora run kar sakte ho. Ye missing function + permission install karke PostgREST schema cache turant reload karta hai; balances ya transaction data reset nahi hota.

---

## Message box: "msg cut ja raha hai" → tap karke poora message (2026-11 update)

Pehle bell notifications 2 line me, dashboard inbox aur admin message log narrow table cell me **cut** ho jaate the aur poora padhne ka koi option nahi tha. Ab sab message surfaces par **tap/click (ya keyboard se Enter/Space)** karne par ek bada **Full message** modal khulta hai:

* 🔔 **Bell notifications** — `.bi-body` ab 3-line preview + "👆 Tap to read full message"; kholne par sirf wahi notification read hoti hai (`bell_mark_read`).
* 📥 **Dashboard → Messages** — har row clickable; full view me **poora title + body**, line breaks, wrapping, sender/audience/date. Kholne par **sirf usi message** ka read flag set hota hai — "Mark all read" button waise hi kaam karta hai.
* 💬 **Support 💬 box** — "Your recent messages" ke items tap karne par poora message; text `pre-wrap` + `overflow-wrap:anywhere` se kabhi side me nahi kata.
* 📋 **Admin → Messages → Inbox / Sent** — poora `<tr>` clickable, cells me `overflow:visible` + `text-overflow:clip`, log height 240px → 460px.

Shared component [`assets/js/message-view.js`](assets/js/message-view.js) (`window.FFMessage`) sab pages par [`assets/js/bell.js`](assets/js/bell.js) se pehle load hota hai, kisi `FF`/Supabase API par depend nahi karta, sab text **escape** karta hai, links readable rehte hain, aur Escape / backdrop / Close button se band hota hai. Mobile touch + keyboard dono supported.

**Server mode me live karne ke liye (optional but recommended):** [`supabase-community.sql`](supabase-community.sql) **ek baar dobara run karo** — isme naya `messages_mark_one_read(uuid)` RPC add hua hai (sirf khola hua message read mark karta hai). Ye file idempotent hai, data safe. RPC na ho to bhi site chalati hai: read flag browser/local fallback me save hota hai aur page crash nahi karta. Bell ke liye [`supabase-notifications.sql`](supabase-notifications.sql) pehle se hi `bell_mark_read(p_ids)` provide karta hai — koi naya table/column nahi chahiye.

Tests: `npm test` me [`tests/messages.test.js`](tests/messages.test.js) — shared modal runtime (long text, newlines, XSS, Escape/Enter), dashboard inbox tap + per-message read + "Mark all read", aur sab 4 surfaces ki wiring. Proof flow (`tests/proof.test.js`) bhi unchanged pass rehta hai.

---

## Fix: "Need $1.20 USDT — you have $1.20" + fully English copy (2026-11)

**Symptom.** Buying hashrate (or withdrawing, converting or posting a task) failed with
`Need $1.20 USDT — you have $1.20`, even though the wallet clearly showed the full amount.
The admin error log collected these as `app_error` rows on `mining.html` / `tasks.html`.

**Cause.** Balances are stored with up to 8 decimals (for example `1.1996`) while every page
shows them rounded to 2 (`$1.20`). The server compared the raw numbers with a strict `<`,
so the purchase was rejected — and because the error message rounded both sides, it printed
the same amount twice. On the task page the same proof check also answered in Hinglish
("Proof thoda detail me likho…").

**Fix.** Every money check now compares **cent precision** (what the member actually sees) and
the debit is clamped at zero, so the sub-cent difference is absorbed instead of leaving a
negative balance. The error text now reads e.g. `Need $5.00 USDT — you have $1.18. Deposit or
convert points first.` The proof message is `Please describe your proof in more detail — at
least 6 characters`, and **all user-facing copy across the site is now English**.

**Run once on the live database.**
[`supabase-fix-balance-rounding.sql`](supabase-fix-balance-rounding.sql) in the Supabase SQL
editor. It only contains `create or replace` for the five affected functions
(`mining_charge`, `wallet_create_withdraw`, `wallet_convert_usdt`, `jobs_post`,
`admin_jobs_update`), so it is idempotent and never touches wallet data. The same fixes are
already committed in [`supabase-mining.sql`](supabase-mining.sql),
[`supabase-wallet.sql`](supabase-wallet.sql) and
[`supabase-post-task-admin.sql`](supabase-post-task-admin.sql) for fresh installs.

**No SQL access?** The browser-side engine ([`assets/js/wallet.js`](assets/js/wallet.js),
[`assets/js/mining.js`](assets/js/mining.js)) already uses the new rule, so local/demo mode is
fixed immediately; server mode needs the SQL above.

**Tests.** `npm test` now also runs [`tests/money-rounding.test.js`](tests/money-rounding.test.js):
cent-precision helpers, buying a rig / withdrawing / converting / posting a task with a balance
that only *displays* as the exact price, the SQL guards, and a scan that fails the build if
Hinglish copy ever comes back to any page.

## Support Tickets

Run `supabase-support-tickets.sql` after `supabase.sql` (requires `public.is_admin()`).
This creates private ticket/reply tables, RLS, and authenticated RPCs.
Members use `support.html`; admins open the same page via Admin → Support tickets.
Admin privileges are verified on the server, never inferred from a browser email.
Only admins change status; resolved tickets are read-only for members.
The page displays up to 200 latest tickets per status. Click Refresh for new replies.
Demo/offline mode never pretends to send support requests. No bell notifications are added.

## Proof-free Earn Points campaigns

Run `supabase-campaign-click-7s.sql` LAST, after campaign limit and referral migrations.
All campaign platforms/actions now use `campaigns_start` and a fixed seven-second server wait
before `campaigns_submit_proof` auto-credits. Legacy proof parameters are ignored, but no claim
can bypass the start/wait requirement. Existing completed/pending submissions remain intact.
Task Market job proofs are unchanged. Visits do not verify follows or subscriptions.

## Mining rate reduction (10%)
Run `supabase-mining-rate-reduction.sql` after mining setup. It settles existing accounts at the old rate before changing 0.00105 to 0.000945, preserves balances, and is idempotent.

## Task trust tools
Run `supabase-task-tools.sql` after all existing wallet/job migrations. Adds private server-backed saved tasks, approved-job ratings, rejected-job appeals, safety reports and owner-only Task Market performance totals. New page: `task-tools.html`; staff enter via Admin → Task disputes & safety reports. This migration is a one-time installation, not a repeatable seed.

Disputes deliberately never transfer funds: staff can uphold or reopen a rejected submission only when the original task still has funded slots. A reopened proof follows existing approval/payment checks. Cancelled/completed/unfunded tasks require manual Support resolution. One appeal and one immutable rating per participant/submission. Safety matching is a limited English credential-request heuristic, not comprehensive moderation; review reports manually. Performance covers Task Market jobs, not points campaigns. Browser/demo mutations are not simulated.

## Corrections, worker portfolios and reservations
After `supabase-task-tools.sql` and all prior jobs migrations, run `supabase-task-workflow.sql` once. It creates RPC-only tables with RLS and replaces no wallet functions. Deploy the matching frontend together; Start task requires the reservation RPC (no fabricated demo/offline reservations).

- Pending proofs may receive up to three correction rounds from their poster. They stay pending, retain a capacity slot, and cannot be approved while awaiting correction. The worker resubmits text/link/screenshot in Task Workspace; ordinary payment approval is unchanged. Rejection remains available.
- Reservations last 15 minutes, max two per user, never extend when reopened, may be released from Workspace, and are consumed on submission. Expiry is checked by the server; no scheduled job is needed. Both pending submissions and active holds consume funded capacity; old clients cannot submit through held slots. Reservations do not stop a poster cancelling a task and are not a payment guarantee.
- Portfolios are unpublished by default. An opt-in HTTPS work-sample link, headline, bio, aggregate ratings and approved task count are publicly readable. No proof, email, private task title or money totals are returned. Users must have permission to publish their samples; external links are unverified. Unpublish stops future API access, not previously saved copies.
- New UI: `task-workflow.html`; public links use `?worker=UUID`. Staff continue normal admin approval; corrections are requested by the poster.
- Live deployment and multi-user transactional smoke tests must be completed before release. Static tests are not a substitute for live authorization/concurrency tests.

## Signup engine guard and announcement signup cutoff
Deploy `supabase-announcements-signup-cutoff.sql` after community and notifications setup (rerunnable). It filters broadcasts using `auth.users.created_at` in inbox, bell items/unread counts and read-marking RPCs, and aligns the member SELECT policy. DMs remain available regardless of timestamp, and the separate admin-read policy/history is unchanged. No messages or notifications are deleted. Deposit/withdrawal notifications and wallet functions are unchanged.

The browser fallback uses member `joined`, synchronized from Supabase Auth on signup/login; legacy local members without a timestamp retain their history. Signup now uses a guarded page initializer: if main.js failed to load, it shows a reload action and blocks form submission instead of throwing `FF is not defined` (or submitting credentials through the form's default GET). Engine-load/network failure cannot be guaranteed recoverable without reloading. Updated main.js asset URLs invalidate stale browser caches. Live network failure cause has not been independently established.

## Campaign platform link validation
Run `supabase-campaign-platform-links.sql` after campaign URL normalization and all prior campaign migrations. It adds a rerunnable trigger on campaign INSERT and URL/platform edits, independent of the campaigns_post RPC version. Deploy together with the Add Page frontend. Existing campaigns are not rewritten or removed, and unrelated status/payout edits do not trigger validation. Social links must match an explicit host/alias or its subdomains; Website Visits accepts general normalized HTTP(S) URLs. Userinfo is rejected. Host matching does not verify account ownership, content, external redirects or whether a shortened URL eventually leads to the advertised platform. This migration has not been applied to the live database by adding the file.

## Daily Top Task Leaders (Dashboard)
Run `supabase-daily-task-leaders.sql` after wallet/tasks setup, then deploy dashboard assets. Read-only authenticated RPC: ranks approved Task Market USDT rewards by review/approval timestamp within the UTC calendar day. Ties: approved count descending, then stable worker UUID order. Top 6 shown initially; View All expands up to 50. No pending earnings, campaign points, deposits, mining or bonuses are counted; no cash prize is created. Only short FF member aliases are returned (no email/full UUID). Staff still control task approvals. Existing weekly leaderboard is unchanged. Missing RPC, offline/demo and network errors do not invent rankings. Live database deployment and data validation are still required.

### Deployment record: platform validation & daily leaders
Both migrations were applied successfully to the configured FlexFam project (`ekrqtlbwaotgdtrpqhrc`) through Supabase: `campaign_platform_link_validation` and `daily_top_task_leaders`. Live checks passed for valid YouTube/Twitter aliases, wrong-site/spoof/userinfo rejection, Website Visits, trigger installation and authenticated-only daily RPC permissions. A rollback-only member-context read returned a valid bounded leaderboard and UTC reset; there were zero qualifying approved-task earners for the database's current day at verification. No balances, rewards or existing campaign rows were changed. Frontend deployment remains separate. Prior migration instructions above describe setup; these two migrations are no longer pending on this project. No other historical pending migrations were applied in this operation.

### Updated policy: warning-only campaign mismatches and voluntary flags
The later user decision supersedes blocking: Add Page warns for a platform/link mismatch but allows launch; malformed URLs remain invalid. Admin campaign rows recompute and display “Platform/link mismatch” from actual URL/platform values, including older mismatched campaigns. Apply `supabase-campaign-warning-only.sql` after any older platform-validation migration to remove blocking. Both the base guard source and follow-up migration are non-blocking. Client/admin warnings are not a moderation approval or verified destination check.

Apply `supabase-member-countries.sql` before the updated daily leaders migration. Dashboard and Task Workspace offer optional country selection; selection is explicitly public on leaderboards, self-reported and removable via Not shared. Country is never guessed from IP. Invalid/absent codes render 🌐, and private country rows are RPC-only with RLS. Public portfolio views do not show the settings editor.

Live deployment: `campaign_platform_mismatch_warning_only`, `optional_member_country_flags`, and `daily_task_leader_country_flags` applied successfully to the configured FlexFam project. Rollback-only authenticated-role smoke checks passed for country save/read, invalid-code rejection, removal and daily RPC execution. No permanent user country choices were made by tests. Frontend still requires merge/deployment.

## Ask for country once, including signup
Run `supabase-country-once-signup.sql` after country preferences. Existing country rows count as answered; a nullable country row now records Prefer not to share instead of deleting the answer. `member_country_status` returns account-level completion. Dashboard/Task Workspace hide the entire country control after a saved choice, including on another device; failed saves do not hide it. The RPC still permits privacy updates if a future account-settings surface is added.

Signup asks for a country or Prefer not to share and passes `country_code` in Auth signup metadata. An AFTER INSERT Auth trigger stores the answer without requiring a login session/email confirmation. It runs only for new accounts (metadata changes do not silently change the country). Invalid/unrecognized metadata is ignored without blocking account creation, and missing metadata leaves the one-time prompt available. Public portfolio pages never show the prompt. Local-only signup records the choice locally, without claiming server persistence.

Live: `country_once_at_signup` applied to the configured FlexFam Supabase project. Rollback-only authenticated checks passed for selected-country completion and private-choice completion. No permanent member preference changes were made by these smoke tests. Frontend deployment remains pending.

## Bulk Task Posting
New page `bulk-tasks.html`, linked from Post a Task. Run `supabase-bulk-tasks.sql` once after all current jobs/wallet migrations. It adds an authenticated-only atomic wrapper around the installed `jobs_post` and an RPC-only idempotency table protected by RLS. Existing wallet functions are not replaced. At most 10 tasks / 200 KB per batch; installed category limits, minimum rewards, safety triggers and per-task posting rules remain in force. The wrapper checks exact aggregate funds including per-task fees and verifies the preview total before posting; any task failure rolls back all tasks, ledger entries and balance changes. Existing single-task posting behavior is unchanged.

Drafts, duplicate/remove controls, budget/fee preview and final confirmation are provided. A request ID and frozen payload are retained in per-user sessionStorage before publishing; unknown outcomes can only retry that same request. Successful retries do not charge twice. Definite server failures permit draft editing. Do not manually clear an unconfirmed request or post it in another tab before reconciling My Tasks/wallet. Bulk mode requires a server account and HTTPS browser; it does not simulate escrow offline. Screenshot file uploads are not included; proof instructions can contain an HTTPS sample link. Configuration changes can require a reload/re-preview.

Backend migration has not been deployed by adding these files. Live rollback, idempotency and multi-user financial/concurrency smoke tests are required before production rollout.

## Games backend v2 (supabase-games-v2.sql)
Run after `supabase-games.sql` and after the referral migration that created `public.referrals`. Applied live to the configured FlexFam Supabase project as migration `flexfam_games_backend_v2` on 30 Dec 2026 and verified in the database. Adds storage for Luck Number, Virtual Pet, Treasure Map, Birthday Bonus, Fam Wall, Meme Contest and Sunday Giveaway: extra `game_state` columns, `fam_wall_posts`, `meme_entries`, `meme_votes`, `giveaway_entries`, six new `game_config` rows (20 total), the public `leaderboard` view, `claim_daily_reward`, and the `touch_updated_at` trigger. The existing `games_*` RPCs are unchanged and remain the games page server path; the extra features still run in local demo mode until wired to these tables. The live `referrals` table uses `referred_user`/`referrer_user` columns, so the v2 referrals policies in this file use those names (its create-table statement is a no-op there). Privilege note: v2 adds client insert/update policies on `game_state`, but the authenticated role still has SELECT-only table privileges from the games backend hardening, so direct client writes stay denied at the privilege level.

## Games v3 lower rates (supabase-games-v3-lower-rates.sql)
Run after `supabase-games-v2.sql`. Applied live to the configured FlexFam Supabase project as migration `games_v3_lower_rates` on 31 Dec 2026 and verified in the database. Updates only `public.game_config`: reward_points lowered by roughly 70-80% for spin (10), referral (25), quiz (8), join (10), prediction (15), mystery (20), team (10), video (5), scratch (10), luck (15), pet (5), treasure (4), birthday (50), famwall (3) and meme (100). Tap stays at 1 point with settings merged to energy_max 200, refill_per_min 5, combo_bonus 50 and watch_refill_energy 25. No existing user points were changed. Note: actual spin prizes are hardcoded in the `games_spin` RPC and the frontend wheel (10/20/30/50/80/120), so this config patch does not change wheel payouts, and guest/demo-mode frontend rates are unchanged until synced separately.

## Games v4 permissions fix (supabase-games-v4-fix-permissions.sql)
Run after `supabase-games-v2.sql`. Applied live to the configured FlexFam Supabase project as migration `games_v4_fix_permissions` on 31 Dec 2026 and verified in the database. Fixes the "permission denied for table game_state" errors from the logged-in direct-REST games page: `authenticated` now has SELECT/INSERT/UPDATE on `game_state` (anon revoked) with own-row RLS policies scoped to authenticated, plus explicit grants on `fam_wall_posts`, `meme_entries`, `meme_votes`, `referrals`, `giveaway_entries` and the `leaderboard` view, sequence usage for authenticated, and `claim_daily_reward` kept authenticated-only. Security note (accepted 31 Dec 2026): direct client updates to the caller's own `game_state` row are trusted by design (tap increments, activity streak, feature-state sync), so a logged-in user can set their own points via a direct PATCH. Revisit by moving client-side point increments back to server RPCs.
