//! Geometry for panes that aren't drawn: programs starting, and tabs that are hidden.
//! Layout metrics are shared with the renderer; normal resize still handles pixel rounding.

use super::*;
use crate::layout::Header;

pub(super) fn node_border(n: &Node, focused: bool) -> Option<&Line> {
    n.focus.as_ref().filter(|_| focused).and_then(|f| f.border.as_ref()).or(n.border.as_ref())
}

pub(super) fn padding(n: &Node) -> (f32, f32) {
    n.padding.map_or((0.0, 0.0), |p| p.axes())
}

pub(super) fn frame_border(frame: &PaneFrame, focused: bool) -> Option<&Line> {
    if focused { frame.focus.as_ref().or(frame.border.as_ref()) } else { frame.border.as_ref() }
}

pub(super) fn header_height(header: &Header) -> f32 {
    header.height.unwrap_or(HEADER_HEIGHT)
}

pub(super) fn gap(n: &Node, frame: Option<&PaneFrame>) -> f32 {
    n.gap.or(frame.and_then(|f| f.gap)).unwrap_or(0.0)
}

pub(super) fn separator_width(n: &Node, gap: f32) -> f32 {
    gap + n.divider.as_ref().map_or(0.0, |line| line.width)
}

pub(super) fn weight(n: &Node) -> f32 {
    match n.size {
        Some(Span::Px { .. }) => 0.0,
        Some(Span::Weight { weight }) => weight,
        None => 1.0,
    }
}

fn divider<'a>(node: &'a Node, pane: &str, axis: Axis) -> Option<(&'a Node, &'a Node)> {
    let children = node.children();
    let index = children.iter().position(|child| !child.hidden && child.find(pane).is_some())?;
    let child = &children[index];
    if let Some(pair) = divider(child, pane, axis) { return Some(pair); }
    if node.axis() != Some(axis) || !node.resizable() { return None; }
    if let Some(next) = children[index + 1..].iter().find(|n| !n.hidden) {
        return Some((child, next));
    }
    children[..index].iter().rfind(|n| !n.hidden).map(|previous| (previous, child))
}

fn inset(size: Size<Pixels>, x: f32, y: f32) -> Size<Pixels> {
    gpui::size((size.width - px(x)).max(px(0.0)), (size.height - px(y)).max(px(0.0)))
}

fn content_size(n: &Node, size: Size<Pixels>, focused: bool, zoom: f32) -> Size<Pixels> {
    let border = node_border(n, focused).map_or(0.0, |line| line.width);
    let (y, x) = padding(n);
    inset(size, 2.0 * (x + border) * zoom, 2.0 * (y + border) * zoom)
}

/// Flex shares after fixed siblings, gaps and min/max constraints.
pub(super) fn shares(children: &[&Node], available: f32, zoom: f32) -> Vec<f32> {
    let mut sizes = vec![0.0; children.len()];
    let mut pending = Vec::new();
    let mut left = available;
    for (i, n) in children.iter().enumerate() {
        match n.size {
            Some(Span::Px { px }) => {
                sizes[i] = (px * zoom).max(n.min.unwrap_or(0.0) * zoom).min(n.max.unwrap_or(f32::INFINITY) * zoom);
                left -= sizes[i];
            }
            _ => pending.push(i),
        }
    }
    let total_weight = pending.iter().map(|&i| weight(children[i])).sum::<f32>().max(f32::EPSILON);
    let initial_free = left.max(0.0);
    while !pending.is_empty() {
        let total = pending.iter().map(|&i| weight(children[i])).sum::<f32>().max(f32::EPSILON);
        // Grow factors stay normalized to the original siblings after an item freezes.
        let free = left.max(0.0).min(initial_free * (total / total_weight));
        let mut violations = Vec::new();
        for &i in &pending {
            let n = children[i];
            let share = free * weight(n) / total;
            sizes[i] = share.min(n.max.unwrap_or(f32::INFINITY) * zoom).max(n.min.unwrap_or(0.0) * zoom);
            violations.push((i, sizes[i] - share));
        }
        let total_violation = violations.iter().map(|(_, violation)| violation).sum::<f32>();
        if total_violation == 0.0 { break; }
        for (i, violation) in violations {
            if (total_violation > 0.0 && violation <= 0.0) || (total_violation < 0.0 && violation >= 0.0) { continue; }
            left -= sizes[i];
            pending.retain(|&j| j != i);
        }
    }
    sizes
}

