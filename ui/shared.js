// ===== shared by the browser window, the welcome window and the mobile apps =====
const $ = (s) => document.querySelector(s);
const send = (o) => window.ipc.postMessage(JSON.stringify(o));
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const hostOf = (u) => { try { return new URL(u).hostname.replace(/^www\./, ''); } catch (e) { return ''; } };

// "orbit" is the house palette: the slate of the logo with its amber moon. The others are alternatives.
const THEMES = {
  orbit:    { ink: '#141a24', dusk: '#1d2533', lift: '#2b3548', mist: '#ebeef4', dim: '#8e9bb0', ring: '#e9a23b', sun: '#ffd27a' },
  midnight: { ink: '#141a3a', dusk: '#232b5c', lift: '#303a78', mist: '#e8ebff', dim: '#9aa3d6', ring: '#7c8cff', sun: '#ffb347' },
  nebula:   { ink: '#1a0f2e', dusk: '#2b1a4d', lift: '#42286e', mist: '#f2e9ff', dim: '#b79fe3', ring: '#c084fc', sun: '#ff9ecb' },
  aurora:   { ink: '#0a1e25', dusk: '#112f3b', lift: '#1b4a5a', mist: '#e2fbff', dim: '#86b9c4', ring: '#2dd4bf', sun: '#a3e635' },
  ember:    { ink: '#22110e', dusk: '#391c16', lift: '#59291f', mist: '#fff0e6', dim: '#d1a28f', ring: '#fb7185', sun: '#fbbf24' },
  daylight: { ink: '#f3f1ec', dusk: '#e6e2d9', lift: '#cfc9bb', mist: '#1d2230', dim: '#6a6f7c', ring: '#c4790e', sun: '#8a5a00' },
  mono:     { ink: '#101010', dusk: '#1d1d1d', lift: '#333333', mist: '#f2f2f2', dim: '#9a9a9a', ring: '#d0d0d0', sun: '#ffffff' }
};
const THEME_NAMES = { orbit: 'Orbit', midnight: 'Midnight', nebula: 'Nebula', aurora: 'Aurora', ember: 'Ember', daylight: 'Daylight', mono: 'Mono' };
const ENGINES = {
  duckduckgo: ['DuckDuckGo', 'https://duckduckgo.com/?q=%s'], google: ['Google', 'https://www.google.com/search?q=%s'],
  bing: ['Bing', 'https://www.bing.com/search?q=%s'], brave: ['Brave Search', 'https://search.brave.com/search?q=%s'],
  ecosia: ['Ecosia', 'https://www.ecosia.org/search?q=%s'], startpage: ['Startpage', 'https://www.startpage.com/do/search?q=%s']
};
const CATALOG = [['YouTube', 'https://www.youtube.com'], ['Twitch', 'https://www.twitch.tv'], ['Roblox', 'https://www.roblox.com'], ['Reddit', 'https://www.reddit.com'],
  ['Wikipedia', 'https://www.wikipedia.org'], ['GitHub', 'https://github.com'], ['Spotify', 'https://open.spotify.com'], ['Weather', 'https://weather.com'],
  ['Google', 'https://www.google.com'], ['Gmail', 'https://mail.google.com'], ['Discord', 'https://discord.com'], ['X', 'https://x.com'],
  ['Netflix', 'https://www.netflix.com'], ['Amazon', 'https://www.amazon.com'], ['Maps', 'https://www.openstreetmap.org'], ['Pinterest', 'https://www.pinterest.com']];
const PALETTE = ['#e9a23b', '#8e9bb0', '#d9674b', '#6fae9a', '#c9b37a', '#7f9bc0', '#b98a6a', '#9fb27a'];
const TERMS = {
  planet: { add: 'New planet', one: 'planet', find: 'Finding your planet', found: 'Found your planet!', ask: 'Is this your planet?', no: 'Not it \u2014 moving on\u2026', sub: 'Planet' },
  tab: { add: 'New tab', one: 'tab', find: 'Loading', found: 'Loaded!', ask: 'Is this the page?', no: 'Nope \u2014 next one\u2026', sub: 'Tab' }
};

