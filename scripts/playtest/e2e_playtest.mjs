// The playtest page in headless Chrome, over the DevTools protocol: start,
// press fire on the title, win the game's own tutorial boards (study.tutorial
// of them: no override, no rating), then win the first warm-up, fail the
// second three times (moving on), and win the next; check the overrides,
// attempts, ratings and the log.
//
//   python3 -m http.server 8765 -d site &      # after make site
//   node scripts/playtest/e2e_playtest.mjs http://127.0.0.1:8765/playtest/?debug=1 [SESSION_OUT.json]
//
// CHROME: the browser binary (default: Google Chrome on macOS). Node 22+
// (its WebSocket). Exits 1 on a failed check.
import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 9333;
const URL_ = process.argv[2];
const OUT = process.argv[3];
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const PROFILE = fs.mkdtempSync(path.join(os.tmpdir(), 'shape-shift-e2e-'));
const chrome = spawn(CHROME, [
  '--headless=new', `--remote-debugging-port=${PORT}`, '--user-data-dir=' + PROFILE,
  '--autoplay-policy=no-user-gesture-required', '--no-first-run', '--window-size=900,900', 'about:blank',
], { stdio: 'ignore' });

let ws, id = 0;
const pending = new Map();
function send(method, params = {}) {
  const mid = ++id;
  ws.send(JSON.stringify({ id: mid, method, params }));
  return new Promise((res, rej) => pending.set(mid, { res, rej }));
}
async function ev(expr) {
  const r = await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
  if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails).slice(0, 400));
  return r.result.value;
}
async function key(code, keyName, down, ms = 100) {
  const base = { code, key: keyName, windowsVirtualKeyCode: keyName === ' ' ? 32 : 0 };
  await send('Input.dispatchKeyEvent', { type: 'keyDown', ...base });
  await sleep(ms);
  await send('Input.dispatchKeyEvent', { type: 'keyUp', ...base });
}
async function waitFor(expr, ms, what) {
  const t = Date.now();
  while (Date.now() - t < ms) {
    if (await ev(expr)) return;
    await sleep(100);
  }
  throw new Error('timed out waiting for ' + what);
}
const P = 'window.__playtest';
const checks = [];
function check(ok, what) { checks.push([ok, what]); console.log((ok ? '  ok   ' : '  FAIL ') + what); }

