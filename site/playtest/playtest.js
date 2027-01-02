// Shape / Shift playtest: runs the game in Stellerator (the 6502.ts fork's
// frame-tagged-ram build, vendored in ../vendor/6502ts: each video frame comes
// with the RAM of the same instant), picks each board's shape by writing it
// into RAM, and records play as a log of RAM changes.
//
// The override (checked on the headless harness: scripts/playtest/poke_check.py):
// whenever the target forms or a board enters (study.modes.override), write
// the shape into target_shape and grid_test, clear test_rot, set
// level_counter to shift * LS + study.shift_board[shift] (LS:
// study.level_step; never a shift's first board or its boss, and never a
// board that starts with a block missing) and fill the tank. In play, clear
// tutor_flags' regrow bit (study.regrow_bit), so no block grows back.
// Movement and speed are the shift's own. Each win's exit also sets
// level_counter to the position before the shift's board (as the tutorial's
// handoff below), so the next board enters on it from its first frame. Only bytes that differ are written, and the writes are
// idempotent, so it doesn't matter where in a frame they land.
//
// The tutorial: first, study.tutorial of the game's own tutorial boards
// (shift 0, its first boards: no override; the page holds the title on
// TUTORIAL, clearing game_opts' OPT_SHIFT1). After the last one's win, in its
// exit (study.modes.win_exit), level_counter goes to shift * LS + board - 1: the
// position before the shift's board, so the next level is that board,
// a pour and the override, not the tutorial's next page. Its attempts are
// kind 'tutorial', id 'tutorial-<board>': no rating, no limit (the game
// tries a failed tutorial board again itself).
//
// The log (session.log): one row per frame where a logged field changed,
// [n, ms, frame, k, v, k, v, ...]: n counts the RAM snapshots the page got,
// ms is since the session started, frame is the game's frame counter (a gap
// in it is a frame the display dropped), and each k, v is a byte of the
// fields in study.fields, flattened, and its new value. Row 0 has every byte.
// scripts/playtest/analyze.py reads it.
//
// The study shapes: study.study is a pool (a number from each tier); a
// session plays study.session_per_tier from each tier's, at random from the
// session's seed, then shuffled. ?shapes=N plays N, spread over the tiers
// as evenly as they go (a tier picked at random for any left over);
// ?shapes=all plays the whole pool.
(function () {
  'use strict';

  const ROM = '../roms/shape-shift_NTSC.a26';
  const WORKER = '../vendor/6502ts/stellerator.js';
  const SAVE_PREFIX = 'shape-shift-playtest:';
  const MAX_ATTEMPTS = 3;
  const params = new URLSearchParams(location.search);
  const SHIFT_ASKED = parseInt(params.get('shift') || '1', 10) || 1; // 0 is the tutorial
  let SHIFT = 1;            // SHIFT_ASKED, within 1 to study.num_shifts - 1
  let BOARD = 1;            // level_counter's position in the shift (study.shift_board)
  let STUDY_N = 0;          // the study shapes a session plays (?shapes=, study.session_per_tier)

  const $ = (id) => document.getElementById(id);
  const Stellerator = $6502.Stellerator;

  let study = null;
  let LS = 16; // level_counter's shift step (study.level_step)
  let stellerator = null;
  let session = null;
  let queue = [];
  let qi = 0;               // the board being played (index into queue)
  let attempt = null;       // the attempt in play, or null
  let attemptsHere = 0;     // attempts at queue[qi] so far
  let offsets = null;       // study.fields flattened: RAM offset of each logged byte
  let prev = null;          // last logged values
  let prevMode = -1;
  let n = 0;
  let t0 = 0;
  let poking = false;
  let ramIO = null;         // peek and poke, once the emulator runs
  let paused = false;
  let ended = false;
  let handoff = false;      // the tutorial's last board won: on to the shift

  // ------------------------------------------------------------ setup

  async function load() {
    study = await (await fetch('study.json', { cache: 'no-cache' })).json();
    LS = study.level_step || 16;
    SHIFT = Math.max(1, Math.min((study.num_shifts || 11) - 1, SHIFT_ASKED));
    BOARD = study.shift_board ? study.shift_board[SHIFT] : 1;
    STUDY_N = studyCount();
    $('count').textContent = STUDY_N;
    $('minutes').textContent = Math.max(5, Math.round((STUDY_N + 3) / 8) * 5);
    offsets = [];
    for (const f of study.fields) {
      for (let k = 0; k < f.size; k++) offsets.push(f.offset + k);
    }
    const saved = savedKeys();
    $('download').disabled = saved.length === 0;
    if (saved.length) {
      $('loadnote').textContent =
        'This browser has results from an earlier session: "Download results so far" saves the most recent.';
    }
  }

  function off(name, k) {
    const f = study.fields.find((x) => x.name === name);
    return (f ? f.offset : study.ram[name]) + (k || 0);
  }

  function mulberry32(seed) {
    return function () {
      seed |= 0;
      seed = (seed + 0x6d2b79f5) | 0;
      let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function shuffled(items, rand) {
    const a = items.slice();
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(rand() * (i + 1));
      [a[i], a[j]] = [a[j], a[i]];
    }
    return a;
  }

  function tiers() {
    const by = new Map();
    for (const s of study.study) {
      if (!by.has(s.tier)) by.set(s.tier, []);
      by.get(s.tier).push(s);
    }
    return [...by.keys()].sort((a, b) => a - b).map((t) => by.get(t));
  }

  function studyCount() {
    const all = study.study.length;
    const asked = params.get('shapes');
    if (asked === 'all') return all;
    const n = parseInt(asked || '', 10);
    if (n > 0) return Math.min(all, n);
    return study.session_per_tier ? Math.min(all, study.session_per_tier * tiers().length) : all;
  }

  // STUDY_N shapes, round robin over the tiers' shuffled pools (the tiers in
  // a random order, so a remainder doesn't favour the easy ones), shuffled
  function pickStudy(rand) {
    const lists = shuffled(tiers().map((l) => shuffled(l, rand)), rand);
    const out = [];
    for (let i = 0; out.length < STUDY_N; i++) {
      for (const l of lists) if (i < l.length && out.length < STUDY_N) out.push(l[i]);
    }
    return shuffled(out, rand);
  }

  async function sha256(bytes) {
    try {
      const d = await crypto.subtle.digest('SHA-256', bytes);
      return Array.from(new Uint8Array(d), (b) => b.toString(16).padStart(2, '0')).join('');
    } catch (e) {
      return null;
    }
  }

  async function begin() {
    blur();
    $('begin').disabled = true;
    const rom = new Uint8Array(await (await fetch(ROM, { cache: 'no-cache' })).arrayBuffer());
    const seed = (Math.random() * 2 ** 32) >>> 0;
    const tutorial = Array.from({ length: study.tutorial || 0 }, (_, i) =>
      ({ kind: 'tutorial', board: i, shape: { id: `tutorial-${i + 1}` } }));
    queue = tutorial
      .concat(study.warmups.map((s) => ({ kind: 'warmup', shape: s })))
      .concat(pickStudy(mulberry32(seed)).map((s) => ({ kind: 'study', shape: s })));
    session = {
      format: 1,
      study_hash: study.study_hash,
      rom: ROM,
      rom_sha256: await sha256(rom),
      player: $('player').value.trim(),
      started: new Date().toISOString(),
      ended: null,
      complete: false,
      user_agent: navigator.userAgent,
      shift: SHIFT,
      seed,
      study_shapes: STUDY_N,
      max_attempts: MAX_ATTEMPTS,
      fields: study.fields,
      tutorial: study.tutorial || 0,
      queue: queue.map((q) => ({ kind: q.kind, id: q.shape.id })),
      attempts: [],
      events: [],
      log: [],
    };
    t0 = performance.now();

    if (!stellerator) {
      stellerator = new Stellerator($('canvas'), WORKER, {
        scalingMode: Stellerator.ScalingMode.qis,
        tvEmulation: Stellerator.TvEmulation.composite,
        phosphorLevel: 0.5,
        scanlineLevel: 0.2,
      });
      window.addEventListener('resize', () => stellerator.isFullscreen() || stellerator.resize());
    }
    await stellerator.run(rom, Stellerator.TvMode.ntsc, { cartridgeType: 'bankswitch_32k_F4' });
    ramIO = ramAccess(stellerator);
    if (!ramIO || !(await tapFrames(stellerator, onRam))) {
      await stellerator.stop();
      $('loadnote').textContent = 'This emulator build has no RAM access, so nothing could be recorded.';
      return;
    }
    $('intro').hidden = true;
    $('download').disabled = false;
    event('start', {});
    progress();
  }

  // ------------------------------------------------------------ RAM access
  // The embedded API has no RAM access: the fork has it behind private fields
  // (as pitfall-revizited reaches it; safe because the bundle is vendored).

  function ramAccess(s) {
    const service = s._emulationService;
    if (!service || typeof service.poke !== 'function') return null;
    return {
      peek: (address) => service.peek(address),
      poke: (address, value) => service.poke(address, value & 0xff),
    };
  }

  // Calls onRam with each delivered frame's RAM ($80-$FF). The video proxy is
  // bound once the emulator runs; returns false if this build has no
  // frame-tagged RAM.
  async function tapFrames(s, onRamFrame) {
    for (let i = 0; i < 100 && !(s._videoDriver && s._videoDriver._video); i++) {
      await new Promise((r) => setTimeout(r, 50));
    }
    const proxy = s._videoDriver && s._videoDriver._video;
    if (!proxy || typeof proxy.getFrameRam !== 'function') return false;
    proxy.newFrame.addHandler(() => {
      const ram = proxy.getFrameRam();
      if (ram) onRamFrame(ram);
    });
    return true;
  }

  // ------------------------------------------------------------ each frame

  function onRam(ram) {
    if (ended) return;
    const frame = ram[study.ram.frame];
    const ms = Math.round(performance.now() - t0);
    const vals = offsets.map((o) => ram[o]);
    const row = [n, ms, frame];
    for (let k = 0; k < vals.length; k++) {
      if (!prev || prev[k] !== vals[k]) row.push(k, vals[k]);
    }
    if (row.length > 3) session.log.push(row);
    prev = vals;

    const mode = ram[off('game_mode')];
    const q = queue[qi];
    if (q && q.kind === 'tutorial') tutorialHold(ram, mode);
    else if ((handoff || q) && study.modes.win_exit.includes(mode)) poke(ram, [[off('level_counter'), SHIFT * LS + BOARD - 1]]);
    else if (q && study.modes.override.includes(mode)) override(ram, q.shape);
    else if (q && mode === study.modes.shape) noRegrow(ram);
    if (handoff && study.modes.override.includes(mode)) handoff = false;
    if (mode !== prevMode) modeChange(prevMode, mode, ram);
    prevMode = mode;
    n++;
  }

  // the tutorial's boards: the title held on TUTORIAL
  function tutorialHold(ram, mode) {
    const o = off('game_opts');
    if (mode === study.modes.title && ram[o] & study.opt_shift1) poke(ram, [[o, ram[o] & ~study.opt_shift1]]);
  }

  // writes the bytes of want ([offset, value]) that differ, one batch at a time
  function poke(ram, want) {
    if (poking) return;
    const writes = want.filter(([o, v]) => ram[o] !== v);
    if (!writes.length) return;
    poking = true;
    Promise.all(writes.map(([o, v]) => ramIO.poke(0x80 + o, v)))
      .catch((e) => event('poke_error', { error: String(e) }))
      .finally(() => { poking = false; });
  }

  function override(ram, shape) {
    const want = [];
    const level = SHIFT * LS + BOARD;
    for (let k = 0; k < 5; k++) {
      want.push([off('target_shape', k), shape.cols[k]]);
      want.push([study.ram.grid_test + k, shape.cols[k]]);
    }
    want.push([study.ram.test_rot, 0], [off('level_counter'), level], [off('tank_dry'), 0]);
    poke(ram, want);
  }

  // play: no block grows back (the game sets the bit in each entrance)
  function noRegrow(ram) {
    const o = study.ram.tutor_flags;
    if (o !== undefined && ram[o] & study.regrow_bit) poke(ram, [[o, ram[o] & ~study.regrow_bit]]);
  }

  function targetMatches(ram, shape) {
    for (let k = 0; k < 5; k++) {
      if (ram[off('target_shape', k)] !== shape.cols[k]) return false;
    }
    return true;
  }

  function modeChange(from, to, ram) {
    const M = study.modes;
    const q = queue[qi];
    if (to === M.shape && !attempt && q) {
      attemptsHere++;
      attempt = {
        kind: q.kind,
        id: q.shape.id,
        index: qi,
        attempt: attemptsHere,
        shift: Math.floor(ram[off('level_counter')] / LS),
        start_n: n,
        start_ms: Math.round(performance.now() - t0),
        target_ok: q.kind === 'tutorial'
          ? ram[off('level_counter')] === q.board : targetMatches(ram, q.shape),
        tank_start: ram[off('tank_dry')],
      };
      if (!attempt.target_ok) event('override_missed', { id: q.shape.id });
    } else if (attempt && from === M.shape && (to === M.win || to === M.fail || to === M.gameover)) {
      attempt.outcome = to === M.win ? 'win' : to === M.fail ? 'fail' : 'dry';
      attempt.end_n = n;
      attempt.end_ms = Math.round(performance.now() - t0);
      attempt.tank_end = ram[off('tank_dry')];
      session.attempts.push(attempt);
      const done = attempt;
      attempt = null;
      if (done.kind === 'tutorial') {
        if (done.outcome === 'win') {
          if (!queue[qi + 1] || queue[qi + 1].kind !== 'tutorial') handoff = true;
          next();
        }
      } else if (done.outcome === 'win') {
        askRating(done);
      } else if (attemptsHere >= MAX_ATTEMPTS) {
        message('Moving on', 'That was three tries at this shape. On to the next one.', () => next());
      } else if (done.outcome === 'dry') {
        message('The tank ran dry', 'Press fire on the title screen to carry on with the same shape.', null);
      }
      save();
    }
  }

  function next() {
    qi++;
    attemptsHere = 0;
    progress();
    save();
    if (qi >= queue.length) finish();
  }

  // ------------------------------------------------------------ overlays

  async function pause() {
    paused = true;
    await stellerator.pause();
  }

  async function resume() {
    paused = false;
    blur();
    await stellerator.resume();
  }

  async function askRating(done) {
    await pause();
    $('rate-title').textContent = done.kind === 'warmup' ? 'Practice shape cleared' : 'Shape cleared';
    $('rate').hidden = false;
  }

  function rate(value) {
    if ($('rate').hidden) return;
    $('rate').hidden = true;
    const last = session.attempts[session.attempts.length - 1];
    last.rating = value;
    event('rating', { id: last.id, rating: value });
    next();
    if (!ended) resume();
  }

  async function message(title, text, then) {
    if (stellerator && !paused) await pause();
    $('message-title').textContent = title;
    $('message-text').textContent = text;
    $('message').hidden = false;
    $('message-ok').onclick = () => {
      $('message').hidden = true;
      if (then) then();
      if (!ended) resume();
    };
  }

  async function finish() {
    ended = true;
    session.ended = new Date().toISOString();
    session.complete = true;
    event('end', {});
    save();
    if (!paused) await pause();
    $('done').hidden = false;
  }

  function progress() {
    const q = queue[qi];
    if (!q) {
      $('progress').textContent = 'Finished';
      return;
    }
    const tut = queue.filter((x) => x.kind === 'tutorial').length;
    const warm = queue.filter((x) => x.kind === 'warmup').length;
    $('progress').textContent = q.kind === 'tutorial'
      ? `Tutorial ${qi + 1} of ${tut}`
      : q.kind === 'warmup'
        ? `Practice ${qi - tut + 1} of ${warm}`
        : `Shape ${qi - tut - warm + 1} of ${queue.length - tut - warm}`;
  }

  function blur() {
    if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
  }

  // ------------------------------------------------------------ saving

  function event(type, data) {
    if (!session) return;
    session.events.push(Object.assign({ n, ms: Math.round(performance.now() - t0), type }, data));
  }

  function savedKeys() {
    const keys = [];
    for (let i = 0; i < localStorage.length; i++) {
      const k = localStorage.key(i);
      if (k.startsWith(SAVE_PREFIX)) keys.push(k);
    }
    return keys.sort();
  }

  function save() {
    if (!session) return;
    try {
      localStorage.setItem(SAVE_PREFIX + session.started, JSON.stringify(session));
    } catch (e) {
      // full: the download still has everything
    }
  }

  function download() {
    blur();
    let data = session;
    if (!data) {
      const keys = savedKeys();
      if (!keys.length) return;
      data = JSON.parse(localStorage.getItem(keys[keys.length - 1]));
    }
    const name = (data.player || 'anon').replace(/[^A-Za-z0-9_-]+/g, '_');
    const stamp = data.started.replace(/[:.]/g, '-');
    const blob = new Blob([JSON.stringify(data)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `shape-shift-playtest-${name}-${stamp}.json`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  // ------------------------------------------------------------ wiring

  $('begin').addEventListener('click', begin);
  $('download').addEventListener('click', download);
  $('download-done').addEventListener('click', download);
  document.querySelectorAll('[data-rating]').forEach((b) =>
    b.addEventListener('click', () => rate(parseInt(b.dataset.rating, 10))));
  document.addEventListener('keydown', (e) => {
    if (!$('rate').hidden && e.key >= '1' && e.key <= '5') {
      e.preventDefault();
      rate(parseInt(e.key, 10));
    }
  });
  window.addEventListener('beforeunload', save);

  // ?debug=1: state and the emulator for automated checks of this page
  if (params.get('debug') === '1') {
    window.__playtest = {
      get session() { return session; },
      get stellerator() { return stellerator; },
      get study() { return study; },
      get qi() { return qi; },
      get mode() { return prevMode; },
      get attempt() { return attempt; },
      get paused() { return paused; },
      get ended() { return ended; },
      ramOffset: (name, k) => off(name, k),
      peek: (address) => ramIO.peek(address),
      poke: (address, value) => ramIO.poke(address, value),
    };
  }

  load().catch((e) => {
    $('loadnote').textContent = 'Could not load the study: ' + e;
    $('begin').disabled = true;
  });
})();