// ---------- settings (saved to disk by the native side) ----------
const defaults = () => ({
  setup: false, name: '', look: 'theme', hue: 215, sat: 40, grain: 0, mode: 'dark', theme: 'orbit', accent: '', sun: '',
  round: 'normal', tabw: 'normal', motion: 'full', compact: false, restore: 'home', historyOn: true,
  greet: true, date: true, clock: true, logoOn: true, stars: true, recentOn: true, iconMode: 'service', tile: 'm',
  picks: CATALOG.slice(0, 8).map(([n, u]) => ({ n, u })),
  engine: 'duckduckgo', customEngine: '', newtab: 'home', startUrl: '',
  loader: 'solar', loadSpeed: 'normal', fakeSites: true, hold: true, term: 'planet',
  bookmarks: [], history: [], pinned: [], session: []
});
const saved = window.__state || {};
const S = Object.assign(defaults(), saved.S || {});
for (const k of ['picks', 'bookmarks', 'history', 'pinned', 'session']) if (!Array.isArray(S[k])) S[k] = defaults()[k];
if (saved.S && !('look' in saved.S)) S.look = 'theme'; // settings saved before gradients existed keep their theme
const loadTimes = saved.loadTimes || {};
let saveT;
const save = () => { if (window.__noSave) return; clearTimeout(saveT); saveT = setTimeout(() => send({ t: 'save', json: JSON.stringify({ S, loadTimes }) }), 250); };
const T = () => TERMS[S.term] || TERMS.planet;
const speedF = () => ({ fast: .65, normal: 1, slow: 1.5 }[S.loadSpeed] || 1);

// ---------- colours: a gradient made from one hue, or a theme ----------
function gradientColors() {
  const h = S.hue, s = S.sat, dark = S.mode === 'dark' || (S.mode === 'auto' && matchMedia('(prefers-color-scheme: dark)').matches);
  const hsl = (hh, ss, ll) => `hsl(${((hh % 360) + 360) % 360} ${Math.round(ss)}% ${ll}%)`;
  return dark
    ? { ink: hsl(h, s * .55, 9), dusk: hsl(h, s * .5, 15), lift: hsl(h, s * .45, 25), mist: hsl(h, 70, 94), dim: hsl(h, 30, 72), ring: hsl(h + 8, Math.max(60, s), 70), sun: hsl(h + 160, 90, 68), g1: hsl(h, s * .7, 24), g2: hsl(h + 55, s * .7, 14) }
    : { ink: hsl(h, 70, 96), dusk: hsl(h, 55, 91), lift: hsl(h, 40, 82), mist: hsl(h, 55, 16), dim: hsl(h, 22, 40), ring: hsl(h, Math.max(60, s), 52), sun: hsl(h + 170, 90, 48), g1: hsl(h, s, 90), g2: hsl(h + 55, s, 82) };
}
const colors = () => { const c = Object.assign({}, S.look === 'gradient' ? gradientColors() : (THEMES[S.theme] || THEMES.orbit)); if (S.accent) c.ring = S.accent; if (S.sun) c.sun = S.sun; return c; };
const logoUri = (c) => 'url("data:image/svg+xml,' + encodeURIComponent(`<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 128 128' fill='none' stroke-linecap='round'><circle cx='64' cy='64' r='29' stroke='${c.mist}' stroke-width='12'/><ellipse cx='64' cy='64' rx='53' ry='19' transform='rotate(-38 64 64)' stroke='${c.ring}' stroke-width='12'/><circle cx='106' cy='29' r='10' fill='${c.sun}'/></svg>`) + '")';
function applyTheme() {
  const c = colors(), st = document.documentElement.style, grad = S.look === 'gradient';
  for (const k of ['ink', 'dusk', 'lift', 'mist', 'dim', 'ring', 'sun']) st.setProperty('--' + k, c[k]);
  st.setProperty('--logo', logoUri(c));
  st.setProperty('--g1', grad ? c.g1 : c.ink); st.setProperty('--g2', grad ? c.g2 : c.ink);
  st.setProperty('--barbg', grad ? `color-mix(in srgb, ${c.dusk} 55%, transparent)` : c.dusk);
  st.setProperty('--grain', grad ? String(S.grain / 100 * .4) : '0');
  st.setProperty('--rtab', S.round === 'sharp' ? '4px' : S.round === 'round' ? '16px' : '10px');
  st.setProperty('--rin', S.round === 'sharp' ? '6px' : S.round === 'round' ? '999px' : '16px');
  st.setProperty('--rin2', S.round === 'sharp' ? '10px' : S.round === 'round' ? '999px' : '24px');
  st.setProperty('--tile', { s: '44px', m: '54px', l: '68px' }[S.tile] || '54px');
  const b = document.body.classList; b.toggle('m-calm', S.motion === 'calm'); b.toggle('m-off', S.motion === 'off');
}

