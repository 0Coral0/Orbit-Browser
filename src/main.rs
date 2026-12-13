#![cfg_attr(
    all(not(debug_assertions), target_os = "windows"),
    windows_subsystem = "windows"
)]

//! Orbit: a small browser. One webview draws the browser UI (ui/index.html),
//! and every "planet" (tab) is its own child webview laid over the content area.

use std::collections::HashMap;

use serde_json::{json, Value};
use tao::{
    event::{Event, WindowEvent},
    event_loop::{ControlFlow, EventLoopBuilder, EventLoopProxy},
    window::{Icon, ResizeDirection, Window, WindowBuilder},
};
use wry::{NewWindowResponse, PageLoadEvent, Rect, WebView, WebViewBuilder};

const UI_HTML: &str = include_str!("../ui/index.html");
/// Height of the tab strip + toolbar + progress bar in ui/index.html (CSS px).
const TOP: f64 = 88.0;
/// Gap kept free on the left, right and bottom for window resize handles.
const EDGE: f64 = 4.0;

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
    const c = e.ctrlKey || e.metaKey; let k = null;
    if (c && !e.shiftKey && !e.altKey) { if (e.key === 't') k = 'new'; else if (e.key === 'w') k = 'close'; else if (e.key === 'l') k = 'focus'; else if (e.key === 'r') k = 'reload'; else if (e.key === ',') k = 'settings'; }
    if (c && e.key === 'Tab') k = e.shiftKey ? 'prev' : 'next';
    if (e.altKey && e.key === 'ArrowLeft') k = 'back';
    if (e.altKey && e.key === 'ArrowRight') k = 'forward';
    if (k) { e.preventDefault(); post({ t: 'key', k }); }
  }, true);
})();
"#;

