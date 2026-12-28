mod corner;

use self::corner::Corner;
use super::*;
use crate::layout::Edge;
use raw_window_handle::{HasWindowHandle, RawWindowHandle};
use rustix::process::{Pid, Signal, kill_process_group};
use std::os::unix::{fs::PermissionsExt, process::CommandExt};
use std::process::{Child, Command, Stdio};
use std::sync::Mutex;
use x11rb::connection::Connection;
use x11rb::protocol::Event;
use x11rb::protocol::damage::{self, ConnectionExt as _};
use x11rb::protocol::shape::{self, ConnectionExt as _};
use x11rb::protocol::xproto::{
    Allow, AtomEnum, ButtonIndex, ClipOrdering, ConfigureWindowAux, ConnectionExt as _,
    CreateWindowAux, EventMask, GrabMode, InputFocus, MapState, ModMask, Rectangle, WindowClass,
};
use x11rb::rust_connection::RustConnection;
use x11rb::{CURRENT_TIME, NONE};

pub(super) fn host(window: &Window) -> Option<u32> {
    match HasWindowHandle::window_handle(window).ok()?.as_raw() {
        RawWindowHandle::Xcb(handle) => Some(handle.window.get()),
        _ => None,
    }
}

fn tab(node: &Node) -> bool {
    matches!(node.content(), Some(Content::Mod { name, .. }) if name == "chromium")
}

impl AppWindow {
    pub(super) fn sync_browsers(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        if self.browser_host.is_none() {
            return;
        }
        let model = &self.model;
        self.browsers.retain(|pane, _| {
            model
                .tab_of(pane)
                .and_then(|t| t.root.find(pane))
                .and_then(|n| n.sidebar.as_ref())
                .is_some_and(|s| s.tabs().iter().any(tab))
        });
        let active = model.active_tab().filter(|_| self.shows_tab());
        let shown = active
            .into_iter()
            .flat_map(|t| t.shown().visible_blocks())
            .filter(|n| {
                n.sidebar
                    .as_ref()
                    .is_some_and(|s| s.shown() && s.stack.active_child().is_some_and(tab))
                    && self.sidebar_menu.as_ref() != Some(&n.id)
            })
            .collect::<Vec<_>>();
        for (pane, browser) in &self.browsers {
            if !shown.iter().any(|n| &n.id == pane) {
                browser.hide();
            }
        }
        let missing: Vec<_> = shown
            .into_iter()
            .filter(|node| !self.browsers.contains_key(&node.id))
            .map(|node| node.id.clone())
            .collect();
        for pane in missing {
            self.ensure_browser(&pane, window, cx);
        }
    }

    pub(super) fn ensure_browser(
        &mut self,
        pane: &str,
        window: &mut Window,
        cx: &mut Context<Self>,
    ) {
        let Some(parent) = self.browser_host else {
            return;
        };
        if self.browsers.contains_key(pane) {
            return;
        }
        let url = self
            .model
            .tab_of(pane)
            .and_then(|t| t.root.find(pane))
            .and_then(|n| n.sidebar.as_ref())
            .and_then(|s| s.stack.active_child())
            .and_then(|t| match t.content() {
                Some(Content::Mod { props, .. }) => props.get("url")?.as_str(),
                _ => None,
            })
            .filter(|s| s.starts_with("https://") || s.starts_with("http://"));
        let browser = Browser::launch(parent, pane.to_owned(), url, window, cx);
        self.browsers.insert(pane.to_owned(), browser);
    }
}

pub(super) struct Browser {
    process: Option<Process>,
    view: Option<Rc<Surface>>,
    error: Option<String>,
    _events: Task<()>,
}

struct Process {
    child: Child,
    profile: tempfile::TempDir,
}

impl Drop for Browser {
    fn drop(&mut self) {
        self.hide();
    }
}

impl Drop for Process {
    fn drop(&mut self) {
        let _ = kill_process_group(Pid::from_child(&self.child), Signal::KILL);
        let _ = self.child.wait();
    }
}

enum Notice {
    Ready(Surface),
    CornerChanged,
    Click,
    Closed,
    Failed(String),
}