try {
  let targets;
  for (let i = 0; i < 50; i++) {
    try { targets = await (await fetch(`http://127.0.0.1:${PORT}/json`)).json(); break; } catch { await sleep(200); }
  }
  const page = targets.find((t) => t.type === 'page');
  ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((r) => (ws.onopen = r));
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && pending.has(d.id)) { pending.get(d.id).res(d.result || {}); pending.delete(d.id); }
    if (d.method === 'Runtime.consoleAPICalled') console.log('  console:', d.params.args.map((a) => a.value).join(' '));
    if (d.method === 'Runtime.exceptionThrown') console.log('  exception:', JSON.stringify(d.params.exceptionDetails).slice(0, 300));
  };
  await send('Runtime.enable');
  await send('Page.enable');
  await send('Page.navigate', { url: URL_ });
  await waitFor(`!!(${P} && ${P}.study)`, 10000, 'study loaded');
  await ev(`document.getElementById('player').value = 'e2e'`);
  await ev(`document.getElementById('begin').click()`);
  await waitFor(`!!(${P}.session && ${P}.session.log.length > 10)`, 15000, 'frames logged');
  check(true, 'emulator running, RAM frames arriving');

  // fire on the title until play starts
  const t = Date.now();
  while (Date.now() - t < 60000) {
    const mode = await ev(`${P}.mode`);
    if (mode === 0) break;
    if (mode === 4) await key('Space', ' ', true, 150);
    await sleep(300);
  }
  check(await ev(`${P}.mode`) === 0, 'reached play');

  const poke = (o, v) => `${P}.poke(0x80 + ${o}, ${v})`;
  // the grid's columns land in separate frames: add blocks first (old | new),
  // then take them away, so the game never sees a needed block missing between
  const setGrid = (colsExpr) => ev(`(async () => {
    const c = ${colsExpr};
    const g = await Promise.all([0, 1, 2, 3, 4].map((k) => ${P}.peek(0x80 + ${P}.ramOffset('grid', k))));
    for (let k = 0; k < 5; k++) await ${poke(`${P}.ramOffset('grid', k)`, 'g[k] | c[k]')};
    for (let k = 0; k < 5; k++) await ${poke(`${P}.ramOffset('grid', k)`, 'c[k]')};
  })()`);
  const shapeOf = `${P}.session.queue[${P}.qi]`;

  // the tutorial's boards: the game's own, each won by forming its target
  const tut = await ev(`${P}.study.tutorial || 0`);
  // its target at a quarter turn that only takes blocks away (a block put back
  // can't undo a turn the game has already ruled out, as no player can either)
  const target = `await (async () => {
    const pk = (n) => Promise.all([0, 1, 2, 3, 4].map((k) => ${P}.peek(0x80 + ${P}.ramOffset(n, k))));
    const t = await pk('target_shape'), g = await pk('grid');
    const on = (c, x, y) => (c[x] >> (7 - y)) & 1;
    const turn = (c) => [0, 1, 2, 3, 4].map((x) => [0, 1, 2, 3, 4].reduce((b, y) => b | (on(c, y, 4 - x) << (7 - y)), 0));
    let c = t;
    for (let k = 0; k < 4 && c.some((v, x) => v & ~g[x]); k++) c = turn(c);
    return c;
  })()`;
  for (let b = 1; b <= tut; b++) {
    await waitFor(`!!${P}.attempt && ${P}.attempt.kind === 'tutorial'`, 60000, `tutorial board ${b} in play`);
    const a = await ev(`${P}.attempt`);
    check(a.id === `tutorial-${b}` && a.target_ok && a.shift === 0, `tutorial board ${b}: ${a.id}, the game's own board ${a.target_ok}`);
    await sleep(500);
    await setGrid(target);
    await waitFor(`!${P}.attempt`, 10000, `tutorial board ${b} won`);
  }

  // board 1 (warm-up 1): check the override, then win it
  await waitFor(`!!${P}.attempt && ${P}.attempt.kind !== 'tutorial'`, 60000, 'board 1 in play');
  await sleep(500);
  const a0 = await ev(`${P}.attempt`);
  check(a0 && a0.target_ok && a0.kind === 'warmup', `board 1 is the first warm-up, override landed (${JSON.stringify(a0 && { id: a0.id, ok: a0.target_ok, shift: a0.shift })})`);
  // a few real inputs: move left, fire briefly (a charge that is released)
  await key('ArrowLeft', 'ArrowLeft', true, 400);
  await key('Space', ' ', true, 300);
  await setGrid(`${P}.study.warmups[0].cols`);
  await waitFor(`!document.getElementById('rate').hidden`, 10000, 'rating overlay');
  check(await ev(`${P}.paused`), 'paused for the rating');
  await ev(`document.querySelector('[data-rating="2"]').click()`);
  await waitFor(`${P}.qi === ${tut + 1} && !${P}.paused`, 5000, 'next board queued');

  // board 2 (warm-up 2): fail three times, then it moves on
  for (let f = 1; f <= 3; f++) {
    await waitFor(`!!${P}.attempt`, 30000, `board 2 attempt ${f} in play`);
    const a = await ev(`${P}.attempt`);
    check(a.id === (await ev(`${P}.study.warmups[1].id`)) && a.target_ok && a.attempt === f,
      `board 2 attempt ${f}: shape ${a.id}, override ${a.target_ok}`);
    await sleep(500);
    await setGrid(`[0, 0, 0, 0, 0]`);
    await waitFor(`!${P}.attempt`, 10000, 'the fail');
  }
  await waitFor(`!document.getElementById('message').hidden`, 5000, 'moving-on message');
  await ev(`document.getElementById('message-ok').click()`);
  await waitFor(`${P}.qi === ${tut + 2}`, 5000, 'moved on');

  // board 3 (first study shape, after a fail: the entrance path), win it at a quarter turn
  await waitFor(`!!${P}.attempt`, 30000, 'board 3 in play');
  const a2 = await ev(`${P}.attempt`);
  const want = await ev(`${shapeOf}.id`);
  check(a2.kind === 'study' && a2.id === want && a2.target_ok, `board 3 is study shape ${want}, override ${a2.target_ok}`);
  await sleep(500);
  await setGrid(`${P}.study.study.find(s => s.id === ${want}).cols`);
  await waitFor(`!document.getElementById('rate').hidden`, 10000, 'rating overlay');
  await key('Digit4', '4', true, 50);
  await waitFor(`${P}.qi === ${tut + 3}`, 5000, 'rated with key 4');

  const s = await ev(`${P}.session`);
  check(s.attempts.length === tut + 5, `${tut + 5} attempts recorded: ${s.attempts.map((a) => a.outcome + (a.rating ? '/' + a.rating : '')).join(' ')}`);
  check(s.attempts.slice(0, tut).every((a) => a.kind === 'tutorial' && a.outcome === 'win' && !a.rating),
    'tutorial wins recorded, with no rating');
  check(s.attempts[tut].rating === 2 && s.attempts[tut + 4].rating === 4, 'ratings stored on the wins');
  const gaps = [];
  for (let i = 1; i < s.log.length; i++) {
    const d = (s.log[i][2] - s.log[i - 1][2] + 256) % 256;
    if (s.log[i][0] - s.log[i - 1][0] === 1 && d !== 1) gaps.push(d);
  }
  const frames = s.log[s.log.length - 1][0];
  check(true, `${s.log.length} log rows over ${frames} snapshots, ${(frames / (s.log[s.log.length - 1][1] / 1000)).toFixed(1)} snapshots/s, frame-counter jumps between consecutive snapshots: ${gaps.length}`);
  if (OUT) fs.writeFileSync(OUT, JSON.stringify(s));
} catch (e) {
  check(false, String(e));
} finally {
  await new Promise((r) => { chrome.once('exit', r); chrome.kill(); });
  try { fs.rmSync(PROFILE, { recursive: true, force: true, maxRetries: 5 }); } catch { /* the OS clears tmp */ }
  const bad = checks.filter((c) => !c[0]).length;
  console.log(bad + ' failed checks');
  process.exit(bad ? 1 : 0);
}