fn pane_size(n: &Node, size: Size<Pixels>, target: &str, frame: Option<&PaneFrame>, focused: &HashSet<String>, zoom: f32) -> Option<Size<Pixels>> {
    if n.hidden { return None; }
    let mut size = content_size(n, size, focused.contains(&n.id), zoom);
    match &n.kind {
        Kind::Block { .. } if n.id == target => {
            if let Some(frame) = frame.filter(|_| n.is_pane()) {
                let border = frame_border(frame, focused.contains(&n.id)).map_or(0.0, |line| line.width) * zoom;
                let header = frame.header.as_ref().filter(|h| !h.hover()).map_or(0.0, header_height) * zoom;
                size = inset(size, 2.0 * border, 2.0 * border + header);
            }
            Some(inset(size, super::pane_sidebar::taken(n, f32::from(size.width) / zoom) * zoom, 0.0))
        }
        Kind::Row { children } | Kind::Column { children } => {
            let row = n.axis() == Some(Axis::Row);
            let children: Vec<_> = children.iter().filter(|n| !n.hidden).collect();
            let separators = separator_width(n, gap(n, frame)) * zoom * children.len().saturating_sub(1) as f32;
            let available = f32::from(if row { size.width } else { size.height }) - separators;
            for (child, span) in children.iter().zip(shares(&children, available, zoom)) {
                let size = if row { gpui::size(px(span), size.height) } else { gpui::size(size.width, px(span)) };
                if let Some(size) = pane_size(child, size, target, frame, focused, zoom) { return Some(size); }
            }
            None
        }
        Kind::Stack { header, .. } => {
            let height = header.as_ref().map_or(0.0, header_height) * zoom;
            pane_size(n.active_child()?, inset(size, 0.0, height), target, frame, focused, zoom)
        }
        _ => None,
    }
}

/// The tab area and the cell size.
type Geometry = (Size<Pixels>, Size<Pixels>);

/// Whether hidden tabs fit the window: the geometry seen at the last tick, and
/// whether they were sized for it.
#[derive(Default)]
pub(super) enum HiddenFit {
    #[default]
    Unknown,
    Seen(Geometry),
    Done(Geometry),
}

impl AppWindow {
    pub(super) fn initial_size(&self, root: &Node, pane: &str, window: &Window) -> Option<(u16, u16)> {
        let focused = root.path_to(pane)?.into_iter().collect();
        let (area, cell) = self.growth_geometry(window)?;
        let preference = self.model.active_tab().and_then(|t| self.growth.borrow().preferences.get(&t.id).cloned()).unwrap_or_default();
        let grown = (self.person.focus_grow && preference.enabled && !preference.suspended).then(|| crate::focus_grow::derive(root, pane, area, cell));
        self.displayed_size(grown.as_ref().unwrap_or(root), root.panes().len(), pane, &focused, window)
    }

    /// The grid `pane` gets when `tab` is the one shown.
    pub(super) fn shown_size(&self, tab: &Tab, pane: &str, window: &Window) -> Option<(u16, u16)> {
        let focused = tab.focused_pane().and_then(|f| tab.root.path_to(&f)).unwrap_or_default().into_iter().collect();
        let grown = self.grown_tab(tab, window);
        self.displayed_size(grown.as_deref().unwrap_or_else(|| tab.shown()), tab.root.panes().len(), pane, &focused, window)
    }

    fn growth_geometry(&self, window: &Window) -> Option<([f32; 2], [f32; 2])> {
        let (context, area) = self.context_area()?;
        let zoom = settings::zoom();
        let (y, x) = padding(context);
        let cell = crate::terminal::cell_size(window);
        Some(([(f32::from(area.width) / zoom - 2.0 * x).max(0.0), (f32::from(area.height) / zoom - 2.0 * y).max(0.0)], [f32::from(cell.width) / zoom, f32::from(cell.height) / zoom]))
    }

    pub(super) fn grown_tab(&self, tab: &Tab, window: &Window) -> Option<Rc<Node>> {
        let (area, cell) = self.growth_geometry(window)?;
        let target = tab.focused_pane()?;
        crate::bench::count(&crate::bench::GROW_REQUEST);
        let _timed = crate::bench::timed(&crate::bench::GROW_US);
        let mut growth = self.growth.borrow_mut();
        let before = growth.solves;
        let grown = growth.derive(&tab.id, tab.shown(), &target, area, cell, self.person.focus_grow && self.drag.is_none() && !self.press_holds_growth, tab.zoomed.is_some());
        if growth.solves != before { crate::bench::count(&crate::bench::GROW_SOLVE); }
        Some(grown)
    }

    pub(super) fn resize_pane(&mut self, direction: &str, window: &Window, cx: &mut Context<Self>) {
        let Some(tab) = self.model.active_tab().filter(|tab| tab.zoomed.is_none()) else { return };
        let Some(pane) = tab.focused_pane() else { return };
        let axis = if matches!(direction, "left" | "right") { Axis::Row } else { Axis::Column };
        let grown = self.grown_tab(tab, window);
        let root = grown.as_deref().unwrap_or(&tab.root);
        let Some((a, b)) = divider(root, &pane, axis) else { return };
        let (shrink, grow) = if matches!(direction, "left" | "up") { (a, b) } else { (b, a) };
        let (from, to) = (weight(shrink), weight(grow));
        if from <= 0.0 || to <= 0.0 { return; }
        let total = from + to;
        let step = (total * 0.04).min(from - total * 0.1);
        if step <= 0.0 { return; }

        let mut resized = root.clone();
        resized.find_mut(&shrink.id).unwrap().size = Some(Span::Weight { weight: from - step });
        resized.find_mut(&grow.id).unwrap().size = Some(Span::Weight { weight: to + step });
        self.growth.borrow_mut().manual(&tab.id, &resized, &pane);
        let id = tab.id.clone();
        self.model.tab_mut(&id).unwrap().root = resized;
        cx.notify();
    }