impl Browser {
    fn launch(
        parent: u32,
        pane: String,
        url: Option<&str>,
        window: &mut Window,
        cx: &mut Context<AppWindow>,
    ) -> Self {
        let (send, receive) = async_channel::unbounded();
        let start = || -> anyhow::Result<Process> {
            let profile = tempfile::Builder::new()
                .prefix("herdr-chromium-")
                .permissions(std::fs::Permissions::from_mode(0o700))
                .tempdir()?;
            let mut command = Command::new("/usr/bin/chromium");
            command
                .process_group(0)
                .arg(format!("--user-data-dir={}", profile.path().display()))
                .arg(format!(
                    "--force-device-scale-factor={}",
                    window.scale_factor()
                ))
                .args([
                    "--ozone-platform=x11",
                    "--no-first-run",
                    "--no-default-browser-check",
                    "--disable-background-mode",
                    "--force-dark-mode",
                    "--remote-debugging-port=0",
                    "--window-size=900,800",
                ])
                .stdin(Stdio::null())
                .stdout(Stdio::null());
            if let Some(url) = url {
                command.arg(url);
            }
            let child = command.spawn()?;
            Ok(Process { child, profile })
        };
        let process = match start() {
            Ok(process) => {
                let pid = process.child.id();
                std::thread::spawn(move || {
                    if let Err(error) = watch(parent, pid, &send) {
                        let _ = send.send_blocking(Notice::Failed(error.to_string()));
                    }
                });
                Some(process)
            }
            Err(error) => {
                let _ = send.try_send(Notice::Failed(error.to_string()));
                None
            }
        };
        let events = cx.spawn_in(window, async move |this, cx| {
            while let Ok(event) = receive.recv().await {
                if this
                    .update_in(cx, |this, window, cx| {
                        let Some(browser) = this.browsers.get_mut(&pane) else {
                            return;
                        };
                        match event {
                            Notice::Ready(surface) => browser.view = Some(Rc::new(surface)),
                            Notice::CornerChanged => {}
                            Notice::Click => {
                                if this.focused_pane.as_ref() != Some(&pane)
                                    || this.focused_block.is_some()
                                {
                                    this.run("pane.focus", json!({"pane": pane}), window, cx);
                                }
                            }
                            Notice::Closed => {
                                this.run(
                                    "pane.sidebar.close",
                                    json!({"pane": pane, "id": "chromium"}),
                                    window,
                                    cx,
                                );
                            }
                            Notice::Failed(error) => {
                                browser.process.take();
                                browser.view.take();
                                browser.error = Some(error);
                            }
                        }
                        cx.notify();
                    })
                    .is_err()
                {
                    break;
                }
            }
        });
        Self {
            process,
            view: None,
            error: None,
            _events: events,
        }
    }

    pub(super) fn endpoint(&self) -> Option<String> {
        let file = self
            .process
            .as_ref()?
            .profile
            .path()
            .join("DevToolsActivePort");
        let port: u16 = std::fs::read_to_string(file)
            .ok()?
            .lines()
            .next()?
            .parse()
            .ok()?;
        Some(format!("http://127.0.0.1:{port}"))
    }

    fn hide(&self) {
        if let Some(surface) = &self.view {
            surface.hide();
        }
    }

    pub(super) fn return_keyboard(&self) {
        if let Some(surface) = &self.view {
            surface.return_keyboard();
        }
    }

