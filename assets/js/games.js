/* ============================================================
   FlexFam — Games Engine
   Server-authoritative when Supabase (supabase-games.sql) is
   live; falls back cleanly to local simulation in demo/offline
   mode. Local wins also credit the member's browser points via
   FF.awardCredits so the header balance moves everywhere.
   Keep PRIZES/WEIGHTS and quiz answers in sync with the SQL.
   ============================================================ */
(function () {
  if (!window.FF) return;
  const FF = window.FF;
  const store = FF.store;

  const PRIZES = [10, 20, 30, 50, 80, 120];
  const WEIGHTS = [30, 25, 20, 12, 8, 5];
  const DEFAULT_CFG = {
    spin: 50, quiz: 30, mystery: 80, scratch: 45, video: 25,
    join: 40, team: 50, activity: 0, referral: 100, prediction: 60, tap: 1
  };
  const DAILY = ["spin", "quiz", "mystery", "scratch", "video", "join", "team", "activity", "prediction"];

  /* Quiz bank — answers must match games_quiz_claim() in supabase-games.sql.
     Question index = UTC day-of-year % 5. */
  const QUESTIONS = [
    { q: "What is the capital of France?", options: ["London", "Paris", "Rome"], answer: "Paris" },
    { q: "Which planet is known as the Red Planet?", options: ["Venus", "Jupiter", "Mars"], answer: "Mars" },
    { q: "How many minutes are there in 2 hours?", options: ["60", "90", "120"], answer: "120" },
    { q: "What is the chemical symbol for water?", options: ["CO2", "H2O", "O2"], answer: "H2O" },
    { q: "Which is the largest ocean on Earth?", options: ["Atlantic", "Indian", "Pacific"], answer: "Pacific" }
  ];

  const LEVELS = [
    { min: 0, name: "Bronze" },
    { min: 200, name: "Silver" },
    { min: 500, name: "Gold" },
    { min: 1000, name: "Platinum" },
    { min: 2500, name: "Diamond" },
    { min: 5000, name: "Flex God" }
  ];

  function levelFor(points) {
    const p = Number(points || 0);
    let cur = LEVELS[0], next = null;
    for (let i = 0; i < LEVELS.length; i++) {
      if (p >= LEVELS[i].min) cur = LEVELS[i];
      if (LEVELS[i].min > p) { next = LEVELS[i]; break; }
    }
    return { name: cur.name, min: cur.min, next: next ? next.name : null, nextMin: next ? next.min : null };
  }

  function todayKey() {
    return new Date().toISOString().slice(0, 10);
  }
  function yesterdayKey() {
    return new Date(Date.now() - 86400000).toISOString().slice(0, 10);
  }
  function dayIndex() {
    const d = new Date();
    const start = Date.UTC(d.getUTCFullYear(), 0, 0);
    const today = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate());
    return Math.floor((today - start) / 86400000) % QUESTIONS.length;
  }
  function playerEmail() {
    const u = FF.currentUser && FF.currentUser();
    return (u && u.email) || "guest";
  }
  function isMissingRpc(err) {
    return /could not find the function|PGRST202|schema cache/i.test(String((err && err.message) || err));
  }
  function refreshWallet() {
    if (FF.W && FF.W.api && FF.W.api.wallet) FF.W.api.wallet().catch(function () {});
  }

  /* ---------------- local (browser/demo) state ---------------- */
  function loadLocal() {
    const all = store.get("ff_games_v1", {}) || {};
    const key = playerEmail();
    let s = all[key];
    if (!s || typeof s !== "object") {
      s = { points: 0, energy: 100, energyDay: todayKey(), streak: 0, lastDay: null, team: null, referralDone: false, claims: {} };
    }
    if (!s.claims) s.claims = {};
    if (s.energyDay !== todayKey()) { s.energy = 100; s.energyDay = todayKey(); }
    return s;
  }
  function saveLocal(s) {
    const all = store.get("ff_games_v1", {}) || {};
    all[playerEmail()] = s;
    store.set("ff_games_v1", all);
  }
  function touchStreak(s) {
    const t = todayKey();
    if (s.lastDay === t) return;
    s.streak = s.lastDay === yesterdayKey() ? (Number(s.streak || 0) + 1) : 1;
    s.lastDay = t;
  }
  function awardLocal(s, pts, label) {
    s.points = Number(s.points || 0) + Number(pts || 0);
    touchStreak(s);
    if (pts > 0 && playerEmail() !== "guest" && FF.awardCredits) {
      try { FF.awardCredits(playerEmail(), Number(pts), "Games: " + label); } catch (e) {}
    }
  }
  function localConfig() {
    const cfg = {};
    Object.keys(DEFAULT_CFG).forEach(function (k) { cfg[k] = { enabled: true, points: DEFAULT_CFG[k] }; });
    return cfg;
  }
  function localView() {
    const s = loadLocal();
    const t = todayKey();
    const claimed = {};
    DAILY.forEach(function (f) { claimed[f] = s.claims[f] === t; });
    claimed.referral = !!s.referralDone;
    return {
      mode: sqlMissing ? "local-sqlmissing" : "local",
      points: Number(s.points || 0),
      energy: Number(s.energy == null ? 100 : s.energy),
      streak: Number(s.streak || 0),
      team: s.team || null,
      referralCode: null,
      claimed: claimed,
      config: localConfig(),
      today: t
    };
  }
  function cfgPoints(view, feature) {
    const c = view && view.config && view.config[feature];
    if (c && typeof c === "object") return Number(c.points || 0);
    return Number(DEFAULT_CFG[feature] || 0);
  }

  let sqlMissing = false;
  let lastState = null;

  function normalize(payload) {
    const row = (payload && payload.state) || {};
    const rawCfg = (payload && payload.config) || {};
    const cfg = {};
    Object.keys(rawCfg).forEach(function (k) {
      cfg[k] = { enabled: rawCfg[k].enabled !== false, points: Number(rawCfg[k].points || 0) };
    });
    return {
      mode: "server",
      userId: row.user_id || null,
      points: Number(row.points || 0),
      energy: Number(row.energy == null ? 100 : row.energy),
      streak: Number(row.streak || 0),
      team: row.team || null,
      referralCode: row.referral_code || null,
      claimed: (payload && payload.claimed) || {},
      config: Object.keys(cfg).length ? cfg : localConfig(),
      today: (payload && payload.today) || todayKey()
    };
  }
  function applyRow(view, row) {
    if (!row) return view;
    const v = Object.assign({}, view);
    v.points = Number(row.points || 0);
    if (row.energy != null) v.energy = Number(row.energy);
    if (row.streak != null) v.streak = Number(row.streak);
    if (row.team) v.team = row.team;
    if (row.referral_code) v.referralCode = row.referral_code;
    if (row.user_id) v.userId = row.user_id;
    v.claimed = Object.assign({}, view.claimed);
    return v;
  }

  function localClaim(feature) {
    const s = loadLocal();
    const t = todayKey();
    if (feature === "referral") {
      if (s.referralDone) throw new Error("Referral bonus already claimed");
      const rew = Number(DEFAULT_CFG.referral || 0);
      s.referralDone = true;
      awardLocal(s, rew, "referral bonus");
      saveLocal(s);
      lastState = localView();
      return { awarded: rew, state: lastState };
    }
    if (DAILY.indexOf(feature) < 0) throw new Error("Unknown game");
    if (s.claims[feature] === t) throw new Error("Already claimed today — come back tomorrow (UTC)");
    const rew = Number(DEFAULT_CFG[feature] || 0);
    s.claims[feature] = t;
    awardLocal(s, rew, feature);
    saveLocal(s);
    lastState = localView();
    return { awarded: rew, state: lastState };
  }

  function localSpinPick() {
    const r = Math.random() * 100;
    let cum = 0;
    for (let i = 0; i < PRIZES.length; i++) {
      cum += WEIGHTS[i];
      if (r < cum) return i;
    }
    return 0;
  }

  const api = {
    isServer() { return !!(FF.hasServer && FF.hasServer()); },
    cached() { return lastState; },
    levelFor: levelFor,

    state() {
      if (!api.isServer()) {
        lastState = localView();
        return Promise.resolve(lastState);
      }
      return FF.rpc("games_state").then(function (payload) {
        lastState = normalize(payload || {});
        return lastState;
      }).catch(function (err) {
        if (err && err.offline) { lastState = localView(); return lastState; }
        if (isMissingRpc(err)) {
          sqlMissing = true;
          console.warn("[FlexFam] games_state not live on server yet — run supabase-games.sql once in the Supabase SQL editor.");
          lastState = localView();
          return lastState;
        }
        throw err;
      });
    },

    claim(feature) {
      feature = String(feature || "").trim().toLowerCase();
      if (!api.isServer()) return Promise.resolve().then(function () { return localClaim(feature); });
      return FF.rpc("games_claim", { p_feature: feature }).then(function (res) {
        refreshWallet();
        const v = applyRow(lastState || localView(), (res && res.state) || null);
        v.claimed[feature] = true;
        lastState = v;
        return { awarded: Number((res && res.awarded) || 0), state: v };
      }).catch(function (err) {
        if ((err && err.offline) || isMissingRpc(err)) {
          if (isMissingRpc(err)) sqlMissing = true;
          return localClaim(feature);
        }
        throw err;
      });
    },

    spin() {
      if (!api.isServer()) {
        return Promise.resolve().then(function () {
          const s = loadLocal();
          if (s.claims.spin === todayKey()) throw new Error("Already spun today — come back tomorrow (UTC)");
          const idx = localSpinPick();
          const prize = PRIZES[idx];
          s.claims.spin = todayKey();
          awardLocal(s, prize, "lucky spin");
          saveLocal(s);
          lastState = localView();
          return { prize: prize, segment: idx, awarded: prize, state: lastState };
        });
      }
      return FF.rpc("games_spin").then(function (res) {
        refreshWallet();
        const v = applyRow(lastState || localView(), (res && res.state) || null);
        v.claimed.spin = true;
        lastState = v;
        return { prize: Number(res.prize), segment: Number(res.segment), awarded: Number(res.awarded), state: v };
      }).catch(function (err) {
        if ((err && err.offline) || isMissingRpc(err)) {
          if (isMissingRpc(err)) sqlMissing = true;
          return api.spinLocalFallback();
        }
        throw err;
      });
    },
    spinLocalFallback() {
      const s = loadLocal();
      if (s.claims.spin === todayKey()) throw new Error("Already spun today — come back tomorrow (UTC)");
      const idx = localSpinPick();
      const prize = PRIZES[idx];
      s.claims.spin = todayKey();
      awardLocal(s, prize, "lucky spin");
      saveLocal(s);
      lastState = localView();
      return { prize: prize, segment: idx, awarded: prize, state: lastState };
    },

    quizAnswer(answer) {
      const q = QUESTIONS[dayIndex()];
      const given = String(answer || "").trim().toLowerCase();
      const correctLocal = given === String(q.answer).trim().toLowerCase();
      if (!api.isServer()) {
        return Promise.resolve().then(function () {
          if (!correctLocal) return { correct: false, state: lastState || localView() };
          const s = loadLocal();
          if (s.claims.quiz === todayKey()) return { correct: false, already: true, state: localView() };
          const rew = Number(DEFAULT_CFG.quiz || 0);
          s.claims.quiz = todayKey();
          awardLocal(s, rew, "quiz");
          saveLocal(s);
          lastState = localView();
          return { correct: true, awarded: rew, state: lastState };
        });
      }
      return FF.rpc("games_quiz_claim", { p_answer: String(answer || "") }).then(function (res) {
        refreshWallet();
        const v = applyRow(lastState || localView(), (res && res.state) || null);
        v.claimed.quiz = true;
        lastState = v;
        return { correct: true, awarded: Number(res.awarded), state: v };
      }).catch(function (err) {
        if (/wrong answer/i.test(String((err && err.message) || ""))) {
          return { correct: false, state: lastState || localView() };
        }
        if (/already/i.test(String((err && err.message) || ""))) {
          return { correct: false, already: true, state: lastState || localView() };
        }
        if ((err && err.offline) || isMissingRpc(err)) {
          if (isMissingRpc(err)) sqlMissing = true;
          if (!correctLocal) return { correct: false, state: lastState || localView() };
          const ls = loadLocal();
          if (ls.claims.quiz === todayKey()) return { correct: false, already: true, state: localView() };
          const lrew = Number(DEFAULT_CFG.quiz || 0);
          ls.claims.quiz = todayKey();
          awardLocal(ls, lrew, "quiz");
          saveLocal(ls);
          lastState = localView();
          return { correct: true, awarded: lrew, state: lastState };
        }
        throw err;
      });
    },

    predict(guess) {
      const n = Number(guess);
      if (!api.isServer()) {
        return Promise.resolve().then(function () {
          const s = loadLocal();
          if (s.claims.prediction === todayKey()) throw new Error("Prediction already played today — come back tomorrow (UTC)");
          const roll = 1 + Math.floor(Math.random() * 6);
          const correct = roll === n;
          const rew = correct ? Number(DEFAULT_CFG.prediction || 0) : 0;
          s.claims.prediction = todayKey();
          awardLocal(s, rew, "dice prediction");
          saveLocal(s);
          lastState = localView();
          return { roll: roll, guess: n, correct: correct, awarded: rew, state: lastState };
        });
      }
      return FF.rpc("games_predict", { p_guess: n }).then(function (res) {
        refreshWallet();
        const v = applyRow(lastState || localView(), (res && res.state) || null);
        v.claimed.prediction = true;
        lastState = v;
        return { roll: Number(res.roll), guess: Number(res.guess), correct: !!res.correct, awarded: Number(res.awarded), state: v };
      }).catch(function (err) {
        if ((err && err.offline) || isMissingRpc(err)) {
          if (isMissingRpc(err)) sqlMissing = true;
          const s = loadLocal();
          if (s.claims.prediction === todayKey()) throw new Error("Prediction already played today — come back tomorrow (UTC)");
          const roll = 1 + Math.floor(Math.random() * 6);
          const correct = roll === n;
          const rew = correct ? Number(DEFAULT_CFG.prediction || 0) : 0;
          s.claims.prediction = todayKey();
          awardLocal(s, rew, "dice prediction");
          saveLocal(s);
          lastState = localView();
          return { roll: roll, guess: n, correct: correct, awarded: rew, state: lastState };
        }
        throw err;
      });
    },

    tap() {
      if (!api.isServer()) {
        return Promise.resolve().then(function () {
          const s = loadLocal();
          if (Number(s.energy) <= 0) throw new Error("Out of energy — it refills tomorrow (UTC)");
          s.energy = Number(s.energy) - 1;
          awardLocal(s, 1, "coin tap");
          saveLocal(s);
          lastState = localView();
          return { awarded: 1, state: lastState };
        });
      }
      return FF.rpc("games_tap").then(function (res) {
        refreshWallet();
        lastState = applyRow(lastState || localView(), (res && res.state) || null);
        return { awarded: 1, state: lastState };
      }).catch(function (err) {
        if ((err && err.offline) || isMissingRpc(err)) {
          if (isMissingRpc(err)) sqlMissing = true;
          const s = loadLocal();
          if (Number(s.energy) <= 0) throw new Error("Out of energy — it refills tomorrow (UTC)");
          s.energy = Number(s.energy) - 1;
          awardLocal(s, 1, "coin tap");
          saveLocal(s);
          lastState = localView();
          return { awarded: 1, state: lastState };
        }
        throw err;
      });
    },

    setTeam(team) {
      const t = String(team || "").trim().slice(0, 20);
      if (!t) return Promise.resolve({ team: null });
      if (api.isServer()) {
        return FF.rpc("games_set_team", { p_team: t }).then(function () {
          if (lastState) lastState.team = t;
          return { team: t };
        }).catch(function () {
          const s = loadLocal(); s.team = t; saveLocal(s);
          if (lastState) lastState.team = t;
          return { team: t };
        });
      }
      const s = loadLocal(); s.team = t; saveLocal(s);
      if (lastState) lastState.team = t;
      return Promise.resolve({ team: t });
    },

    leaderboard() {
      if (!api.isServer()) {
        return Promise.resolve().then(function () {
          const mePts = Number((lastState && lastState.points) || loadLocal().points || 0);
          const rivals = [
            { name: "Aarav S.", points: 420 }, { name: "Neha V.", points: 310 },
            { name: "Ujjwal B.", points: 260 }, { name: "Priya K.", points: 180 },
            { name: "Rohan D.", points: 120 }
          ];
          const rows = rivals.concat([{ name: "You", points: mePts, me: true }])
            .sort(function (a, b) { return b.points - a.points; });
          rows.forEach(function (r, i) { r.rank = i + 1; });
          const mine = rows.filter(function (r) { return r.me; })[0];
          return { leaders: rows, me: { rank: mine ? mine.rank : 1, points: mePts }, demo: true };
        });
      }
      return FF.rpc("games_leaderboard", { p_limit: 10 }).then(function (res) {
        const leaders = ((res && res.leaders) || []).map(function (r, i) {
          return {
            rank: i + 1,
            name: "Player ••" + String(r.user_id || "").slice(-4),
            points: Number(r.points || 0),
            streak: Number(r.streak || 0),
            team: r.team || null,
            me: !!(lastState && lastState.userId && r.user_id === lastState.userId)
          };
        });
        return { leaders: leaders, me: (res && res.me) || null, demo: false };
      }).catch(function (err) {
        if ((err && err.offline) || isMissingRpc(err)) return api.leaderboardLocal();
        throw err;
      });
    },
    leaderboardLocal() {
      const mePts = Number((lastState && lastState.points) || 0);
      const rivals = [
        { name: "Aarav S.", points: 420 }, { name: "Neha V.", points: 310 },
        { name: "Ujjwal B.", points: 260 }, { name: "Priya K.", points: 180 },
        { name: "Rohan D.", points: 120 }
      ];
      const rows = rivals.concat([{ name: "You", points: mePts, me: true }])
        .sort(function (a, b) { return b.points - a.points; });
      rows.forEach(function (r, i) { r.rank = i + 1; });
      const mine = rows.filter(function (r) { return r.me; })[0];
      return Promise.resolve({ leaders: rows, me: { rank: mine ? mine.rank : 1, points: mePts }, demo: true });
    }
  };

  FF.Games = Object.assign({}, api, {
    PRIZES: PRIZES,
    QUESTIONS: QUESTIONS,
    dayIndex: dayIndex,
    cfgPoints: cfgPoints,
    sqlMissing: function () { return sqlMissing; }
  });
})();
