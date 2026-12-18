// ===== Orbit Sync =====
// Keeps settings, shortcuts and saved pages in step across PC, Android and iPhone, and lets you send a page
// from one device to another. Everything is encrypted on the device (AES-256-GCM, key from your passphrase)
// before it is uploaded, so the storage provider only ever sees ciphertext. Browsing history and open tabs
// are never uploaded. See docs/SYNC.md for the design and what comes next.
const DEVICE = window.__device || 'PC';
for (const [k, v] of Object.entries({ syncToken: '', syncGist: '', syncPass: '', syncTs: 0, syncSig: '', syncSeen: 0, lastSync: 0 })) if (!(k in S)) S[k] = v;
const SYNC_KEYS = ['name', 'look', 'hue', 'sat', 'grain', 'mode', 'theme', 'accent', 'sun', 'round', 'motion', 'engine', 'customEngine', 'picks', 'iconMode', 'tile', 'loader', 'loadSpeed', 'term', 'fakeSites', 'hold', 'greet', 'date', 'clock', 'logoOn', 'stars', 'recentOn', 'bookmarks'];
const syncSig = () => JSON.stringify(SYNC_KEYS.map(k => S[k]));
IC.sync = '<path d="M20 11a8 8 0 0 0-14-4M4 5v4h4M4 13a8 8 0 0 0 14 4M20 19v-4h-4"/><circle class="a" cx="12" cy="12" r="1.6"/>';
IC.send = '<path d="M20 4 10 14M20 4l-6 16-4-6-6-4z"/>';

const Crypt = {
  enc: new TextEncoder(), dec: new TextDecoder(), cache: {},
  get ok() { return !!(window.crypto && crypto.subtle); },
  b64(u8) { let s = ''; u8.forEach(b => { s += String.fromCharCode(b); }); return btoa(s); },
  unb64(s) { return Uint8Array.from(atob(s), c => c.charCodeAt(0)); },
  async key(pass, saltB64) {
    const id = saltB64 + '|' + pass;
    if (this.cache[id]) return this.cache[id];
    const base = await crypto.subtle.importKey('raw', this.enc.encode(pass), 'PBKDF2', false, ['deriveKey']);
    return (this.cache[id] = await crypto.subtle.deriveKey({ name: 'PBKDF2', salt: this.unb64(saltB64), iterations: 250000, hash: 'SHA-256' }, base, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt']));
  },
  async seal(obj, key) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, this.enc.encode(JSON.stringify(obj))));
    return { iv: this.b64(iv), ct: this.b64(ct) };
  },
  async open(box, key) { return JSON.parse(this.dec.decode(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: this.unb64(box.iv) }, key, this.unb64(box.ct)))); }
};