// ---------- Orbit's own icon set: one stroke style, with a small sun-coloured dot as the signature ----------
const IC = {
  back: '<path d="M19 12H5M11 6l-6 6 6 6"/>', fwd: '<path d="M5 12h14M13 6l6 6-6 6"/>',
  reload: '<path d="M20 12a8 8 0 1 1-2.6-5.9M20 4.5v4h-4"/>', plus: '<path d="M12 5v14M5 12h14"/>', x: '<path d="M6 6l12 12M18 6L6 18"/>',
  sliders: '<path d="M4 6h16M4 12h16M4 18h16"/><circle class="k k1" cx="15" cy="6" r="2.3"/><circle class="k k2" cx="8.5" cy="12" r="2.3"/><circle class="k k3" cx="16" cy="18" r="2.3"/>',
  look: '<path d="M12 3a9 9 0 1 0 0 18c1.2 0 1.8-.9 1.8-1.8 0-.5-.2-.9-.5-1.3-.3-.4-.4-1 .1-1.5.4-.4 1-.5 1.6-.5H17a4 4 0 0 0 4-4c0-5-4-9-9-9z"/><circle cx="7.6" cy="11.2" r="1.1"/><circle cx="10.2" cy="7.2" r="1.1"/><circle class="a" cx="15.2" cy="7.6" r="1.5"/>',
  home: '<path d="M3.5 11.5 12 4l8.5 7.5"/><path d="M6 10v9a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1v-9"/><path d="M10 20v-5.5h4V20"/><circle class="a" cx="19" cy="4.8" r="1.5"/>',
  search: '<circle cx="10.5" cy="10.5" r="6.3"/><path d="M15.3 15.3 20 20"/><circle class="a" cx="19" cy="5.5" r="1.5"/>',
  load: '<circle cx="12" cy="12" r="4.4"/><ellipse cx="12" cy="12" rx="9.5" ry="3.5" transform="rotate(-30 12 12)"/><circle class="a" cx="20.2" cy="7.3" r="1.6"/>',
  words: '<path d="M5 4.5h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-6.2L8 20.5V16.5H5a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2z"/><path d="M7.5 9.2h9M7.5 12.2h5"/><circle class="a" cx="16" cy="12.2" r="1.2"/>',
  data: '<ellipse cx="12" cy="6" rx="8" ry="3"/><path d="M4 6v6c0 1.7 3.6 3 8 3s8-1.3 8-3V6M4 12v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6"/><circle class="a" cx="17" cy="18" r="1.2"/>',
  planets: '<rect x="3.5" y="6" width="17" height="13" rx="2.5"/><path d="M3.5 10h17M8 6V4.5"/><circle class="a" cx="17" cy="14.5" r="1.3"/>',
  keys: '<rect x="3" y="6" width="18" height="12" rx="2.5"/><path d="M7 10h.01M10.5 10h.01M14 10h.01M17 10h.01M8 14h8"/><circle class="a" cx="17.5" cy="14" r="1.1"/>',
  hello: '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/><circle class="a" cx="18.5" cy="17.5" r="1.6"/>',
  launch: '<path d="M12 3c3.2 1.9 4.8 5 4.8 8.4L15 14H9l-1.8-2.6C7.2 8 8.8 4.9 12 3z"/><circle cx="12" cy="9.3" r="1.5"/><path d="M9.8 14l-1 3.8 3.2-1.6 3.2 1.6-1-3.8"/><circle class="a" cx="12" cy="20.4" r="1.2"/>',
  star: '<path d="M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 17l-5.2 2.7 1-5.9L3.5 9.7l5.9-.8z"/>',
  starf: '<path fill="currentColor" d="M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 17l-5.2 2.7 1-5.9L3.5 9.7l5.9-.8z"/>',
  lock: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  globe: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.8 2.5 2.8 14.5 0 17M12 3.5c-2.8 2.5-2.8 14.5 0 17"/>',
  pin: '<path d="M9 4h6l-1 6 3 3H7l3-3z"/><path d="M12 13v7"/>',
  history: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
  zoom: '<circle cx="11" cy="11" r="6"/><path d="M16 16l4 4M11 8.5v5M8.5 11h5"/>',
  compact: '<rect x="3.5" y="5" width="17" height="14" rx="2.5"/><path d="M3.5 9h17"/>',
  full: '<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>',
  copy: '<rect x="8" y="8" width="11" height="11" rx="2"/><path d="M5 15V6a2 2 0 0 1 2-2h8"/>',
  code: '<path d="M8.5 8 4 12l4.5 4M15.5 8 20 12l-4.5 4M13.5 5l-3 14"/>',
  trash: '<path d="M5 7h14M10 7V4.5h4V7M7 7l1 12h8l1-12"/>',
  undo: '<path d="M5 9h9a5 5 0 0 1 0 10H8M8.5 5.5 5 9l3.5 3.5"/>',
  calc: '<rect x="5" y="3.5" width="14" height="17" rx="2.5"/><path d="M8.5 8h7M8.5 12h2M13.5 12h2M8.5 16h2M13.5 16h2"/>',
  top: '<path d="M12 20V6M6.5 11.5 12 6l5.5 5.5M5 3.5h14"/>',
  find: '<circle cx="10.5" cy="10.5" r="6.3"/><path d="M15.3 15.3 20 20M8 10.5h5"/>',
  down: '<path d="M12 4v10M7.5 10 12 14.5 16.5 10M5 19h14"/>',
  command: '<path d="M9 9h6v6H9zM9 9V7a2 2 0 1 0-2 2h2zM15 9V7a2 2 0 1 1 2 2h-2zM9 15v2a2 2 0 1 1-2-2h2zM15 15v2a2 2 0 1 0 2-2h-2z"/>',
  dots: '<circle cx="5" cy="12" r="1.6"/><circle cx="12" cy="12" r="1.6"/><circle cx="19" cy="12" r="1.6"/>',
  share: '<path d="M12 15V4M8 8l4-4 4 4M5 12v6a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-6"/>'
};
const ic = (n) => `<svg class="ic" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${IC[n] || ''}</svg>`;

