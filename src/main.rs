#![cfg_attr(all(not(debug_assertions), target_os = "windows"), windows_subsystem = "windows")]

//! Orbit for desktop. Two kinds of window:
//!  - the welcome window (ui/welcome.html), shown on first run or when you ask for it
//!  - the browser window: one webview draws the browser UI (ui/index.html) and every
//!    "planet" (tab) is its own child webview laid over the page area.

use std::{
    collections::HashMap,
    io::{Read, Write},
    net::TcpListener,
    path::PathBuf,
    sync::OnceLock,
    thread,
};

use serde_json::{json, Value};
use tao::{
    dpi::PhysicalPosition,
    event::{Event, WindowEvent},
    event_loop::{ControlFlow, EventLoopBuilder, EventLoopProxy, EventLoopWindowTarget},
    window::{Fullscreen, Icon, ResizeDirection, Window, WindowBuilder},
};
use wry::{NewWindowResponse, PageLoadEvent, Rect, WebView, WebViewBuilder};

const SHARED_CSS: &str = include_str!("../ui/shared.css");
const SHARED_JS: &str = include_str!("../ui/shared.js");
const SYNC_JS: &str = include_str!("../ui/sync.js");
const INDEX_HTML: &str = include_str!("../ui/index.html");
const WELCOME_HTML: &str = include_str!("../ui/welcome.html");

static UI_PORT: OnceLock<u16> = OnceLock::new();

fn ui_url(path: &str) -> String {
    format!("http://127.0.0.1:{}{}", UI_PORT.get().copied().unwrap_or(0), path)
}

