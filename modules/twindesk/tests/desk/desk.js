// SPDX-License-Identifier: GPL-3.0-or-later
// Drives the two computers of `two`. Tests, run in the order given:
//   pair      both start, find each other, compare codes, get a place next to each other
//   cross     mouse and touchpad go over and come back, and never leave before the edge
//   keys      typed text on the other computer, German layout there
//   copy      copied text and picture, both ways
//   file      200 MB
//   kill      one side dies while it is driven; the other gets its mouse and keyboard back
//   rest      processor time and memory at rest, and while the mouse moves
//   gone      b is switched off: TwinDesk ends on a and its listener waits; b comes back: both are connected again by themselves;
//             both only listening: they wake each other. The page of Settings and the button for the window wake it too
//   off       what Settings has off on b stays off, whatever a says or an old pair holds. Pairs by itself
//   drag      files dragged, sent, copied and pasted both ways with Dolphin, and a drag that stays home
//   update    files switched off through /v1/pair by an older Muda come back on by themselves; those off in Settings do not.
//             Pairs by itself
//   shots     TwinDesk's window
//   FILE.js   a function of your own: module.exports = async ({ a, b, tests, say, note, until, wait, mode }) => …
// DESK_TOUCHPAD_FIX=0 runs `cross` without TwinDesk's Hyprland help, as a check of the check.
'use strict';
const { spawn, execFileSync, spawnSync } = require('child_process');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const desk = '/tmp/desk', here = __dirname, module_ = path.join(here, '..', '..', 'twindesk.py');
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
let failed = 0;
const say = (ok, what) => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`); return ok; };
const note = (what) => console.log(`     ${what}`);
async function until(what, ms, fn) {
  const end = Date.now() + ms;
  for (;;) {
    let v = null, why = '';
    try { v = await fn(); } catch (e) { why = ` (${e.message})`; }
    if (v) return v;
    if (Date.now() > end) throw new Error(`timeout: ${what}${why}`);
    await wait(100);
  }
}

class Computer {
  constructor(name, env, prefix, layout) {
    this.name = name; this.prefix = prefix; this.layout = layout;
    const app = `${desk}/app-${name}`, fake = `${desk}/fake`;
    fs.mkdirSync(app, { recursive: true });
    // The program with the fake devices, and a way to press its buttons
    fs.writeFileSync(`${app}/twindesk`, `#!/bin/sh\n${process.env.DESK_TOUCHPAD_FIX === '0' ? 'unset HYPRLAND_INSTANCE_SIGNATURE\n' : ''}` +
      `LD_PRELOAD=${desk}/bin/fakeinput.so exec ${process.env.DESK_APP}/twindesk --remote-debugging-port=9222 "$@" >>${desk}/logs/app-${name}.log 2>&1\n`, { mode: 0o755 });
    fs.mkdirSync(fake, { recursive: true });
    fs.writeFileSync(`${fake}/systemd-run`, `#!/bin/bash\n[[ " $* " != *" --on-active"* ]] || exit 0\nwhile [[ $1 != -- ]]; do [[ $1 != --setenv=* ]] || export "\${1#--setenv=}"; shift; done; shift\n` +
      `setsid "$@" >>"${desk}/logs/service-$(hostname).log" 2>&1 </dev/null &\necho $! >"$XDG_RUNTIME_DIR/unit"\n`, { mode: 0o755 });
    fs.writeFileSync(`${fake}/systemctl`, `#!/bin/bash\np=$(cat "$XDG_RUNTIME_DIR/unit" 2>/dev/null)\ncase $2 in\n` +
      `is-active) [[ $p ]] && kill -0 $p 2>/dev/null && echo active || echo inactive ;;\n` +
      `stop) [[ $3 != *.timer ]] || exit 0; kill $p; for i in {1..50}; do kill -0 -- -$p 2>/dev/null || break; sleep .1; done; kill -9 -- -$p 2>/dev/null; for i in {1..30}; do kill -0 $p 2>/dev/null || break; sleep .1; done ;;\nesac\nexit 0\n`, { mode: 0o755 });
    delete env.ELECTRON_RUN_AS_NODE;
    // Copied files are read as an X client: the compositor's own Xwayland, not started from its environment here
    const root = name === 'a' ? '/tmp' : `/proc/${process.env.DESK_B}/root/tmp`;
    const x = fs.existsSync(`${root}/.X11-unix`) ? fs.readdirSync(`${root}/.X11-unix`).filter((n) => /^X\d+$/.test(n))[0] : '';
    if (x) env.DISPLAY = `:${x.slice(1)}`;
    this.env = { ...env, PATH: `${fake}:${env.PATH}`, MUDA_TWINDESK_DIR: app };
  }

  wrap(cmd) { return this.prefix.length ? [...this.prefix, 'env', '-i', ...Object.entries(this.env).map(([k, v]) => `${k}=${v}`), ...cmd] : cmd; }
  run(cmd, input) {
    const [c, ...a] = this.wrap(cmd);
    const r = spawnSync(c, a, { env: this.prefix.length ? process.env : this.env, input, maxBuffer: 1 << 28, timeout: 20000 });
    return { ok: r.status === 0, out: r.stdout, err: String(r.stderr) };
  }
  start(cmd, stdio = 'ignore') {
    const [c, ...a] = this.wrap(cmd);
    return spawn(c, a, { env: this.prefix.length ? process.env : this.env, stdio });
  }
  async devices() {
    this.hand = this.start([`${desk}/bin/devices`, this.layout], ['pipe', 'pipe', 'inherit']);
    await new Promise((resolve, reject) => { this.hand.stdout.once('data', resolve); this.hand.once('exit', () => reject(new Error('devices stopped'))); });
  }
  do(line) { this.hand.stdin.write(line + '\n'); }
  // The hand moves for a while, at 125 reports a second
  async move(kind, dx, dy, ms) {
    for (let i = 0; i < ms / 8; i++) { this.do(`${kind} ${dx} ${dy}`); await wait(7); }
    if (kind === 'pad') this.do('pad up');
  }
  async press(...codes) {
    for (const c of codes) { this.do(`key ${c} 1`); await wait(15); }
    for (const c of codes.reverse()) { this.do(`key ${c} 0`); await wait(15); }
  }
  pointer() { const [x, y] = String(this.run(['hyprctl', 'cursorpos']).out).split(',').map(Number); return { x, y }; }
  place(x, y) { return this.run(['hyprctl', 'dispatch', `hl.dsp.cursor.move({ x = ${x}, y = ${y} })`]); }
  module(...args) { return this.run(['python3', '-I', module_, ...args], args[0] === 'apply' ? JSON.stringify({ settings: this.settings, tokens: { accent: '#c2410c' } }) : '{}'); }
  status() { return JSON.parse(String(this.module('status').out)); }
  window() { try { return JSON.parse(String(this.run(['curl', '-s', 'http://127.0.0.1:9222/json']).out)).find((t) => /app\.html/.test(t.url)); } catch (_) { return null; } }
  // The page of its window: the same calls its buttons make
  async page(expr) {
    if (!this.ws || this.ws.readyState !== 1) {
      if (!this.window()) this.module('window');
      const target = await until(`${this.name}: a window`, 15000, () => this.window());
      if (this.prefix.length) {
        // Its loopback is another one: carry the port over
        if (!this.bridge) { this.bridge = this.start(['socat', `UNIX-LISTEN:${desk}/${this.name}.page,fork`, 'TCP:127.0.0.1:9222']); this.bridge2 = spawn('socat', ['TCP-LISTEN:9333,fork,bind=127.0.0.1', `UNIX:${desk}/${this.name}.page`]); await wait(500); }
        target.webSocketDebuggerUrl = target.webSocketDebuggerUrl.replace(/\/\/[^/]+/, '//127.0.0.1:9333');
      }
      const WS = require(path.join(process.env.DESK_APP, 'resources/app/node_modules/ws'));
      this.ws = new WS(target.webSocketDebuggerUrl, { perMessageDeflate: false });
      await new Promise((resolve, reject) => { this.ws.on('open', resolve); this.ws.on('error', reject); });
      this.asked = new Map(); this.n = 0;
      this.ws.on('message', (m) => { const r = JSON.parse(m); const f = this.asked.get(r.id); if (f) { this.asked.delete(r.id); f(r); } });
    }
    const r = await this.cdp('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
    if (r.result.exceptionDetails) throw new Error(JSON.stringify(r.result.exceptionDetails).slice(0, 300));
    return r.result.result.value;
  }
  cdp(method, params) { return new Promise((resolve) => { const id = ++this.n; this.asked.set(id, resolve); this.ws.send(JSON.stringify({ id, method, params })); }); }
  // Processor seconds used so far, and memory (PSS, MB), of everything TwinDesk runs here
  usage() {
    const top = Number(fs.readFileSync(this.name === 'a' ? '/run/nested/unit' : `${desk}/b/run/unit`, 'utf8'));
    let cpu = 0, mem = 0, wakes = 0; const each = {};
    for (const p of fs.readdirSync('/proc').filter((x) => /^\d+$/.test(x))) {
      try {
        const stat = fs.readFileSync(`/proc/${p}/stat`, 'utf8'), f = stat.slice(stat.lastIndexOf(')') + 2).split(' ');
        if (Number(f[2]) !== top && Number(f[3]) !== top) continue;
        const t = (Number(f[11]) + Number(f[12])) / 100;
        const pss = Number(/^Pss:\s+(\d+)/m.exec(fs.readFileSync(`/proc/${p}/smaps_rollup`, 'utf8'))[1]) / 1024;
        const cmd = fs.readFileSync(`/proc/${p}/cmdline`, 'utf8').split('\0');
        const what = path.basename(cmd[0].split(' ')[0]) + ' ' + (/--(?:type|utility-sub-type)=\S+/.exec(cmd.join(' ').split('--utility-sub-type').reverse().join('--utility-sub-type')) || [''])[0].slice(0, 60);
        for (const task of fs.readdirSync(`/proc/${p}/task`)) wakes += Number(/^voluntary_ctxt_switches:\s+(\d+)/m.exec(fs.readFileSync(`/proc/${p}/task/${task}/status`, 'utf8'))[1]);
        cpu += t; mem += pss;
        each[`${p} ${what}`] = { t, pss };
      } catch (_) { /* gone meanwhile */ }
    }
    return { cpu, mem, wakes, each };
  }
}