// ---------- the animated logo; p keeps the svg ids unique when it appears twice ----------
const logoSvg = (p) => `<svg class="homelogo" viewBox="0 0 128 128" fill="none" role="img" aria-label="Orbit"><defs>
<mask id="${p}Hide" maskUnits="userSpaceOnUse" x="-40" y="-40" width="210" height="210"><rect x="-40" y="-40" width="210" height="210" fill="#fff"/><circle cx="64" cy="64" r="33" fill="#000"/></mask>
<mask id="${p}HideRing" maskUnits="userSpaceOnUse" x="-40" y="-40" width="210" height="210"><rect x="-40" y="-40" width="210" height="210" fill="#fff"/><circle cx="64" cy="64" r="38" fill="#000"/></mask>
<mask id="${p}Gap" maskUnits="userSpaceOnUse" x="-40" y="-40" width="210" height="210"><rect x="-40" y="-40" width="210" height="210" fill="#fff"/><g transform="rotate(-38 64 64)"><path d="M11 64A53 19 0 0 0 117 64" fill="none" stroke="#000" stroke-width="17" stroke-linecap="round"/></g></mask></defs>
<g transform="rotate(-38 64 64)" mask="url(#${p}HideRing)"><path class="lo" d="M11 64A53 19 0 0 1 117 64" pathLength="100"/></g>
<g class="lpg"><circle class="lp" cx="64" cy="64" r="29" mask="url(#${p}Gap)"/></g>
<g transform="rotate(-38 64 64)"><path class="lo" d="M11 64A53 19 0 0 0 117 64" pathLength="100"/></g>
<g class="mg" transform="rotate(-38 64 64)" mask="url(#${p}Hide)"><circle class="ld" r="7.5" opacity="0"><animateMotion dur="7s" repeatCount="indefinite" path="M117 64A53 19 0 1 1 11 64A53 19 0 1 1 117 64"/><animate attributeName="opacity" values="0;1;1" keyTimes="0;.5;1" calcMode="discrete" dur="7s" repeatCount="indefinite"/></circle></g>
<g class="mg" transform="rotate(-38 64 64)"><circle class="ld" r="7.5"><animateMotion dur="7s" repeatCount="indefinite" path="M117 64A53 19 0 1 1 11 64A53 19 0 1 1 117 64"/><animate attributeName="opacity" values="1;0;0" keyTimes="0;.5;1" calcMode="discrete" dur="7s" repeatCount="indefinite"/></circle></g></svg>`;