const Sync = {
  msg: '', outbox: [], incoming: [], onIncoming: null, busy: false, tick: 0,
  get on() { return !!(S.syncToken && S.syncGist && S.syncPass); },
  set(msg) { this.msg = msg; const el = document.getElementById('syncmsg'); if (el) el.textContent = msg; },
  async api(path, opt = {}) {
    const r = await fetch('https://api.github.com' + path, Object.assign({}, opt, { headers: { Authorization: 'Bearer ' + S.syncToken, Accept: 'application/vnd.github+json', 'Content-Type': 'application/json' } }));
    if (!r.ok) throw new Error(r.status === 401 ? 'GitHub did not accept that token.' : 'GitHub answered ' + r.status + '.');
    return r.json();
  },
  async readBlob(g) {
    const f = g.files && g.files['orbit-sync.json'];
    if (!f || !f.content) return null;
    try { return JSON.parse(f.content); } catch (e) { return null; }
  },
  async connect(token, pass) {
    if (!Crypt.ok) return this.set('This window cannot encrypt, so sync stays off.');
    if (!token.trim() || pass.length < 8) return this.set('Enter a token and a passphrase of at least 8 characters.');
    S.syncToken = token.trim(); S.syncPass = pass; this.set('Connecting\u2026');
    try {
      const list = await this.api('/gists?per_page=100');
      let g = list.find(x => x.files && x.files['orbit-sync.json']), blob = g ? await this.readBlob(await this.api('/gists/' + g.id)) : null;
      if (!g || !blob || !blob.salt) {
        const salt = Crypt.b64(crypto.getRandomValues(new Uint8Array(16)));
        const box = await Crypt.seal({ ts: 0, data: {}, inbox: [] }, await Crypt.key(pass, salt));
        const content = JSON.stringify(Object.assign({ v: 2, salt }, box));
        g = g ? await this.api('/gists/' + g.id, { method: 'PATCH', body: JSON.stringify({ files: { 'orbit-sync.json': { content } } }) })
              : await this.api('/gists', { method: 'POST', body: JSON.stringify({ description: 'Orbit sync (encrypted)', public: false, files: { 'orbit-sync.json': { content } } }) });
      } else {
        try { await Crypt.open(blob, await Crypt.key(pass, blob.salt)); } catch (e) { throw new Error('That passphrase does not match your other devices.'); }
      }
      S.syncGist = g.id; S.syncTs = 0; S.syncSig = syncSig(); S.syncSeen = Date.now(); // adopt the cloud copy if there is one
      save(); this.busy = false; await this.now();
    } catch (e) { S.syncToken = ''; S.syncGist = ''; S.syncPass = ''; save(); this.set(e.message || String(e)); }
  },
  disconnect() { S.syncToken = ''; S.syncGist = ''; S.syncPass = ''; S.syncSig = ''; save(); this.set(''); },
  async now() {
    if (!this.on || this.busy) return;
    if (!Crypt.ok) return this.set('This window cannot encrypt, so sync is paused.');
    this.busy = true; this.set('Syncing\u2026');
    try {
      const g = await this.api('/gists/' + S.syncGist), blob = await this.readBlob(g);
      if (!blob || !blob.salt) throw new Error('The sync file is missing. Disconnect and connect again.');
      const key = await Crypt.key(S.syncPass, blob.salt);
      let remote;
      try { remote = Object.assign({ ts: 0, data: {}, inbox: [] }, await Crypt.open(blob, key)); } catch (e) { throw new Error('Could not decrypt. Is the passphrase the same on every device?'); }
      const mine = syncSig(); let write = false;
      if (mine !== S.syncSig) S.syncTs = Date.now();   // something here changed since the last sync
      const pick = () => { const d = {}; SYNC_KEYS.forEach(k => { d[k] = S[k]; }); return d; };
      if (!remote.ts) { remote.data = pick(); remote.ts = S.syncTs = Date.now(); S.syncSig = mine; write = true; }
      else if (remote.ts > S.syncTs) {                  // the cloud copy is newer: take it
        SYNC_KEYS.forEach(k => { if (k in remote.data) S[k] = remote.data[k]; });
        S.syncTs = remote.ts; S.syncSig = syncSig();
        if (typeof applyAll === 'function') applyAll();
      } else if (S.syncTs > remote.ts) { remote.data = pick(); remote.ts = S.syncTs; S.syncSig = mine; write = true; }
      else S.syncSig = mine;
      const now = Date.now();
      remote.inbox = (remote.inbox || []).filter(i => now - i.ts < 7 * 864e5);
      if (this.outbox.length) { remote.inbox.push(...this.outbox); this.outbox = []; write = true; }
      remote.inbox = remote.inbox.slice(-30);
      const fresh = remote.inbox.filter(i => i.from !== DEVICE && i.ts > S.syncSeen);
      if (fresh.length) { this.incoming.push(...fresh); S.syncSeen = Math.max(...fresh.map(i => i.ts)); if (this.onIncoming) this.onIncoming(fresh); }
      if (write) {
        const box = await Crypt.seal(remote, key);
        await this.api('/gists/' + S.syncGist, { method: 'PATCH', body: JSON.stringify({ files: { 'orbit-sync.json': { content: JSON.stringify(Object.assign({ v: 2, salt: blob.salt }, box)) } } }) });
      }
      S.lastSync = Date.now(); save(); this.set('Synced at ' + new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }));
    } catch (e) { this.set(e.message || String(e)); }
    this.busy = false;
  },
  send(u, t) { if (!this.on || !u) return false; this.outbox.push({ id: Math.random().toString(36).slice(2), u, t: t || hostOf(u), from: DEVICE, ts: Date.now() }); this.now(); return true; }
};
setInterval(() => { if (window.__noSave || !Sync.on) return; if (syncSig() !== S.syncSig || ++Sync.tick % 3 === 0) Sync.now(); }, 20000);
setTimeout(() => { if (!window.__noSave && Sync.on) Sync.now(); }, 2500);

function syncHtml() {
  const row = (t, d, c) => `<div class="row"><div class="lab"><strong>${t}</strong>${d ? `<small>${d}</small>` : ''}</div><div class="ctl">${c}</div></div>`;
  if (!Sync.on) return `<div class="row col"><div class="lab"><strong>Connect your devices</strong><small>Settings, shortcuts and saved pages are encrypted on this device with your passphrase and stored as one private file in your own GitHub account. Orbit never sees them, and GitHub only sees scrambled data. Use the same token and passphrase on every device. Browsing history and open tabs are never uploaded.</small></div>` +
    `<div class="addrow"><input class="tx" id="sync-token" type="password" placeholder="GitHub token (gist permission only)" spellcheck="false" autocomplete="off"></div>` +
    `<div class="addrow"><input class="tx" id="sync-pass" type="password" placeholder="Passphrase (8+ characters, not recoverable)" spellcheck="false" autocomplete="off"><button class="btn pri" data-sync="connect">Connect</button></div>` +
    `<div><button class="btn" data-sync="token">Make a token on GitHub</button></div><small id="syncmsg" style="color:var(--sun)">${esc(Sync.msg)}</small></div>`;
  return row('Sync is on', 'This device is called \u201c' + DEVICE + '\u201d. Data is encrypted before it leaves this device.', '<button class="btn" data-sync="now">Sync now</button><button class="btn bad" data-sync="off">Disconnect</button>') +
    `<div class="row"><small id="syncmsg" style="color:var(--sun)">${esc(Sync.msg || (S.lastSync ? 'Last synced ' + new Date(S.lastSync).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : ''))}</small></div>`;
}
// returns true when the click was a sync button; renderSync() is provided by each page
function syncClick(e) {
  const b = e.target.closest('[data-sync]'); if (!b) return false;
  const a = b.dataset.sync, val = (id) => ((document.getElementById(id) || {}).value || '');
  if (a === 'connect') Sync.connect(val('sync-token'), val('sync-pass')).then(() => renderSync());
  else if (a === 'now') Sync.now().then(() => renderSync());
  else if (a === 'off') { Sync.disconnect(); renderSync(); }
  else if (a === 'token' && window.orbit && orbit.open) orbit.open('https://github.com/settings/tokens/new?scopes=gist&description=Orbit%20sync');
  return true;
}