    pub(super) fn render(
        &self,
        cx: &mut Context<AppWindow>,
        pane: String,
        side: Edge,
        corner: pane_sidebar::BottomCorner,
    ) -> AnyElement {
        let Some(surface) = self.view.clone() else {
            let mut message = div()
                .size_full()
                .flex()
                .flex_col()
                .items_center()
                .justify_center()
                .text_color(c("muted"))
                .gap_2();
            if let Some(error) = &self.error {
                message = message
                    .child(format!("Could not open Chromium: {error}"))
                    .child(
                        div()
                            .id("restart-browser")
                            .cursor_pointer()
                            .text_color(c("accent"))
                            .child("Try again")
                            .on_click(cx.listener(move |this, _, _, cx| {
                                this.browsers.remove(&pane);
                                cx.notify();
                            })),
                    );
            } else {
                message = message.child("Opening Chromium…");
            }
            return message.into_any_element();
        };
        canvas(
            |b, w, _| w.insert_hitbox(b, HitboxBehavior::Normal),
            move |bounds, hitbox, w, _| {
                let visible = bounds.intersect(&hitbox.content_mask.bounds);
                let scale = w.scale_factor();
                let frame = rectangle(visible, scale);
                let mut holes: Vec<_> = w
                    .occlusions_above(hitbox.id)
                    .filter_map(|b| {
                        let clip = b.intersect(&visible);
                        if clip.is_empty() {
                            return None;
                        }
                        let mut r = rectangle(clip, scale);
                        r.x -= frame.x;
                        r.y -= frame.y;
                        Some(r)
                    })
                    .collect();
                surface
                    .corner
                    .lock()
                    .unwrap()
                    .paint(w, &mut holes, frame, side, corner);
                if let Err(error) = surface.place(frame, holes) {
                    tracing::warn!("Chromium layout: {error}");
                }
            },
        )
        .size_full()
        .into_any_element()
    }
}

fn rectangle(b: Bounds<Pixels>, scale: f32) -> Rectangle {
    let edge = |p: Pixels| (f32::from(p) * scale).round() as i16;
    let x = edge(b.left());
    let y = edge(b.top());
    Rectangle {
        x,
        y,
        width: (edge(b.right()) - x).max(0) as u16,
        height: (edge(b.bottom()) - y).max(0) as u16,
    }
}

struct Surface {
    connection: Arc<RustConnection>,
    parent: u32,
    container: u32,
    child: u32,
    corner: Arc<Mutex<Corner>>,
    placement: RefCell<Option<(Rectangle, Vec<Rectangle>)>>,
}

impl Surface {
    fn return_keyboard(&self) {
        let c = &self.connection;
        if c.get_input_focus()
            .ok()
            .and_then(|r| r.reply().ok())
            .is_some_and(|r| r.focus == self.child || r.focus == self.container)
        {
            let _ = c.set_input_focus(InputFocus::PARENT, self.parent, CURRENT_TIME);
            let _ = c.flush();
        }
    }

    fn hide(&self) {
        if self.placement.take().is_some() {
            *self.corner.lock().unwrap() = Corner::default();
            self.return_keyboard();
            let _ = self.connection.unmap_window(self.container);
            let _ = self.connection.flush();
        }
    }

    fn place(&self, rect: Rectangle, holes: Vec<Rectangle>) -> anyhow::Result<()> {
        if rect.width == 0 || rect.height == 0 {
            self.hide();
            return Ok(());
        }
        let mut current = self.placement.borrow_mut();
        if current
            .as_ref()
            .is_some_and(|(r, h)| *r == rect && *h == holes)
        {
            return Ok(());
        }
        let c = &self.connection;
        let size = ConfigureWindowAux::new()
            .width(u32::from(rect.width))
            .height(u32::from(rect.height));
        if current.as_ref().is_none_or(|(r, _)| *r != rect) {
            c.configure_window(
                self.container,
                &size.x(i32::from(rect.x)).y(i32::from(rect.y)),
            )?;
            c.configure_window(self.child, &size.x(0).y(0))?;
        }
        c.shape_mask(
            shape::SO::SET,
            shape::SK::BOUNDING,
            self.container,
            0,
            0,
            NONE,
        )?;
        if !holes.is_empty() {
            c.shape_rectangles(
                shape::SO::SUBTRACT,
                shape::SK::BOUNDING,
                ClipOrdering::UNSORTED,
                self.container,
                0,
                0,
                &holes,
            )?;
        }
        if current.is_none() {
            c.map_window(self.container)?;
        }
        c.flush()?;
        *current = Some((rect, holes));
        Ok(())
    }
}

impl Drop for Surface {
    fn drop(&mut self) {
        self.hide();
        let _ = self.connection.destroy_window(self.container);
        let _ = self.connection.flush();
    }
}