// ---------- small html builders used everywhere ----------
const iconSrc = (u) => {
  const h = hostOf(u); if (!h || S.iconMode === 'letters') return '';
  return S.iconMode === 'direct' ? `https://${h}/favicon.ico` : `https://www.google.com/s2/favicons?domain=${encodeURIComponent(h)}&sz=128`;
};
const tileHtml = (p) => { const src = iconSrc(p.u); return `<span class="ti">${src ? `<img src="${esc(src)}" alt="" onload="this.parentNode.classList.add('ok')" onerror="this.remove()">` : ''}<b>${esc((p.n || '?')[0].toUpperCase())}</b></span>`; };
const segHtml = (k, o, v) => `<div class="seg" data-k="${k}">${o.map(([val, l]) => `<button data-v="${val}" class="${v === val ? 'on' : ''}">${l}</button>`).join('')}</div>`;
const engineName = () => S.engine === 'custom' ? 'your search' : (ENGINES[S.engine] || ENGINES.duckduckgo)[0];
const engineUrl = () => (S.engine === 'custom' && /%s/.test(S.customEngine)) ? S.customEngine : (ENGINES[S.engine] || ENGINES.duckduckgo)[1];
const looksUrl = (t) => /^[a-z][a-z0-9+.-]*:\/\//i.test(t) || /^localhost(:\d+)?(\/.*)?$/i.test(t) || (/^[^\s]+\.[^\s]{2,}$/.test(t) && !/\s/.test(t));
function toUrl(text) {
  text = text.trim();
  if (!text) return '';
  if (/^[a-z][a-z0-9+.-]*:\/\//i.test(text)) return text;
  if (looksUrl(text)) return 'https://' + text;
  return engineUrl().replace('%s', encodeURIComponent(text));
}