/// Serves Orbit's own UI pages on 127.0.0.1 only. A loopback address counts as a secure context, which the
/// encrypted sync needs (the Web Crypto API is unavailable on plain in-memory pages). Nothing here is reachable
/// from the network, saved settings are never served (they are injected into the window directly), and requests
/// whose Host header is not exactly our own address are refused.
fn serve_ui() {
    let pages: Vec<(&'static str, String)> = vec![("/", assemble(INDEX_HTML)), ("/welcome", assemble(WELCOME_HTML))];
    let listener = TcpListener::bind("127.0.0.1:0").expect("could not open the local UI port");
    let port = listener.local_addr().map(|a| a.port()).unwrap_or(0);
    let _ = UI_PORT.set(port);
    thread::spawn(move || {
        for stream in listener.incoming().flatten() {
            let mut stream = stream;
            let mut buf = [0u8; 4096];
            let n = stream.read(&mut buf).unwrap_or(0);
            let req = String::from_utf8_lossy(&buf[..n]).to_string();
            let path = req.split_whitespace().nth(1).unwrap_or("/").split('?').next().unwrap_or("/").to_string();
            let want = format!("127.0.0.1:{port}");
            let host_ok = req.lines().any(|l| l.to_ascii_lowercase().starts_with("host:") && l[5..].trim() == want);
            let body = pages.iter().find(|(p, _)| *p == path).map(|(_, b)| b.clone());
            let (status, body) = match (host_ok, body) {
                (true, Some(b)) => ("200 OK", b),
                (false, _) => ("403 Forbidden", String::new()),
                _ => ("404 Not Found", String::new()),
            };
            let head = format!(
                "HTTP/1.1 {status}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {}\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n",
                body.len()
            );
            let _ = stream.write_all(head.as_bytes());
            let _ = stream.write_all(body.as_bytes());
        }
    });
}

fn assemble(html: &str) -> String {
    let js = format!("{}\n{}", SHARED_JS, SYNC_JS);
    html.replace("/*SHARED_CSS*/", SHARED_CSS).replace("/*SHARED_JS*/", &js)
}

/// Injected into every page: reports favicon / url changes and forwards shortcuts.
const PAGE_JS: &str = r#"
(() => {
  if (window.__orbit) return; window.__orbit = 1;
  const post = (o) => { try { window.ipc.postMessage(JSON.stringify(o)); } catch (e) {} };
  const icon = () => { const l = document.querySelector('link[rel~="icon"]'); return l ? l.href : location.origin + '/favicon.ico'; };
  const meta = () => post({ t: 'meta', url: location.href, icon: icon() });
  addEventListener('DOMContentLoaded', meta);
  addEventListener('load', meta);
  addEventListener('popstate', () => post({ t: 'meta', url: location.href }));
  for (const m of ['pushState', 'replaceState']) {
    const orig = history[m];
    history[m] = function () { const r = orig.apply(this, arguments); post({ t: 'meta', url: location.href }); return r; };
  }
  addEventListener('keydown', (e) => {
    const c = e.ctrlKey || e.metaKey, key = e.key, kl = key.toLowerCase(); let k = null;
    if (c && !e.altKey) {
      if (kl === 'tab') k = e.shiftKey ? 'prev' : 'next';
      else if (key === '=' || key === '+') k = 'zoomin';
      else if (key === '-' || key === '_') k = 'zoomout';
      else if (!e.shiftKey) k = { t: 'new', w: 'close', l: 'launcher', ' ': 'launcher', r: 'reload', ',': 'settings', f: 'find', d: 'bookmark', '0': 'zoomreset' }[kl] || null;
      else k = { t: 'reopen', o: 'overview', c: 'compact' }[kl] || null;
    }
    if (e.altKey && key === 'ArrowLeft') k = 'back';
    if (e.altKey && key === 'ArrowRight') k = 'forward';
    if (key === 'F11') k = 'fullscreen';
    if (key === 'F12') k = 'devtools';
    if (k) { e.preventDefault(); post({ t: 'key', k }); }
  }, true);
})();
"#;

enum Ui {
    Chrome(String),
    Welcome(String),
    Meta { id: u64, title: Option<String>, icon: Option<String>, url: Option<String> },
    Load { id: u64, started: bool, url: String },
    Open(String),
    Key(String),
    Download { name: String, ok: bool },
}

struct Main {
    window: Window,
    chrome: WebView,
    pages: HashMap<u64, WebView>,
    top: f64,
}

struct Welcome {
    window: Window,
    #[allow(dead_code)]
    view: WebView,
}

fn rect(x: f64, y: f64, w: f64, h: f64) -> Rect {
    Rect {
        position: wry::dpi::LogicalPosition::new(x, y).into(),
        size: wry::dpi::LogicalSize::new(w, h).into(),
    }
}

fn inner(window: &Window) -> (f64, f64) {
    let s = window.inner_size().to_logical::<f64>(window.scale_factor());
    (s.width.max(1.0), s.height.max(1.0))
}

/// Pages fill the area under the toolbar. A small gap is kept at the sides and bottom so the
/// UI's resize edges stay grabbable (not when maximized).
fn page_rect(window: &Window, top: f64) -> Rect {
    let (w, h) = inner(window);
    let e = if window.is_maximized() || window.fullscreen().is_some() { 0.0 } else { 4.0 };
    rect(e, top, (w - 2.0 * e).max(1.0), (h - top - e).max(1.0))
}

fn relayout(m: &Main) {
    let (w, h) = inner(&m.window);
    let _ = m.chrome.set_bounds(rect(0.0, 0.0, w, h));
    for pg in m.pages.values() {
        let _ = pg.set_bounds(page_rect(&m.window, m.top));
    }
    let _ = m.chrome.evaluate_script(&format!("orbit.maxed({})", m.window.is_maximized()));
}

// ---------- settings file (%APPDATA%\Orbit\state.json) ----------
fn state_path() -> PathBuf {
    let base = std::env::var_os("APPDATA").map(PathBuf::from).unwrap_or_else(std::env::temp_dir);
    base.join("Orbit").join("state.json")
}

fn read_state() -> Value {
    std::fs::read_to_string(state_path())
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or(Value::Null)
}

fn write_state(v: &Value) {
    let path = state_path();
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let _ = std::fs::write(path, v.to_string());
}

/// Copies the welcome window's choices into the saved settings without touching anything else.
fn merge_state(base: &mut Value, patch: &Value) {
    if !base.is_object() {
        *base = json!({});
    }
    if !base["S"].is_object() {
        base["S"] = json!({});
    }
    if let (Some(b), Some(p)) = (base["S"].as_object_mut(), patch["S"].as_object()) {
        for (k, v) in p {
            b.insert(k.clone(), v.clone());
        }
    }
}

fn downloads_dir() -> Option<PathBuf> {
    std::env::var_os("USERPROFILE").map(|p| PathBuf::from(p).join("Downloads"))
}

/// Draws the Orbit logo (planet, ring, moon) on a dark rounded square for the window / taskbar icon.
fn make_icon() -> Option<Icon> {
    const N: usize = 64;
    const SS: usize = 3;
    let (cx, cy, k) = (64.0_f64, 64.0_f64, 0.78_f64);
    let (s, c) = ((-38.0_f64).to_radians().sin(), (-38.0_f64).to_radians().cos());
    let ring: Vec<(f64, f64)> = (0..240)
        .map(|i| {
            let t = i as f64 / 240.0 * std::f64::consts::TAU;
            let (ex, ey) = (53.0 * t.cos(), 19.0 * t.sin());
            (cx + k * (ex * c - ey * s), cy + k * (ex * s + ey * c))
        })
        .collect();
    let moon = (cx + k * 42.0, cy + k * -35.0);
    let mut rgba = vec![0u8; N * N * 4];
    for py in 0..N {
        for px in 0..N {
            let (mut r, mut g, mut b, mut hit) = (0.0, 0.0, 0.0, 0.0);
            for sy in 0..SS {
                for sx in 0..SS {
                    let x = (px as f64 + (sx as f64 + 0.5) / SS as f64) * 128.0 / N as f64;
                    let y = (py as f64 + (sy as f64 + 0.5) / SS as f64) * 128.0 / N as f64;
                    let (qx, qy) = (((x - 64.0).abs() - 36.0).max(0.0), ((y - 64.0).abs() - 36.0).max(0.0));
                    if qx.hypot(qy) > 28.0 {
                        continue;
                    }
                    let mut col = (0x14 as f64, 0x1a as f64, 0x24 as f64);
                    if ((x - cx).hypot(y - cy) - 29.0 * k).abs() < 4.5 * k {
                        col = (0xeb as f64, 0xee as f64, 0xf4 as f64);
                    }
                    let d = ring.iter().map(|p| (x - p.0).hypot(y - p.1)).fold(f64::MAX, f64::min);
                    if d < 4.5 * k {
                        col = (0xe9 as f64, 0xa2 as f64, 0x3b as f64);
                    }
                    if (x - moon.0).hypot(y - moon.1) < 7.0 * k {
                        col = (0xff as f64, 0xd2 as f64, 0x7a as f64);
                    }
                    r += col.0;
                    g += col.1;
                    b += col.2;
                    hit += 1.0;
                }
            }
            if hit > 0.0 {
                let i = (py * N + px) * 4;
                rgba[i] = (r / hit) as u8;
                rgba[i + 1] = (g / hit) as u8;
                rgba[i + 2] = (b / hit) as u8;
                rgba[i + 3] = (hit / (SS * SS) as f64 * 255.0) as u8;
            }
        }
    }
    Icon::from_rgba(rgba, N as u32, N as u32).ok()
}

// ---------- windows and webviews ----------
fn make_page(window: &Window, id: u64, top: f64, proxy: &EventLoopProxy<Ui>) -> wry::Result<WebView> {
    let (a, b, c, d, e) = (proxy.clone(), proxy.clone(), proxy.clone(), proxy.clone(), proxy.clone());
    WebViewBuilder::new()
        .with_bounds(page_rect(window, top))
        .with_visible(false)
        .with_initialization_script(PAGE_JS)
        .with_ipc_handler(move |req| {
            let v: Value = serde_json::from_str(req.body()).unwrap_or(Value::Null);
            match v["t"].as_str() {
                Some("meta") => {
                    let _ = a.send_event(Ui::Meta {
                        id,
                        title: None,
                        icon: v["icon"].as_str().map(String::from),
                        url: v["url"].as_str().map(String::from),
                    });
                }
                Some("key") => {
                    if let Some(k) = v["k"].as_str() {
                        let _ = a.send_event(Ui::Key(k.to_string()));
                    }
                }
                _ => {}
            }
        })
        .with_document_title_changed_handler(move |title| {
            let _ = b.send_event(Ui::Meta { id, title: Some(title), icon: None, url: None });
        })
        .with_on_page_load_handler(move |ev, url| {
            if url.starts_with("about:") {
                return;
            }
            let _ = c.send_event(Ui::Load { id, started: matches!(ev, PageLoadEvent::Started), url });
        })
        .with_new_window_req_handler(move |url, _| {
            let _ = d.send_event(Ui::Open(url));
            NewWindowResponse::Deny
        })
        .with_download_started_handler(|_url, dest| {
            if let (Some(name), Some(dir)) = (dest.file_name().map(|n| n.to_os_string()), downloads_dir()) {
                *dest = dir.join(name);
            }
            true
        })
        .with_download_completed_handler(move |_url, path, ok| {
            let name = path
                .as_ref()
                .and_then(|p| p.file_name())
                .map(|n| n.to_string_lossy().to_string())
                .unwrap_or_default();
            let _ = e.send_event(Ui::Download { name, ok });
        })
        .build_as_child(window)
}

fn make_main(target: &EventLoopWindowTarget<Ui>, proxy: &EventLoopProxy<Ui>, state: &Value) -> wry::Result<Main> {
    let window = WindowBuilder::new()
        .with_title("Orbit")
        .with_decorations(false)
        .with_window_icon(make_icon())
        .with_inner_size(tao::dpi::LogicalSize::new(1280.0, 820.0))
        .with_min_inner_size(tao::dpi::LogicalSize::new(640.0, 420.0))
        .build(target)
        .expect("could not create the browser window");
    let (w, h) = inner(&window);
    let p = proxy.clone();
    let init = format!("window.__state = {};", state);
    // the UI webview fills the whole window; page webviews are created later, so they sit on top of it
    let chrome = WebViewBuilder::new()
        .with_bounds(rect(0.0, 0.0, w, h))
        .with_background_color((20, 26, 36, 255))
        .with_initialization_script(init.as_str())
        .with_url(ui_url("/").as_str())
        .with_ipc_handler(move |req| {
            let _ = p.send_event(Ui::Chrome(req.body().to_string()));
        })
        .build_as_child(&window)?;
    Ok(Main { window, chrome, pages: HashMap::new(), top: 88.0 })
}

fn make_welcome(target: &EventLoopWindowTarget<Ui>, proxy: &EventLoopProxy<Ui>, state: &Value) -> wry::Result<Welcome> {
    let (ww, wh) = (980.0_f64, 680.0_f64);
    let mut wb = WindowBuilder::new()
        .with_title("Welcome to Orbit")
        .with_decorations(false)
        .with_resizable(false)
        .with_window_icon(make_icon())
        .with_inner_size(tao::dpi::LogicalSize::new(ww, wh));
    if let Some(m) = target.primary_monitor() {
        let (s, sf) = (m.size(), m.scale_factor());
        wb = wb.with_position(PhysicalPosition::new(
            ((s.width as f64 - ww * sf) / 2.0) as i32,
            ((s.height as f64 - wh * sf) / 2.0) as i32,
        ));
    }
    let window = wb.build(target).expect("could not create the welcome window");
    let p = proxy.clone();
    let init = format!("window.__state = {};", state);
    let view = WebViewBuilder::new()
        .with_background_color((20, 26, 36, 255))
        .with_initialization_script(init.as_str())
        .with_url(ui_url("/welcome").as_str())
        .with_ipc_handler(move |req| {
            let _ = p.send_event(Ui::Welcome(req.body().to_string()));
        })
        .build(&window)?;
    Ok(Welcome { window, view })
}

fn js_str(s: &str) -> String {
    serde_json::to_string(s).unwrap_or_else(|_| "\"\"".into())
}

fn main() -> wry::Result<()> {
    serve_ui();
    let event_loop = EventLoopBuilder::<Ui>::with_user_event().build();
    let proxy = event_loop.create_proxy();

    let state = read_state();
    let setup_done = state["S"]["setup"].as_bool().unwrap_or(false);
    let mut main: Option<Main> = None;
    let mut welcome: Option<Welcome> = None;
    // first run opens only the welcome window; the browser appears when you launch from it
    if setup_done {
        main = Some(make_main(&event_loop, &proxy, &state)?);
    } else {
        welcome = Some(make_welcome(&event_loop, &proxy, &state)?);
    }

    event_loop.run(move |event, target, flow| {
        *flow = ControlFlow::Wait;
        match event {
            Event::WindowEvent { window_id, event: wev, .. } => {
                let is_main = main.as_ref().map(|m| m.window.id() == window_id).unwrap_or(false);
                let is_welcome = welcome.as_ref().map(|w| w.window.id() == window_id).unwrap_or(false);
                if is_main {
                    match wev {
                        WindowEvent::CloseRequested => *flow = ControlFlow::Exit,
                        WindowEvent::Resized(_) => {
                            if let Some(m) = main.as_ref() {
                                relayout(m);
                            }
                        }
                        _ => {}
                    }
                } else if is_welcome {
                    if let WindowEvent::CloseRequested = wev {
                        welcome = None;
                        if main.is_none() {
                            *flow = ControlFlow::Exit;
                        }
                    }
                }
            }
            Event::UserEvent(ev) => match ev {
                Ui::Chrome(msg) => {
                    if let Some(m) = main.as_mut() {
                        let v: Value = serde_json::from_str(&msg).unwrap_or(Value::Null);
                        let id = v["id"].as_u64().unwrap_or(0);
                        match v["t"].as_str() {
                            Some("save") => {
                                if let Some(json) = v["json"].as_str() {
                                    if let Ok(val) = serde_json::from_str::<Value>(json) {
                                        write_state(&val);
                                    }
                                }
                            }
                            Some("layout") => {
                                if let Some(t) = v["top"].as_f64() {
                                    m.top = t.max(0.0);
                                    for pg in m.pages.values() {
                                        let _ = pg.set_bounds(page_rect(&m.window, m.top));
                                    }
                                }
                            }
                            Some("new") => match make_page(&m.window, id, m.top, &proxy) {
                                Ok(wv) => {
                                    m.pages.insert(id, wv);
                                }
                                Err(e) => eprintln!("could not create planet: {e}"),
                            },
                            Some("nav") => {
                                if let (Some(wv), Some(url)) = (m.pages.get(&id), v["url"].as_str()) {
                                    let _ = wv.load_url(url);
                                }
                            }
                            Some("close") => {
                                m.pages.remove(&id);
                            }
                            Some("view") => {
                                let shown = v["id"].as_u64();
                                for (pid, wv) in &m.pages {
                                    let _ = wv.set_visible(Some(*pid) == shown);
                                }
                                match shown.and_then(|i| m.pages.get(&i)) {
                                    Some(wv) => {
                                        let _ = wv.focus();
                                    }
                                    None => {
                                        let _ = m.chrome.focus();
                                    }
                                }
                            }
                            Some("back") => {
                                if let Some(wv) = m.pages.get(&id) {
                                    let _ = wv.evaluate_script("history.back()");
                                }
                            }
                            Some("forward") => {
                                if let Some(wv) = m.pages.get(&id) {
                                    let _ = wv.evaluate_script("history.forward()");
                                }
                            }
                            Some("reload") => {
                                if let Some(wv) = m.pages.get(&id) {
                                    let _ = wv.evaluate_script("location.reload()");
                                }
                            }
                            Some("zoom") => {
                                if let (Some(wv), Some(f)) = (m.pages.get(&id), v["f"].as_f64()) {
                                    let _ = wv.zoom(f);
                                }
                            }
                            Some("find") => {
                                if let Some(wv) = m.pages.get(&id) {
                                    let q = v["q"].as_str().unwrap_or("");
                                    let back = v["back"].as_bool().unwrap_or(false);
                                    let js = if q.is_empty() {
                                        "getSelection().removeAllRanges()".to_string()
                                    } else {
                                        format!("window.find({}, false, {}, true)", js_str(q), back)
                                    };
                                    let _ = wv.evaluate_script(&js);
                                }
                            }
                            Some("devtools") => {
                                if let Some(wv) = m.pages.get(&id) {
                                    wv.open_devtools();
                                }
                            }
                            Some("clear") => {
                                for wv in m.pages.values() {
                                    let _ = wv.clear_all_browsing_data();
                                }
                            }
                            Some("fullscreen") => {
                                let on = m.window.fullscreen().is_none();
                                m.window.set_fullscreen(if on { Some(Fullscreen::Borderless(None)) } else { None });
                                let _ = m.chrome.evaluate_script(&format!("orbit.fs({on})"));
                            }
                            Some("ontop") => m.window.set_always_on_top(v["v"].as_bool().unwrap_or(false)),
                            Some("welcome") => {
                                if welcome.is_none() {
                                    match make_welcome(target, &proxy, &read_state()) {
                                        Ok(w) => welcome = Some(w),
                                        Err(e) => eprintln!("could not open the welcome window: {e}"),
                                    }
                                }
                            }
                            // custom title bar: the UI asks us to move / resize / minimise / maximise / close
                            Some("drag") => {
                                let _ = m.window.drag_window();
                            }
                            Some("min") => m.window.set_minimized(true),
                            Some("max") => m.window.set_maximized(!m.window.is_maximized()),
                            Some("quit") => *flow = ControlFlow::Exit,
                            Some("resize") => {
                                let dir = match v["d"].as_str() {
                                    Some("n") => Some(ResizeDirection::North),
                                    Some("s") => Some(ResizeDirection::South),
                                    Some("e") => Some(ResizeDirection::East),
                                    Some("w") => Some(ResizeDirection::West),
                                    Some("ne") => Some(ResizeDirection::NorthEast),
                                    Some("nw") => Some(ResizeDirection::NorthWest),
                                    Some("se") => Some(ResizeDirection::SouthEast),
                                    Some("sw") => Some(ResizeDirection::SouthWest),
                                    _ => None,
                                };
                                if let Some(d) = dir {
                                    let _ = m.window.drag_resize_window(d);
                                }
                            }
                            _ => {}
                        }
                    }
                }
                Ui::Welcome(msg) => {
                    let v: Value = serde_json::from_str(&msg).unwrap_or(Value::Null);
                    match v["t"].as_str() {
                        Some("drag") => {
                            if let Some(w) = welcome.as_ref() {
                                let _ = w.window.drag_window();
                            }
                        }
                        Some("min") => {
                            if let Some(w) = welcome.as_ref() {
                                w.window.set_minimized(true);
                            }
                        }
                        Some("close") => {
                            welcome = None;
                            if main.is_none() {
                                *flow = ControlFlow::Exit;
                            }
                        }
                        Some("finish") => {
                            let mut st = read_state();
                            merge_state(&mut st, &v["state"]);
                            write_state(&st);
                            welcome = None;
                            if main.is_some() {
                                if let Some(m) = main.as_ref() {
                                    let _ = m.chrome.evaluate_script(&format!("orbit.reload({})", st));
                                }
                            } else {
                                match make_main(target, &proxy, &st) {
                                    Ok(m) => main = Some(m),
                                    Err(e) => {
                                        eprintln!("could not open the browser: {e}");
                                        *flow = ControlFlow::Exit;
                                    }
                                }
                            }
                        }
                        _ => {}
                    }
                }
                Ui::Meta { id, title, icon, url } => {
                    if let Some(m) = main.as_ref() {
                        let meta = json!({ "title": title, "icon": icon, "url": url });
                        let _ = m.chrome.evaluate_script(&format!("orbit.meta({id},{meta})"));
                    }
                }
                Ui::Load { id, started, url } => {
                    if let Some(m) = main.as_ref() {
                        let _ = m.chrome.evaluate_script(&format!("orbit.load({id},{started},{})", js_str(&url)));
                    }
                }
                Ui::Open(url) => {
                    if let Some(m) = main.as_ref() {
                        let _ = m.chrome.evaluate_script(&format!("orbit.open({})", js_str(&url)));
                    }
                }
                Ui::Key(k) => {
                    if let Some(m) = main.as_ref() {
                        let _ = m.chrome.evaluate_script(&format!("orbit.key({})", js_str(&k)));
                    }
                }
                Ui::Download { name, ok } => {
                    if let Some(m) = main.as_ref() {
                        let _ = m.chrome.evaluate_script(&format!("orbit.download({},{ok})", js_str(&name)));
                    }
                }
            },
            _ => {}
        }
    })
}