const envB = Object.fromEntries(fs.readFileSync(`${desk}/b/env`, 'utf8').split('\0').filter(Boolean).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
const a = new Computer('a', { ...process.env }, [], 'us');
const b = new Computer('b', envB, ['nsenter', '-t', process.env.DESK_B, '--mount', '--net', '--uts'], 'de');
for (const c of [a, b]) c.settings = { pointer: true, clipboard: true, files: true, phone: process.env.DESK_PHONE === '1' };
const mode = async (c) => { const f = JSON.parse(fs.readFileSync(c.dataFile('local-api.json'), 'utf8')); return JSON.parse(String(c.run(['curl', '-s', '-H', `Authorization: Bearer ${f.key}`, f.url + 'kvm']).out)); };
Computer.prototype.dataFile = function (n) { return path.join(this.name === 'a' ? '/home/user' : `${desk}/b/home`, '.local/state/muda/twindesk', n); };

const API = 'window.macshare', CODE = `${API}.getState().then((s) => s.pairing && s.pairing.code)`;
const tests = {
  async pair() {
    for (const c of [a, b]) {
      await c.devices();
      c.run(['sh', '-c', `mkdir -p ~/.config ~/Downloads; echo 'XDG_DOWNLOAD_DIR="$HOME/Downloads"' > ~/.config/user-dirs.dirs`]);
      const r = c.module('apply');
      if (!say(r.ok, `${c.name}: the module starts it ${r.err}`)) throw new Error('no start');
    }
    await until('a: its window', 25000, () => a.module('window').ok);
    await until('a: its page', 25000, () => a.page(`typeof ${API} === 'object'`));
    await until('b answers', 25000, () => b.status().running && !b.status().problem.includes('answer') && !b.status().problem.includes('not running'));
    say(!b.window(), 'the window of b was never opened');
    const found = await until('a finds b', 15000, () => a.page(`${API}.getState().then((s) => { const d = (s.found || []).find((x) => x.name === 'desk-b'); return d && d.id; })`));
    await a.page(`${API}.pair(${JSON.stringify(found)})`);
    say(await until('b comes up', 10000, () => b.window()).catch(() => false), 'a asks: the window of b opens by itself');
    b.run(['sh', '-c', `sleep 1; grim -s 0.5 ${desk}/logs/b-asked.png`]);
    const codes = await until('both show a code', 10000, async () => {
      const x = [await a.page(CODE), await b.page(CODE)];
      return x[0] && x[1] && x;
    });
    say(codes[0] === codes[1], `both show the same code (${codes.join(', ')})`);
    await a.page(`${API}.confirmCode()`);
    await b.page(`${API}.respondPair(true)`);
    const id = await until('connected', 15000, () => { const d = a.status().devices[0]; return d && d.connected && d.id; });
    say(true, 'paired and connected');
    const here = await until('the map', 10000, () => a.status().computers.find((c) => c.me));
    const r = a.module('move', id, String(here.x + 3120), String(here.y));
    const leads = (c, side) => c.status().ways.some((w) => w.side === side && w.open && c.status().computers.find((x) => x.id === w.id).me);
    say(r.ok && leads(a, 'right'), `b is right of a ${r.err}`);
    await until('b knows it', 5000, () => leads(b, 'left'));
    say(true, 'b has a on its left');
    a.peer = id;
    for (const c of [a, b]) c.run(['hyprctl', 'dispatch', 'hl.dsp.window.close()']); // its window came up for the code
    await wait(1500);
  },

  // The hand pushes right from the middle: how far was the real pointer when the mouse went over
  async cross() {
    const width = 1920 + 1200; // of a
    for (const [kind, step] of [['mouse', 6], ['pad', 0.6]]) {
      let early = 0, crossed = 0, back = 0, far = 0;
      const rounds = 6;
      for (let i = 0; i < rounds; i++) {
        a.place(700, 900); await wait(150);
        // First some wandering about, where a pointer worked out from the movements goes astray
        for (const [x, y, n] of [[-1, 0.2, 160], [1, -0.3, 200], [-0.6, 0.4, 180], [0.7, -0.2, 160]]) await a.move(kind, x * step * (1 + i % 3), y * step, n);
        let last = a.pointer(), over = false;
        for (let n = 0; n < 70 && !over; n++) {
          last = a.pointer();
          await a.move(kind, step, 0, 60);
          over = (await mode(a)).mode === 'driving';
        }
        if (!over) { note(`${kind} ${i + 1}: never went over, pointer at ${a.pointer().x}`); continue; }
        crossed++;
        const missing = width - 1 - last.x;
        far = Math.max(far, missing);
        if (missing > 200) { early++; note(`${kind} ${i + 1}: left with the pointer still ${missing} px from the edge`); }
        const start = b.pointer();
        await a.move(kind, step, 0, 300);
        const moved = b.pointer();
        if (!(moved.x > start.x)) note(`${kind} ${i + 1}: the pointer of b does not follow (${start.x} to ${moved.x})`);
        for (let n = 0; n < 60 && (await mode(a)).mode !== 'home'; n++) await a.move(kind, -step, 0, 60);
        if ((await mode(a)).mode === 'home') back++;
        else { note(`${kind} ${i + 1}: did not come back`); await a.press(100); await a.press(100); await wait(500); }
        await wait(600);
      }
      say(crossed === rounds, `${kind}: went over ${crossed} of ${rounds} times`);
      say(!early, `${kind}: ${early} times too early (farthest from the edge before the last step: ${far} px)`);
      say(back === crossed, `${kind}: came back ${back} of ${crossed} times`);
    }
  },

  async over() {
    a.place(3000, 500); await wait(200);
    for (let n = 0; n < 60 && (await mode(a)).mode !== 'driving'; n++) await a.move('mouse', 8, 0, 60);
    const there = (await mode(a)).mode === 'driving';
    if (there) await a.move('mouse', 8, 1, 400); // from the edge onto a window, which gets the keys then
    return there;
  },

  async keys() {
    const typed = `${desk}/b/home/typed`;
    b.window = b.start(['kitty', '-o', 'confirm_os_window_close=0', 'sh', '-c', 'cat > /home/user/typed']);
    await until('a window on b', 15000, () => /kitty/.test(String(b.run(['hyprctl', 'clients']).out)));
    await wait(1500);
    say(await tests.over(), 'the mouse is on b');
    await wait(300);
    await a.press(21); await a.press(44); await a.press(39); // y z ; on a US keyboard
    await a.press(42, 30);                                 // shift+a
    await a.press(100, 16);                                // right alt + q
    await a.press(28);
    await wait(300);
    const got = fs.readFileSync(typed, 'utf8').trim();
    say(got === 'zyöA@', `typed on b with its German layout: ${JSON.stringify(got)}, expected "zyöA@"`);
    for (let n = 0; n < 60 && (await mode(a)).mode !== 'home'; n++) await a.move('mouse', -8, 0, 60);
    say((await mode(a)).mode === 'home', 'back home');
    b.run(['pkill', '-f', 'kitty.*typed']); // with a program in front, pasted files go to it instead of Downloads
  },

  async copy() {
    const sum = (x) => crypto.createHash('sha256').update(x).digest('hex').slice(0, 12);
    for (const [from, to, scale] of [[a, b, '0.3'], [b, a, '0.2']]) {
      const picture = `${desk}/picture-${from.name}.png`; // another one each way: what just came is not sent back
      a.run(['grim', '-s', scale, picture]);
      const text = `Grüße, ${from.name} → €`;
      from.start(['sh', '-c', `printf %s '${text}' | wl-copy`]);
      const t0 = Date.now();
      const same = await until('text', 8000, () => String(to.run(['wl-paste', '-n']).out) === text).catch(() => false);
      say(same, `text from ${from.name} to ${to.name} (${Date.now() - t0} ms)`);
      from.start(['sh', '-c', `wl-copy -t image/png < ${picture}`]);
      const t1 = Date.now();
      const got = await until('picture', 10000, () => { const r = to.run(['wl-paste', '-t', 'image/png']); return r.ok && r.out.length > 100 && r.out; }).catch(() => null);
      say(got, `picture from ${from.name} to ${to.name} (${Date.now() - t1} ms, ${got ? got.length : 0} bytes, ${got && sum(got) === sum(fs.readFileSync(picture)) ? 'the same file' : 'encoded again'})`);
    }
    const before = String(b.run(['wl-paste', '-n']).out);
    a.start(['sh', '-c', 'printf geheim | wl-copy --sensitive']);
    await wait(2500);
    say(String(b.run(['wl-paste', '-n']).out) !== 'geheim', 'a password from a password manager stays here');
  },

  async file() {
    const big = '/home/user/big file ü.bin';
    a.run(['sh', '-c', `head -c 200000000 /dev/urandom > '${big}'`]);
    b.run(['sh', '-c', `mkdir -p ~/Downloads; echo mine > '/home/user/Downloads/big file ü.bin'`]);
    // Copied like a file manager does, Ctrl+Alt+C here, then Ctrl+Alt+V with the pointer over there
    a.start(['sh', '-c', "printf 'file:///home/user/big%%20file%%20%%C3%%BC.bin\\r\\n' | wl-copy -t text/uri-list"]);
    await wait(1500);
    await a.press(29, 56, 46);
    await wait(1500);
    say(await tests.over(), 'the mouse is on b');
    await wait(300);
    const t0 = Date.now();
    await a.press(29, 56, 47);
    const folder = `${desk}/b/home/Downloads`;
    const at = await until('the file', 40000, () => String(spawnSync('find', [`${desk}/b`, '-name', 'big*', '-size', '200000000c', '-not', '-name', '*-part']).stdout).trim().split('\n')[0]);
    const ms = Date.now() - t0;
    const sums = [a.run(['sha256sum', big]).out, spawnSync('sha256sum', [at]).stdout].map((x) => String(x).slice(0, 16));
    say(sums[0] === sums[1], `200 MB arrived whole in ${ms} ms as ${at.replace(`${desk}/b`, '')}`);
    say(fs.readFileSync(`${folder}/big file ü.bin`, 'utf8') === 'mine\n', 'the file of the same name that was there is untouched');
    for (let n = 0; n < 80 && (await mode(a)).mode !== 'home'; n++) await a.move('mouse', -8, 0, 60);
  },

  async kill() {
    say(await tests.over(), 'the mouse is on b');
    const down = Date.now();
    b.run(['bash', '-c', 'kill -9 -- -$(cat $XDG_RUNTIME_DIR/unit)']);
    let ms = 0;
    const ok = await until('home', 12000, async () => { ms = Date.now() - down; return (await mode(a)).mode === 'home'; }).catch(() => false);
    say(ok, `b killed: a has its mouse back after ${ms} ms`);
    const x = a.pointer().x; await a.move('mouse', -8, 0, 200);
    say(a.pointer().x !== x, 'and it moves');
    b.module('apply');
    const again = Date.now();
    say(await until('again', 30000, () => a.status().devices[0].connected).catch(() => false), `b started again: connected by itself after ${Date.now() - again} ms`);
    await wait(1500);
    say(await tests.over(), 'and the mouse goes over again');
    a.run(['bash', '-c', 'kill -9 -- -$(cat $XDG_RUNTIME_DIR/unit)']);
    await wait(500);
    const y = a.pointer().x; await a.move('mouse', -8, 0, 200);
    say(a.pointer().x !== y, 'a killed while driving: its own mouse works at once');
    a.module('apply');
    await until('again', 30000, () => a.status().devices[0].connected).catch(() => say(false, 'a did not connect again'));
  },

  async rest() {
    const measure = async (what, secs, doing) => {
      const u = [a.usage(), b.usage()], t0 = Date.now();
      await (doing ? doing(secs) : wait(secs * 1000));
      const s = (Date.now() - t0) / 1000, v = [a.usage(), b.usage()];
      v.forEach((x, i) => note(`${what}, ${'ab'[i]}: ${((x.cpu - u[i].cpu) / s * 100).toFixed(1)} % of one core, ${((x.wakes - u[i].wakes) / s).toFixed(0)} wakeups/s, ${x.mem.toFixed(0)} MB`));
      v.before = u;
      return v;
    };
    for (const c of [a, b]) if (c.ws) { c.ws.close(); c.ws = null; }
    await wait(8000);
    const v = await measure('at rest', 15);
    for (const [k, x] of Object.entries(v[0].each)) note(`   ${k}: ${x.pss.toFixed(0)} MB, ${((x.t - (v.before[0].each[k] || x).t) / 15 * 100).toFixed(1)} %`);
    await measure('mouse moving at home', 6, async (n) => { for (let i = 0; i < n * 2; i++) await a.move('mouse', i % 2 ? 5 : -5, 0, 500); });
    if (await tests.over()) await measure('mouse moving on the other', 6, async (n) => { await a.move('mouse', 4, 0, 400); for (let i = 0; i < n * 2 - 1; i++) await a.move('mouse', i % 2 ? 3 : -3, 1, 500); });
  },

  async gone() {
    const up = (c) => String(c.run(['sh', '-c', 'pgrep -f "^[^ ]*/twindesk .*--hidden" -s "$(cat $XDG_RUNTIME_DIR/unit)" | head -n 1']).out).trim();
    const unseen = (c) => c.run(['sh', '-c', 'touch -d "1 hour ago" ~/.local/state/muda/twindesk/looked']);
    const settle = async (c, what) => {
      unseen(c);
      c.module('rest');
      say(up(c), `${c.name}: one look that finds nobody ends nothing`);
      const r = c.module('rest');
      await wait(1500);
      return say(r.ok && !up(c), `${c.name}: ${what} ${r.err}`);
    };
    const both = () => until('connected', 40000, () => a.status().devices[0].connected && b.status().devices[0].connected);
    for (const c of [a, b]) if (c.ws) { c.ws.close(); c.ws = null; }
    unseen(a);
    a.module('rest');
    say(up(a), 'a: stays while b is connected');
    b.module('undo');
    await wait(3000);
    await settle(a, 'TwinDesk has ended, b is off');
    const before = a.usage();
    await wait(15000);
    const after = a.usage();
    note(`a listens: ${after.mem.toFixed(1)} MB in ${Object.keys(after.each).length} process, ${((after.cpu - before.cpu) / 15 * 100).toFixed(2)} % of one core, ${((after.wakes - before.wakes) / 15).toFixed(1)} wakeups/s`);
    say(!up(a), 'a: still only listens');
    let t = Date.now();
    b.module('apply');
    say(await until('a wakes', 15000, () => up(a)).catch(() => false), `b is there: a wakes after ${Date.now() - t} ms`);
    say(await both().catch(() => false), `connected after ${Date.now() - t} ms`);
    say(a.status().ways.some((w) => w.side === 'right' && w.open), 'b is where it was');
    await wait(1500);
    say(await tests.over(), 'the mouse of a goes over');
    for (let n = 0; n < 80 && (await mode(a)).mode !== 'home'; n++) await a.move('mouse', -8, 0, 60);

    for (const c of [a, b]) c.module('undo');
    a.module('apply');
    await wait(3000);
    say(!up(a), 'a alone: TwinDesk does not start at all');
    const s = a.status();
    say(s.running && !s.problem && s.devices.length === 1, `the page shows no trouble ${JSON.stringify([s.problem, s.devices.length])}`);
    say(await until('the map', 15000, () => a.status().computers.length).catch(() => false), 'the page wakes it: the map is there');
    await settle(a, 'ends again');
    a.module('undo');

    // On b: the Hyprland of a runs outside our process namespace and knows its windows by other numbers
    b.module('apply');
    await wait(3000);
    say(!up(b) && b.module('window').ok && await until('b window', 15000, () => b.window()).catch(() => false), 'b only listened: the button opens its window');
    unseen(b); b.module('rest');
    note(`windows on b: ${JSON.stringify(JSON.parse(String(b.run(['hyprctl', '-j', 'clients']).out)).map((c) => [c.class, c.pid, up(b)]))}`);
    say(up(b), 'b: stays while its window is open');
    b.run(['hyprctl', 'dispatch', 'hl.dsp.window.close()']);
    await wait(1500);
    await settle(b, 'its window closed, it ends');
  },

  async off() {
    b.settings = { pointer: false, clipboard: false, files: false, phone: false };
    await tests.pair();
    const kept = (c) => JSON.parse(fs.readFileSync(c.dataFile('settings.json'), 'utf8'));
    const flags = (s) => [s.files.acceptFromMac, s.files.dropToMac, s.clipboard.receive, s.clipboard.send, s.kvm.beDriven, s.kvm.driveOther, s.kvm.keyboard];
    const allOff = (what) => {
      const s = kept(b);
      say(!flags(s).some(Boolean), `${what}: all off on b ${JSON.stringify(flags(s))}`);
    };
    const copied = async (text) => { a.start(['sh', '-c', `printf %s ${text} | wl-copy`]); return until('text', 4000, () => String(b.run(['wl-paste', '-n']).out) === text).catch(() => false); };
    const toggle = async () => { for (const on of [false, true]) { await a.page(`Promise.resolve(${API}.setFiles({ acceptFromMac: ${on}, dropToMac: ${on} })).then(() => 1)`); await wait(1200); } };
    await toggle();
    allOff('a switched files off and on');
    say(!await copied('one'), 'copied text of a does not come');
    say(!await tests.over(), 'the mouse of a does not go over');
    for (let n = 0; n < 40; n++) await a.move('mouse', -8, 0, 30);

    // A pair from before the switch went off
    b.module('undo');
    const old = kept(b), id = b.status().devices[0].id, both = { in: true, out: true };
    old.pairSync = { [id]: { values: { keyboard: true }, files: both, clipboard: both, cursor: both } };
    fs.writeFileSync(b.dataFile('settings.json'), JSON.stringify(old));
    b.module('apply');
    await until('connected again', 30000, () => b.status().devices[0].connected);
    await wait(2500);
    allOff('an old pair had them on');

    b.settings = { pointer: true, clipboard: true, files: true, phone: false };
    say(b.module('apply').ok, 'b switches all on');
    await until('connected again', 30000, () => a.status().devices[0].connected && b.status().devices[0].connected);
    await wait(2500);
    say(flags(kept(b)).every(Boolean), `on is on ${JSON.stringify(flags(kept(b)))}`);
    say(await copied('two'), 'copied text of a comes');
    say(await tests.over(), 'the mouse of a goes over');

    // The unit runs but the program does not answer: no second program outside the unit
    b.run(['sh', '-c', 'mv ~/.local/state/muda/twindesk/local-api.json /tmp/api.json']);
    say(!b.module('window').ok, 'its window is not opened while the program does not answer');
    b.run(['sh', '-c', 'mv /tmp/api.json ~/.local/state/muda/twindesk/local-api.json']);
    say(b.module('window').ok, 'and is when it does');
    await wait(3000); // the second start tells the first one and ends
    say(b.module('forget').ok && !fs.existsSync(b.dataFile('.')), 'forget leaves nothing');
  },

  async update() {
    await tests.pair();
    const kept = (c, name = 'settings.json') => JSON.parse(fs.readFileSync(c.dataFile(name), 'utf8'));
    const put = (c, name, value) => fs.writeFileSync(c.dataFile(name), JSON.stringify(value));
    const on = (c) => { const s = kept(c); return s.files.acceptFromMac && s.files.dropToMac && Object.values(s.pairSync).every((p) => p.files && p.files.in && p.files.out); };
    const older = (c) => {
      const s = kept(c), m = kept(c, 'muda.json');
      Object.assign(s.files, { acceptFromMac: false, dropToMac: false });
      for (const p of Object.values(s.pairSync)) p.files = { in: false, out: false };
      delete m.finer; m.applied = 'an older one';
      put(c, 'settings.json', s); put(c, 'muda.json', m);
    };
    const joined = () => until('connected', 30000, () => a.status().devices[0].connected && b.status().devices[0].connected);
    for (const first of [a, b]) {
      const second = first === a ? b : a;
      for (const c of [a, b]) c.module('undo');
      for (const c of [a, b]) older(c);
      for (const c of [first, second]) { delete c.settings.files; say(c.module('apply').ok, `${c.name} is updated`); await wait(4000); if (c === first) { c.module('undo'); say(c.module('apply').ok, `${c.name} starts once more before the other is updated`); } }
      await joined(); await wait(4000);
      say(on(a) && on(b), `files are on again on both, ${first.name} updated first ${JSON.stringify([a, b].map((c) => [kept(c).files.acceptFromMac, kept(c).files.dropToMac]))}`);
    }
    b.settings.files = false; b.module('apply'); await joined(); await wait(3000);
    a.module('undo'); older(a); a.module('apply'); await joined(); await wait(4000);
    say(!kept(b).files.acceptFromMac && !kept(b).files.dropToMac, 'off in the Settings of b stays off when a is updated');
  },

  async drag() {
    const LEFT = 272, spot = (n) => [615 + 128 * n, 295], blank = [900, 600];
    const home = (c) => (c === a ? '/home/user' : `${desk}/b/home`);
    const has = (c, file) => fs.existsSync(`${home(c)}/${file}`);
    const arrives = (what, c, ...files) => until(what, 12000, () => files.every((f) => has(c, f))).then(() => say(true, what), () => say(false, `${what}: ${files.filter((f) => !has(c, f))} missing`));
    const strip = (c) => Object.values(JSON.parse(String(c.run(['hyprctl', '-j', 'layers']).out))).flatMap((m) => Object.values(m.levels).flat()).find((l) => l.namespace === 'twindesk-drop-edge');
    const hold = async (down) => { a.do(`button ${LEFT} ${down ? 1 : 0}`); await wait(120); };
    const to = async (c, [x, y]) => {
      for (let n = 0; n < 160; n++) {
        const p = c.pointer(), dx = x - p.x, dy = y - p.y;
        if (Math.abs(dx) < 5 && Math.abs(dy) < 5) return;
        const step = (d) => Math.sign(d) * Math.min(12, Math.max(Math.abs(d) > 2 ? 1 : 0, Math.abs(d) / 12));
        await a.move('mouse', step(dx), step(dy), 24);
      }
      note(`${c.name}: the pointer did not get to ${x},${y}: ${JSON.stringify(c.pointer())}`);
    };
    const click = async (c, at) => { await to(c, at); await hold(true); await hold(false); await wait(200); };
    const grab = async (c, at) => { await to(c, at); await hold(true); await a.move('mouse', 3, 3, 160); };
    const push = async (dx, want) => { for (let n = 0; n < 50 && (await mode(a)).mode !== want; n++) await a.move('mouse', dx, 0, 60); return (await mode(a)).mode === want; };
    const shot = (c, name) => c.run(['grim', '-s', '0.5', `${desk}/logs/${name}.png`]);
    const files = async (c, folder, names) => {
      c.run(['sh', '-c', `mkdir -p ~/Desktop ~/Downloads ~/${folder}/folder ${c === b ? `~/other/${path.basename(folder)}` : ''}; echo in >~/${folder}/folder/inner.txt; cd ~/${folder}; for f in ${names.join(' ')}; do echo $f >$f; done`]);
      c.start(['dolphin', '--new-window', `/home/user/${folder}`]);
      await until(`${c.name}: Dolphin`, 15000, () => /org.kde.dolphin/.test(String(c.run(['hyprctl', 'clients']).out)));
      for (const d of ['float({ action = "on" })', 'resize({ x = 1000, y = 600 })', 'move({ x = 400, y = 200 })']) { c.run(['hyprctl', 'dispatch', `hl.dsp.window.${d}`]); await wait(200); }
    };
    await files(a, 'src', ['a1.txt', 'a2.txt', 'a3.txt']);
    await files(b, 'target', ['b1.txt', 'b2.txt', 'b3.txt']);
    a.place(900, 600); b.place(900, 600);
    await wait(1500);
    shot(a, 'a-before');

    if (process.env.DESK_STYLE) {
      note(`the shell on a: ${a.run(['env', 'MUDA_TREE=1', 'MUDA_SHELL_LOG=/tmp/desk/logs/shell.log', path.join(here, '../../../../tools/nested/shell')]).ok}`);
      const style = process.env.DESK_STYLE, ipc = (...x) => String(a.run(['sh', '-c', `qs ipc --pid "$(pgrep -xo qs)" call ${x.join(' ')}`]).out).trim();
      if (style !== 'default') { ipc('profile', 'switchTo', style); await until(style, 15000, () => /ready/.test(ipc('profile', 'status'))); }
      note(`style: ${ipc('profile', 'status')}`);
      await wait(2000);
      a.run(['hyprctl', 'dispatch', 'hl.dsp.window.move({ x = 400, y = 200, window = "class:org.kde.dolphin" })']);
      await wait(500);
      shot(a, 'a-shell');
    }
    let seen = 0;
    const watch = async (doing) => { let on = true; const look = (async () => { while (on) { if (strip(a)) seen++; await wait(40); } })(); await doing(); on = false; await look; };
    await watch(async () => { for (const at of [blank, [3000, 900], [3110, 900]]) await click(a, at); await to(a, blank); });
    say(!seen, `a click, also beside the edge, shows no strip (${seen})`);
    await watch(async () => { await grab(a, spot(1)); await to(a, [900, 550]); await hold(false); });
    say(!seen, `a file dragged inside the window shows no strip (${seen})`);

    await grab(a, spot(1));
    await to(a, [3060, 600]);
    await wait(300);
    const s = strip(a), front = JSON.parse(String(a.run(['hyprctl', '-j', 'activewindow']).out)).class;
    note(`the strip near the edge: ${JSON.stringify(s && [s.x, s.y, s.w, s.h])}, in front: ${front}`);
    say(s && s.w === 2 && s.x === 3118 && s.h === 1920 && front === 'org.kde.dolphin', 'it stands on the edge and takes no focus');
    shot(a, 'a-strip');
    for (let n = 0; n < 60 && a.pointer().x < 3118; n++) await a.move('mouse', 2, 0, 16);
    await wait(700);
    say((await mode(a)).mode === 'home', 'a file that only touches the edge stays here');
    await to(a, blank); await hold(false); await wait(500);
    say(!strip(a) && has(a, 'src/a1.txt') && !has(b, 'target/a1.txt'), 'let go at home: nothing sent, the strip is gone');

    await grab(a, spot(1)); await to(a, [3060, 600]);
    say(await push(8, 'driving'), 'pushed against the edge it goes over');
    await to(b, blank); await wait(300); await hold(false); await wait(300);
    say(!strip(a) && !strip(b), 'the strip is gone with the button');
    await arrives('a file into the folder of b', b, 'target/a1.txt');
    say(has(a, 'src/a1.txt'), 'and it is still on a');
    await push(-8, 'home');

    await click(a, blank); await a.press(29, 30); await wait(300);
    await grab(a, spot(0)); await to(a, [3060, 600]);
    say(await push(8, 'driving'), 'several files go over');
    await to(b, [2500, 400]); await wait(300); await hold(false);
    await arrives('three files and a folder onto the desktop of b', b, 'Desktop/a1.txt', 'Desktop/a2.txt', 'Desktop/a3.txt', 'Desktop/folder/inner.txt');
    shot(b, 'b-after');

    await grab(b, spot(1)); await to(b, [600, 600]); await wait(300);
    say((await mode(a)).mode === 'driving' && !strip(b), 'a file moved inside b stays on b');
    await to(b, [60, 600]);
    say(await push(-8, 'home'), 'pushed against the edge it comes home');
    await to(a, blank); await wait(300); await hold(false);
    await arrives('a file of b into the folder of a', a, 'src/b1.txt');

    say(await tests.over(), 'the mouse is on b');
    await click(b, blank); await a.press(29, 30); await wait(300);
    await grab(b, spot(0)); await to(b, [60, 600]);
    await push(-8, 'home');
    await to(a, [1700, 950]); await wait(300); await hold(false);
    await arrives('several files and a folder of b onto the desktop of a', a, 'Desktop/b1.txt', 'Desktop/b2.txt', 'Desktop/folder/inner.txt');

    for (const [from, there, file] of [[a, b, 'src/a2.txt'], [b, a, 'target/b2.txt']]) {
      await from.page(`Promise.resolve(${API}.sendFiles(${JSON.stringify([`/home/user/${file}`])})).then(() => 1)`);
      await arrives(`Send files from ${from.name}`, there, `Downloads/${path.basename(file)}`);
      from.run(['hyprctl', 'dispatch', 'hl.dsp.window.close({ window = "class:^[Tt]win[Dd]esk$" })']);
      await wait(500);
    }
    a.run(['hyprctl', 'dispatch', 'hl.dsp.window.close({ window = "title:^Downloads" })']); await wait(500);
    await click(a, spot(3)); await a.press(29, 56, 46); await wait(1200);
    await tests.over(); await click(b, blank); await a.press(29, 56, 47);
    await arrives('Ctrl+Alt+C on a, Ctrl+Alt+V on b', b, 'target/a3.txt');
    await click(b, blank); await a.press(29, 30); await wait(300); await a.press(29, 56, 46); await wait(1200);
    await push(-8, 'home'); await click(a, blank); await a.press(29, 56, 47);
    await arrives('Ctrl+Alt+C on b, Ctrl+Alt+V on a', a, 'src/b3.txt');
    shot(a, 'a-after');
    for (const c of [a, b]) note(`${c.name}: ` + String(spawnSync('grep', ['-hE', '\\[drag\\]|fetch', `${desk}/logs/app-${c.name}.log`]).stdout).trim().split('\n').slice(-12).join('\n       '));
  },

  async shots() {
    a.module('window');
    await wait(2500);
    a.run(['grim', '-o', 'WAYLAND-1', `${desk}/logs/window.png`]);
  },
};

(async () => {
  try {
    for (const t of process.argv.slice(2)) { console.log(`== ${t}`); await (tests[t] || require(path.resolve(t)))({ a, b, tests, say, note, until, wait, mode }); }
  } catch (e) { say(false, e.stack); }
  for (const c of ['a', 'b']) if (failed) console.log(`-- log of ${c}\n` + String(spawnSync('tail', ['-n', '25', `${desk}/logs/app-${c}.log`]).stdout).slice(-3000));
  console.log('-- tried to reach outside\n' + (fs.existsSync(`${desk}/cable.log`) ? fs.readFileSync(`${desk}/cable.log`, 'utf8') : ''));
  if (process.env.DESK_KEEP) {
    for (const c of [a, b]) spawnSync('cp', ['-r', c.dataFile('.'), `${desk}/logs/data-${c.name}`]);
    spawnSync('cp', ['-r', `${desk}/logs`, process.env.DESK_KEEP]);
  }
  process.exit(failed ? 1 : 0);
})();