fn watch(parent: u32, pid: u32, send: &async_channel::Sender<Notice>) -> anyhow::Result<()> {
    let (conn, screen) = x11rb::connect(None)?;
    let c = Arc::new(conn);
    let root = c.setup().roots[screen].root;
    let pid_atom = c.intern_atom(false, b"_NET_WM_PID")?.reply()?.atom;
    let deadline = Instant::now() + Duration::from_secs(12);
    let child = loop {
        if send.is_closed() {
            return Ok(());
        }
        let candidates = c
            .query_tree(root)?
            .reply()?
            .children
            .into_iter()
            .rev()
            .map(|w| {
                Ok((
                    w,
                    c.get_property(false, w, pid_atom, AtomEnum::CARDINAL, 0, 1)?,
                ))
            })
            .collect::<anyhow::Result<Vec<_>>>()?;
        let mut found = None;
        for (w, property) in candidates {
            let Ok(value) = property.reply() else {
                continue;
            };
            if value.value32().and_then(|mut v| v.next()) != Some(pid) {
                continue;
            }
            let Ok(attrs) = c.get_window_attributes(w)?.reply() else {
                continue;
            };
            let Ok(g) = c.get_geometry(w)?.reply() else {
                continue;
            };
            if !attrs.override_redirect
                && attrs.map_state == MapState::VIEWABLE
                && g.width > 100
                && g.height > 100
            {
                found = Some(w);
                break;
            }
        }
        if let Some(w) = found {
            break w;
        }
        anyhow::ensure!(
            Instant::now() < deadline,
            "no Chromium window on this display"
        );
        std::thread::sleep(Duration::from_millis(40));
    };
    let container = c.generate_id()?;
    c.create_window(
        0,
        container,
        parent,
        0,
        0,
        1,
        1,
        0,
        WindowClass::INPUT_OUTPUT,
        0,
        &CreateWindowAux::new().event_mask(EventMask::STRUCTURE_NOTIFY),
    )?
    .check()?;
    c.change_window_attributes(
        child,
        &x11rb::protocol::xproto::ChangeWindowAttributesAux::new()
            .event_mask(EventMask::STRUCTURE_NOTIFY),
    )?
    .check()?;
    c.unmap_window(child)?;
    c.reparent_window(child, container, 0, 0)?.check()?;
    c.map_window(child)?;
    for button in [ButtonIndex::M1, ButtonIndex::M2, ButtonIndex::M3] {
        c.grab_button(
            false,
            container,
            EventMask::BUTTON_PRESS,
            GrabMode::SYNC,
            GrabMode::ASYNC,
            NONE,
            NONE,
            button,
            ModMask::ANY,
        )?
        .check()?;
    }
    c.shape_select_input(container, true)?;
    c.damage_query_version(1, 1)?.reply()?;
    let damage = c.generate_id()?;
    c.damage_create(damage, child, damage::ReportLevel::NON_EMPTY)?
        .check()?;
    let corner = Arc::new(Mutex::new(Corner::default()));
    let surface = Surface {
        connection: c.clone(),
        parent,
        container,
        child,
        corner: corner.clone(),
        placement: RefCell::default(),
    };
    if send.send_blocking(Notice::Ready(surface)).is_err() {
        return Ok(());
    }
    loop {
        match c.wait_for_event()? {
            Event::DamageNotify(_) => {
                c.damage_subtract(damage, NONE, NONE)?;
                c.flush()?;
            }
            Event::ShapeNotify(e) if e.shaped => {}
            Event::ButtonPress(e) => {
                c.set_input_focus(InputFocus::PARENT, child, e.time)?;
                c.allow_events(Allow::REPLAY_POINTER, e.time)?;
                c.flush()?;
                if send.send_blocking(Notice::Click).is_err() {
                    break;
                }
                continue;
            }
            Event::DestroyNotify(e) if e.window == child || e.window == container => {
                let _ = send.send_blocking(Notice::Closed);
                break;
            }
            _ => continue,
        }
        if Corner::refresh(&corner, &c, child) && send.send_blocking(Notice::CornerChanged).is_err()
        {
            break;
        }
    }
    Ok(())
}