enum Ui {
    /// Raw JSON message from the browser UI.
    Chrome(String),
    Meta {
        id: u64,
        title: Option<String>,
        icon: Option<String>,
        url: Option<String>,
    },
    Load {
        id: u64,
        started: bool,
        url: String,
    },
    /// A page asked for a new window; open it as a new planet.
    Open(String),
    Key(String),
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

/// Where Orbit keeps your settings (%APPDATA%\Orbit\state.json).
fn state_path() -> std::path::PathBuf {
    let base = std::env::var_os("APPDATA")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(std::env::temp_dir);
    base.join("Orbit").join("state.json")
}

/// Draws the Orbit logo (planet, ring, moon) on a dark rounded square for the window / taskbar icon.
fn make_icon() -> Option<Icon> {
    const N: usize = 64;
    const SS: usize = 3;
    let (cx, cy, k) = (64.0_f64, 64.0_f64, 0.78_f64);
    let (s, c) = (
        (-38.0_f64).to_radians().sin(),
        (-38.0_f64).to_radians().cos(),
    );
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
                    let (qx, qy) = (
                        ((x - 64.0).abs() - 36.0).max(0.0),
                        ((y - 64.0).abs() - 36.0).max(0.0),
                    );
                    if qx.hypot(qy) > 28.0 {
                        continue; // outside the rounded square
                    }
                    let mut col = (0x14 as f64, 0x1a as f64, 0x3a as f64);
                    if ((x - cx).hypot(y - cy) - 29.0 * k).abs() < 4.5 * k {
                        col = (0xe8 as f64, 0xeb as f64, 0xff as f64);
                    }
                    let d = ring
                        .iter()
                        .map(|p| (x - p.0).hypot(y - p.1))
                        .fold(f64::MAX, f64::min);
                    if d < 4.5 * k {
                        col = (0x7c as f64, 0x8c as f64, 0xff as f64);
                    }
                    if (x - moon.0).hypot(y - moon.1) < 7.0 * k {
                        col = (0xff as f64, 0xb3 as f64, 0x47 as f64);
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

fn page_rect(window: &Window) -> Rect {
    let (w, h) = inner(window);
    // small gap at the sides and bottom so the UI's resize edges stay grabbable
    let e = if window.is_maximized() { 0.0 } else { EDGE };
    rect(e, TOP, (w - 2.0 * e).max(1.0), (h - TOP - e).max(1.0))
}

fn make_page(window: &Window, id: u64, proxy: &EventLoopProxy<Ui>) -> wry::Result<WebView> {
    let (a, b, c, d) = (proxy.clone(), proxy.clone(), proxy.clone(), proxy.clone());
    WebViewBuilder::new()
        .with_bounds(page_rect(window))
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
            let _ = b.send_event(Ui::Meta {
                id,
                title: Some(title),
                icon: None,
                url: None,
            });
        })
        .with_on_page_load_handler(move |ev, url| {
            if url.starts_with("about:") {
                return;
            }
            let _ = c.send_event(Ui::Load {
                id,
                started: matches!(ev, PageLoadEvent::Started),
                url,
            });
        })
        .with_new_window_req_handler(move |url, _| {
            let _ = d.send_event(Ui::Open(url));
            NewWindowResponse::Deny
        })
        .build_as_child(window)
}

fn main() -> wry::Result<()> {
    let event_loop = EventLoopBuilder::<Ui>::with_user_event().build();
    let proxy = event_loop.create_proxy();

    let window = WindowBuilder::new()
        .with_title("Orbit")
        .with_decorations(false)
        .with_window_icon(make_icon())
        .with_inner_size(tao::dpi::LogicalSize::new(1280.0, 820.0))
        .with_min_inner_size(tao::dpi::LogicalSize::new(640.0, 420.0))
        .build(&event_loop)
        .expect("could not create window");

    let (w, h) = inner(&window);
    // saved settings are handed to the UI before it starts
    let state = std::fs::read_to_string(state_path())
        .ok()
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .unwrap_or(Value::Null);
    let init = format!("window.__state = {};", state);
    let p = proxy.clone();
    // The UI webview fills the whole window; page webviews are created later, so they sit on top of it.
    let chrome = WebViewBuilder::new()
        .with_bounds(rect(0.0, 0.0, w, h))
        .with_background_color((20, 26, 58, 255))
        .with_initialization_script(init.as_str())
        .with_html(UI_HTML)
        .with_ipc_handler(move |req| {
            let _ = p.send_event(Ui::Chrome(req.body().to_string()));
        })
        .build_as_child(&window)?;

    let mut pages: HashMap<u64, WebView> = HashMap::new();

    event_loop.run(move |event, _, flow| {
        *flow = ControlFlow::Wait;
        match event {
            Event::WindowEvent {
                event: WindowEvent::CloseRequested,
                ..
            } => *flow = ControlFlow::Exit,
            Event::WindowEvent {
                event: WindowEvent::Resized(_),
                ..
            } => {
                let (w, h) = inner(&window);
                let _ = chrome.set_bounds(rect(0.0, 0.0, w, h));
                for pg in pages.values() {
                    let _ = pg.set_bounds(page_rect(&window));
                }
                let _ = chrome.evaluate_script(&format!("orbit.maxed({})", window.is_maximized()));
            }
            Event::UserEvent(ev) => match ev {
                Ui::Chrome(msg) => {
                    let v: Value = serde_json::from_str(&msg).unwrap_or(Value::Null);
                    let id = v["id"].as_u64().unwrap_or(0);
                    match v["t"].as_str() {
                        // custom title bar: the UI asks us to move / resize / minimise / maximise / close
                        Some("save") => {
                            if let Some(json) = v["json"].as_str() {
                                if serde_json::from_str::<Value>(json).is_ok() {
                                    let path = state_path();
                                    if let Some(dir) = path.parent() {
                                        let _ = std::fs::create_dir_all(dir);
                                    }
                                    let _ = std::fs::write(path, json);
                                }
                            }
                        }
                        Some("drag") => {
                            let _ = window.drag_window();
                        }
                        Some("min") => window.set_minimized(true),
                        Some("max") => window.set_maximized(!window.is_maximized()),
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
                                let _ = window.drag_resize_window(d);
                            }
                        }
                        Some("new") => match make_page(&window, id, &proxy) {
                            Ok(wv) => {
                                pages.insert(id, wv);
                            }
                            Err(e) => eprintln!("could not create planet: {e}"),
                        },
                        Some("nav") => {
                            if let (Some(wv), Some(url)) = (pages.get(&id), v["url"].as_str()) {
                                let _ = wv.load_url(url);
                            }
                        }
                        Some("close") => {
                            pages.remove(&id);
                        }
                        Some("view") => {
                            let shown = v["id"].as_u64();
                            for (pid, wv) in &pages {
                                let _ = wv.set_visible(Some(*pid) == shown);
                            }
                            match shown.and_then(|i| pages.get(&i)) {
                                Some(wv) => {
                                    let _ = wv.focus();
                                }
                                None => {
                                    let _ = chrome.focus();
                                }
                            }
                        }
                        Some("back") => {
                            if let Some(wv) = pages.get(&id) {
                                let _ = wv.evaluate_script("history.back()");
                            }
                        }
                        Some("forward") => {
                            if let Some(wv) = pages.get(&id) {
                                let _ = wv.evaluate_script("history.forward()");
                            }
                        }
                        Some("reload") => {
                            if let Some(wv) = pages.get(&id) {
                                let _ = wv.evaluate_script("location.reload()");
                            }
                        }
                        _ => {}
                    }
                }
                Ui::Meta {
                    id,
                    title,
                    icon,
                    url,
                } => {
                    let m = json!({ "title": title, "icon": icon, "url": url });
                    let _ = chrome.evaluate_script(&format!("orbit.meta({id},{m})"));
                }
                Ui::Load { id, started, url } => {
                    let u = serde_json::to_string(&url).unwrap_or_else(|_| "\"\"".into());
                    let _ = chrome.evaluate_script(&format!("orbit.load({id},{started},{u})"));
                }
                Ui::Open(url) => {
                    let u = serde_json::to_string(&url).unwrap_or_else(|_| "\"\"".into());
                    let _ = chrome.evaluate_script(&format!("orbit.open({u})"));
                }
                Ui::Key(k) => {
                    let u = serde_json::to_string(&k).unwrap_or_else(|_| "\"\"".into());
                    let _ = chrome.evaluate_script(&format!("orbit.key({u})"));
                }
            },
            _ => {}
        }
    })
}
