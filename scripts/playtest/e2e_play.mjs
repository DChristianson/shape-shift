// The play page (site/index.html) in headless Chrome, over the DevTools
// protocol: the keys in its table drive the game on the vendored 6502.ts
// build, checked through RAM (the RAM offsets from the playtest study file).
//
//   python3 -m http.server 8765 -d site &      # after make site
//   node scripts/playtest/e2e_play.mjs http://127.0.0.1:8765/ site/playtest/study.json
//
// CHROME: the browser binary (default: Google Chrome on macOS). Node 22+
// (its WebSocket). Exits 1 on a failed check.
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 9334;
const [URL_, STUDY] = process.argv.slice(2);
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const PROFILE = fs.mkdtempSync(path.join(os.tmpdir(), 'shape-shift-e2e-'));
const study = JSON.parse(fs.readFileSync(STUDY, 'utf8'));
const OFF = Object.fromEntries(study.fields.map((f) => [f.name, f.offset]));

const chrome = spawn(CHROME, [
  '--headless=new', `--remote-debugging-port=${PORT}`, '--user-data-dir=' + PROFILE,
  '--autoplay-policy=no-user-gesture-required', '--no-first-run', '--window-size=900,900', 'about:blank',
], { stdio: 'ignore' });

let ws, id = 0;
const pending = new Map();
const send = (method, params = {}) => {
  const mid = ++id;
  ws.send(JSON.stringify({ id: mid, method, params }));
  return new Promise((res) => pending.set(mid, res));
};
async function ev(expr) {
  const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails).slice(0, 300));
  return r.result.value;
}
const KEYS = {
  ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, ' ': 32, Enter: 13, Shift: 16,
  a: 65, d: 68, w: 87, s: 83, v: 86, p: 80,
};
const CODES = { ' ': 'Space', a: 'KeyA', d: 'KeyD', w: 'KeyW', s: 'KeyS', v: 'KeyV', p: 'KeyP', Shift: 'ShiftLeft' };
async function keyEvent(type, k, modifiers = 0) {
  await send('Input.dispatchKeyEvent', {
    type, key: k, code: CODES[k] || k, windowsVirtualKeyCode: KEYS[k], nativeVirtualKeyCode: KEYS[k], modifiers,
  });
}
async function hold(k, ms) { await keyEvent('keyDown', k); await sleep(ms); await keyEvent('keyUp', k); }
const peek = (name, k = 0) => ev(`window.__st._emulationService.peek(${0x80 + OFF[name] + k})`);
async function grid() { let n = 0; for (let k = 0; k < 5; k++) { let v = await peek('grid', k); while (v) { n += v & 1; v >>= 1; } } return n; }
async function waitFor(fn, ms, what) {
  const t = Date.now();
  while (Date.now() - t < ms) { if (await fn()) return true; await sleep(150); }
  throw new Error('timed out: ' + what);
}
const checks = [];
const check = (ok, what) => { checks.push(ok); console.log((ok ? '  ok   ' : '  FAIL ') + what); };

try {
  let targets;
  for (let i = 0; i < 50; i++) {
    try { targets = await (await fetch(`http://127.0.0.1:${PORT}/json`)).json(); break; } catch { await sleep(200); }
  }
  ws = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl);
  await new Promise((r) => (ws.onopen = r));
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) { pending.get(d.id)(d.result || {}); pending.delete(d.id); }
    if (d.method === 'Runtime.exceptionThrown') console.log('  exception:', JSON.stringify(d.params.exceptionDetails).slice(0, 300));
  };
  await send('Runtime.enable');
  await send('Page.enable');
  // keep each Stellerator the page makes, for reading RAM
  await send('Page.addScriptToEvaluateOnNewDocument', { source: `
    (() => { let v; Object.defineProperty(window, '$6502', { configurable: true, get: () => v, set(x) {
      const S = x.Stellerator;
      class W extends S { constructor(...a) { super(...a); window.__st = this; } }
      Object.assign(W, S); x.Stellerator = W; v = x; } }); })();` });
  await send('Page.navigate', { url: URL_ });
  await sleep(1500);
  await ev(`document.getElementById('start').click()`);
  await waitFor(async () => (await ev(`!!(window.__st && window.__st.getState() === 'running')`)), 15000, 'running');
  check(true, 'the play page runs the vendored build');

  await waitFor(async () => (await peek('game_mode')) === 4, 30000, 'title');
  check(true, 'title screen');
  await waitFor(async () => { if ((await peek('game_mode')) === 0) return true; await hold(' ', 120); return false; }, 60000, 'play');
  check(true, 'Space on the title starts a game, which reaches play');
  await sleep(500);

  for (const [k, dir] of [['ArrowLeft', -1], ['ArrowRight', 1], ['a', -1], ['d', 1]]) {
    const x0 = await peek('player_x');
    await hold(k, 400);
    const x1 = await peek('player_x');
    check(Math.sign(x1 - x0) === dir, `${k} moves the pod ${dir < 0 ? 'left' : 'right'} (${x0} -> ${x1})`);
  }
  for (const k of ['ArrowUp', 'ArrowDown', 'w', 's']) {
    await keyEvent('keyDown', k);
    let turned = false;
    for (let i = 0; i < 10 && !turned; i++) { turned = (await peek('shape_rot_dir')) !== 0; await sleep(40); }
    await keyEvent('keyUp', k);
    check(turned, `${k} turns the board`);
    await waitFor(async () => (await peek('shape_rot_dir')) === 0 && (await peek('shape_rot')) === 0, 5000, 'turn done');
    await sleep(200);
  }
  for (const k of [' ', 'v']) {
    const g0 = await grid(), t0 = await peek('tank_dry');
    await hold(k, 1300);
    const g1 = await grid(), t1 = await peek('tank_dry');
    const mode = await peek('game_mode');
    check(g1 < g0 || t1 > t0 || mode === 2, `${k === ' ' ? 'Space' : 'V'} fires (blocks ${g0} -> ${g1}, tank ${t0} -> ${t1}, mode ${mode})`);
    await waitFor(async () => (await peek('game_mode')) === 0, 20000, 'back in play');
    await sleep(300);
  }
  await hold('p', 80);
  await sleep(400);
  const paused = await ev(`window.__st.getState()`);
  const f0 = await peek('frame'); await sleep(300); const f1 = await peek('frame');
  check(paused === 'paused' || f0 === f1, `P pauses (state ${paused}, frame ${f0} -> ${f1})`);
  await hold('p', 80);
  await sleep(400);
  check((await ev(`window.__st.getState()`)) === 'running', 'P again resumes');

  await keyEvent('keyDown', 'Shift', 8);
  await keyEvent('keyDown', 'Enter', 8);
  await sleep(150);
  await keyEvent('keyUp', 'Enter', 8);
  await keyEvent('keyUp', 'Shift');
  let left = false;
  for (let i = 0; i < 20 && !left; i++) { left = (await peek('game_mode')) !== 0; await sleep(100); }
  check(left, `Shift+Enter (Game Reset) leaves play (mode ${await peek('game_mode')})`);
} catch (e) {
  check(false, String(e));
} finally {
  await new Promise((r) => { chrome.once('exit', r); chrome.kill(); });
  try { fs.rmSync(PROFILE, { recursive: true, force: true, maxRetries: 5 }); } catch { /* the OS clears tmp */ }
  const bad = checks.filter((c) => !c).length;
  console.log(bad + ' failed checks');
  process.exit(bad ? 1 : 0);
}