    pub(super) fn hold_growth(&mut self, node: &str) {
        if let Some(tab) = self.model.tab_of(node) && let Some(target) = tab.focused_pane() {
            self.growth.borrow_mut().manual(&tab.id, &tab.root, &target);
        }
    }

    pub(super) fn hold_growth_for_press(&mut self, cx: &mut Context<Self>) {
        if !self.press_holds_growth {
            self.press_holds_growth = true;
            cx.notify();
        }
    }

    fn release_growth_after_press(&mut self, cx: &mut Context<Self>) {
        if self.press_holds_growth {
            self.press_holds_growth = false;
            cx.notify();
        }
    }

    pub(super) fn press_tracker(&self, cx: &mut Context<Self>) -> Option<AnyElement> {
        if !self.press_holds_growth {
            return None;
        }
        let this = cx.entity().downgrade();
        Some(
            canvas(
                |_, _, _| {},
                move |_, _, window, _| {
                    let t = this.clone();
                    window.on_mouse_event(move |ev: &MouseMoveEvent, phase, _, cx| {
                        if phase == DispatchPhase::Capture && ev.pressed_button.is_none() {
                            let _ = t.update(cx, |this, cx| this.release_growth_after_press(cx));
                        }
                    });
                    let t = this.clone();
                    window.on_mouse_event(move |_: &MouseUpEvent, phase, _, cx| {
                        if phase == DispatchPhase::Capture {
                            let _ = t.update(cx, |this, cx| this.release_growth_after_press(cx));
                        }
                    });
                },
            )
            .absolute()
            .size_full()
            .into_any_element(),
        )
    }

    pub(super) fn begin_growth_resize(&mut self, node: &str) {
        let Some(tab) = self.model.tab_of(node) else { return };
        let id = tab.id.clone();
        let grown = self.growth.borrow().displayed(&id);
        if let Some(grown) = grown && self.model.tab(&id).is_some_and(|t| t.zoomed.is_none()) {
            self.model.tab_mut(&id).unwrap().root = (*grown).clone();
        }
        self.hold_growth(node);
    }

    /// `shown`: the tree on screen; `panes`: how many the tab has (its frame needs more than one, or `lone`).
    fn displayed_size(&self, shown: &Node, panes: usize, pane: &str, focused: &HashSet<String>, window: &Window) -> Option<(u16, u16)> {
        let (context, area) = self.context_area()?;
        let frame = match context.content() {
            Some(Content::Context { pane: Some(frame), .. }) if frame.lone || panes > 1 => Some(frame),
            _ => None,
        };
        let zoom = settings::zoom();
        // The absolute bounds canvas already excludes the context border (padding box).
        let (y, x) = padding(context);
        let size = inset(area, 2.0 * x * zoom, 2.0 * y * zoom);
        let size = pane_size(shown, size, pane, frame, focused, zoom)?;
        Some(crate::terminal::grid_size(size, crate::terminal::cell_size(window)))
    }

    /// The block tabs show in, and the area it was last drawn with.
    fn context_area(&self) -> Option<(&Node, Size<Pixels>)> {
        let context = self.chrome.visible_blocks().into_iter().find(|n| matches!(n.content(), Some(Content::Context { .. })))?;
        let size = self.bounds.borrow().get(&context.id)?.size;
        (size.width > px(0.0) && size.height > px(0.0)).then_some((context, size))
    }

    /// Terminals in hidden tabs keep the size they last had on screen, so a tab shown
    /// after the window changed size draws its old screens, then jumps once the programs
    /// redraw. Once the window settles (the same at two ticks), they are sized as their
    /// panes would be, so the programs redraw out of sight.
    pub(super) fn fit_hidden_tabs(&mut self, window: &Window, cx: &App) {
        let Some((_, area)) = self.context_area() else { return };
        let cell = crate::terminal::cell_size(window);
        let now = (area, cell);
        match self.hidden_fit {
            HiddenFit::Done(g) if g == now => return,
            HiddenFit::Seen(g) if g == now => self.hidden_fit = HiddenFit::Done(now),
            _ => {
                self.hidden_fit = HiddenFit::Seen(now);
                return;
            }
        }
        let scale = window.scale_factor();
        let active = self.model.active_tab().map(|t| t.id.clone());
        for tab in self.model.tabs().filter(|t| Some(&t.id) != active.as_ref()) {
            for pane in tab.shown().panes() {
                if let Some(t) = self.terms.get(&pane.id)
                    && let Some((cols, rows)) = self.shown_size(tab, &pane.id, window)
                {
                    t.view.read(cx).fit(cols, rows, cell, scale);
                }
            }
        }
    }
}
