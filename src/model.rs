//! The app's shared world, the same for every layout: spaces, each with
//! tabs (named pieces of work), each tab holding its terminals and
//! how they're split. Plus which pane has focus and agent attention (done vs
//! seen) with Herdr's rollup. Pure data; the window drives it.

use crate::layout::{Axis, Content, Node};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};

/// A named piece of work in a space: its terminals and how they're split.
#[derive(Clone, Debug)]
pub struct Tab {
    pub id: String,
    pub name: String,
    /// The arrangement: a row/column tree of terminal blocks. Its id is the tab's.
    pub root: Node,
    pub focused: Option<String>,
    /// Panes focused before, most recent last: closing the focused pane goes back.
    pub before: Vec<String>,
    pub zoomed: Option<String>,
    /// Put away (ms since the epoch): out of the lists, still running. Comes
    /// back when it's shown or one of its agents needs the person.
    pub settled: Option<u64>,
}

/// A place to work, plus the folder its new terminals start in.
#[derive(Clone, Debug)]
pub struct Space {
    pub id: String,
    /// The name someone gave it; empty: named after where its first
    /// terminal is (Herdr's way, `Model::space_name`).
    pub name: String,
    pub folder: String,
    /// The machine its terminals run on (`hc machine ls`); None: this one.
    pub machine: Option<String>,
    pub tabs: Vec<Tab>,
    /// The selected tab.
    pub active: Option<String>,
}

/// A closed space, so opening it again doesn't ask for its name.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Recent {
    pub name: String,
    pub folder: String,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Alert {
    /// Needs the person (blocked or error).
    Blocked,
    /// Finished while the person wasn't looking.
    Done,
}

/// What core and the user's attention say about one terminal.
#[derive(Clone, Debug, Default)]
pub struct Agent {
    /// The program's 7501 word (working, idle, done, blocked, error), if it reports.
    pub word: Option<String>,
    /// The agent's name from its 7501 report (`app`), e.g. "claude-code".
    pub app: Option<String>,
    /// Whether the person has seen it since it last stopped working.
    pub seen: bool,
    /// Core's turn counter: goes up each time it stops working.
    pub turn: u64,
    /// The last turn a person looked at on any client (`herdr.seen`, docs/labels.md).
    /// None: no client shares it yet, so `seen` decides.
    pub seen_turn: Option<u64>,
    /// Bumped on every state change (for "most recent" ordering).
    pub seq: u64,
    /// When the state last changed, ms since the epoch (0: not since the app started).
    pub since: u64,
}

#[derive(Default)]
pub struct Model {
    pub spaces: Vec<Space>,
    /// The selected space.
    pub active: Option<String>,
    pub closed_active: Option<String>,
    pub recent: Vec<Recent>,
    /// Each pane's live folder, for its display name.
    pub pane_folders: BTreeMap<String, String>,
    pub agents: HashMap<String, Agent>,
    seq: u64,
    /// Where each terminal works now: its repo (worktrees included) and branch.
    pub folder_info: HashMap<String, FolderInfo>,
}

/// Herdr's attention priority: blocked > done > working > idle > nothing.
pub fn priority(status: Option<&str>) -> u8 {
    match status {
        Some("blocked") => 4,
        Some("done") => 3,
        Some("working") => 2,
        Some("idle") => 1,
        _ => 0,
    }
}

impl Tab {
    /// A tab with one terminal pane.
    pub fn new(id: &str, name: &str, pane_id: &str, address: &str) -> Tab {
        Tab::with_pane(id, name, pane(pane_id, address))
    }

    /// A tab with one pane (a terminal or a mod).
    pub fn with_pane(id: &str, name: &str, pane: Node) -> Tab {
        Tab {
            id: id.to_owned(),
            name: name.to_owned(),
            focused: Some(pane.id.clone()),
            before: Vec::new(),
            root: Node::container(id, Axis::Row, vec![pane]),
            zoomed: None,
            settled: None,
        }
    }

    /// Focuses a pane and remembers the one it leaves.
    pub fn focus(&mut self, pane: &str) {
        if let Some(old) = self.focused.take().filter(|o| o != pane) {
            self.before.retain(|p| *p != old && p != pane);
            self.before.push(old);
            if self.before.len() > 32 {
                self.before.remove(0);
            }
        }
        self.focused = Some(pane.to_owned());
    }

    /// The focused pane, else the first one.
    pub fn focused_pane(&self) -> Option<String> {
        self.focused.clone().filter(|p| self.root.find(p).is_some()).or_else(|| self.root.panes().first().map(|n| n.id.clone()))
    }

    /// What's drawn: only the zoomed pane when one is zoomed.
    pub fn shown(&self) -> &Node {
        self.zoomed.as_deref().and_then(|z| self.root.find(z)).unwrap_or(&self.root)
    }
}

impl Space {
    pub fn tab(&self, id: &str) -> Option<&Tab> {
        self.tabs.iter().find(|c| c.id == id)
    }

    /// The selected tab, else the first.
    pub fn active_tab(&self) -> Option<&Tab> {
        self.active.as_deref().and_then(|a| self.tab(a)).or(self.tabs.first())
    }

    fn select(&mut self, ctx: &str) {
        if self.tab(ctx).is_some() {
            self.active = Some(ctx.to_owned());
        }
    }
}

impl Model {
    pub fn fresh_id(&mut self, prefix: &str) -> String {
        use std::hash::{BuildHasher, Hasher};
        let random = || std::collections::hash_map::RandomState::new().build_hasher().finish();
        format!("{prefix}{:016x}{:016x}", random(), random())
    }

    pub fn fresh_id_on(&mut self, prefix: &str, machine: Option<&str>) -> String {
        crate::mirror::qualify(&self.fresh_id(prefix), machine)
    }

    /// Machine blocks have one order on every screen; order inside each stays shared.
    pub fn order_spaces(&mut self) {
        self.spaces.sort_by(|a, b| a.machine.cmp(&b.machine));
    }

    pub fn move_space(&mut self, id: &str, index: usize) -> bool {
        self.order_spaces();
        let Some(from) = self.spaces.iter().position(|s| s.id == id) else { return false };
        let machine = self.spaces[from].machine.clone();
        let first = self.spaces.iter().position(|s| s.machine == machine).unwrap();
        let last = self.spaces.iter().rposition(|s| s.machine == machine).unwrap();
        let to = index.saturating_sub(1).clamp(first, last);
        let space = self.spaces.remove(from);
        self.spaces.insert(to, space);
        true
    }

    pub fn place_new_space(&mut self, id: &str, at: crate::settings::NewSpaces) {
        if at == crate::settings::NewSpaces::Top {
            self.move_space(id, 1);
        }
    }

    pub fn active_index(&self) -> Option<usize> {
        let id = self.active.as_deref()?;
        self.spaces.iter().position(|p| p.id == id).or((!self.spaces.is_empty()).then_some(0))
    }

    pub fn active_space(&self) -> Option<&Space> {
        self.active_index().map(|i| &self.spaces[i])
    }

    pub fn active_tab(&self) -> Option<&Tab> {
        self.active_space()?.active_tab()
    }

    pub fn space(&self, id: &str) -> Option<&Space> {
        self.spaces.iter().find(|p| p.id == id)
    }

    pub fn space_mut(&mut self, id: &str) -> Option<&mut Space> {
        self.spaces.iter_mut().find(|p| p.id == id)
    }

    pub fn tabs(&self) -> impl Iterator<Item = &Tab> {
        self.spaces.iter().flat_map(|p| p.tabs.iter())
    }

    pub fn tab(&self, id: &str) -> Option<&Tab> {
        self.tabs().find(|c| c.id == id)
    }

    pub fn tab_mut(&mut self, id: &str) -> Option<&mut Tab> {
        self.spaces.iter_mut().flat_map(|p| p.tabs.iter_mut()).find(|c| c.id == id)
    }

    /// The space holding a tab or a node inside one.
    pub fn space_of(&self, node: &str) -> Option<&Space> {
        self.spaces.iter().find(|p| p.tabs.iter().any(|c| c.id == node || c.root.find(node).is_some()))
    }

    /// The tab holding a node (pane, container).
    pub fn tab_of(&self, node: &str) -> Option<&Tab> {
        self.tabs().find(|c| c.root.find(node).is_some())
    }

    fn tab_of_mut(&mut self, node: &str) -> Option<&mut Tab> {
        self.spaces.iter_mut().flat_map(|p| p.tabs.iter_mut()).find(|c| c.root.find(node).is_some())
    }

    /// Adds a space at the end and selects it.
    /// What a space is called: its name, else its first terminal's checkout
    /// (a worktree's own folder; outside git its folder), as Herdr names workspaces.
    pub fn space_name(&self, p: &Space, home: &str) -> String {
        if !p.name.is_empty() {
            return p.name.clone();
        }
        let first = p.tabs.iter().flat_map(|c| c.root.terminals()).next();
        let folder = first
            .and_then(|n| n.terminal().and_then(|a| self.folder_info.get(a)).map(|f| f.top.clone()).or_else(|| self.pane_folders.get(&n.id).cloned()))
            .unwrap_or_else(|| p.folder.clone());
        folder_name(&folder, home)
    }

    /// What a tab is called: its name, else its place in its space (1, 2, ...).
    pub fn tab_name(p: &Space, c: &Tab) -> String {
        if !c.name.is_empty() {
            return c.name.clone();
        }
        (p.tabs.iter().position(|x| x.id == c.id).unwrap_or(0) + 1).to_string()
    }

    pub fn add_space(&mut self, id: &str, name: &str, folder: &str, ctx: Tab) {
        let active = Some(ctx.id.clone());
        self.spaces.push(Space { id: id.to_owned(), name: name.to_owned(), folder: folder.to_owned(), machine: None, tabs: vec![ctx], active });
        self.recent.retain(|r| r.name != name);
        self.active = Some(id.to_owned());
        self.closed_active = None;
    }

    /// Adds a tab at the end of the space and selects it (not the space).
    pub fn add_tab(&mut self, space: &str, ctx: Tab) -> bool {
        let Some(p) = self.space_mut(space) else { return false };
        let id = ctx.id.clone();
        p.tabs.push(ctx);
        p.active = Some(id);
        true
    }

    /// Splits `target` (a pane) with a new terminal pane and focuses it.
    pub fn split(&mut self, target: &str, axis: Axis, new_pane: &str, address: &str) -> bool {
        self.split_with(target, axis, pane(new_pane, address))
    }

    /// Splits a pane with any block: a terminal, or a mod (a viewer beside the shell).
    pub fn split_with(&mut self, target: &str, axis: Axis, block: Node) -> bool {
        let machine = self.space_of(target).and_then(|s| s.machine.clone());
        let container = self.fresh_id_on("s", machine.as_deref());
        let new_pane = block.id.clone();
        let Some(c) = self.tab_of_mut(target) else { return false };
        if !c.root.split(target, axis, block, container) {
            return false;
        }
        c.zoomed = None;
        c.focus(&new_pane);
        true
    }

    /// Rearranges existing panes in one tab without changing their terminal addresses.
    /// No edge swaps their places; an edge places the source beside the target.
    pub fn move_pane(&mut self, source: &str, target: &str, edge: Option<crate::layout::Edge>) -> bool {
        if source == target {
            return false;
        }
        let Some(tab) = self.tab_of(source) else { return false };
        if !tab.root.find(source).is_some_and(Node::is_pane) || !tab.root.find(target).is_some_and(Node::is_pane) {
            return false;
        }
        let mut root = tab.root.clone();
        if let Some(edge) = edge {
            use crate::layout::Edge;
            let mut pane = root.remove(source).unwrap();
            pane.size = None;
            let axis = if matches!(edge, Edge::Left | Edge::Right) { Axis::Row } else { Axis::Column };
            let machine = self.space_of(source).and_then(|s| s.machine.clone());
            let container = self.fresh_id_on("s", machine.as_deref());
            if !root.split(target, axis, pane, container) {
                return false;
            }
            if matches!(edge, Edge::Left | Edge::Top) {
                root.swap(source, target);
            }
        } else if !root.swap(source, target) {
            return false;
        }
        let tab = self.tab_of_mut(source).unwrap();
        tab.root = root;
        tab.focus(source);
        true
    }

    pub fn move_tab(&mut self, id: &str, destination: &str, index: Option<usize>) -> bool {
        let Some(source) = self.space_of(id).filter(|s| s.tab(id).is_some()) else { return false };
        let Some(target) = self.space(destination) else { return false };
        if source.machine != target.machine { return false; }
        let source_id = source.id.clone();
        if source_id == destination {
            let space = self.space_mut(destination).unwrap();
            let from = space.tabs.iter().position(|t| t.id == id).unwrap();
            let tab = space.tabs.remove(from);
            let to = index.map_or(space.tabs.len(), |i| i.saturating_sub(1).min(space.tabs.len()));
            space.tabs.insert(to, tab);
            return true;
        }
        let tab = self.tab(id).unwrap().clone();
        self.remove_tab(id);
        let target = self.space_mut(destination).unwrap();
        let to = index.map_or(target.tabs.len(), |i| i.saturating_sub(1).min(target.tabs.len()));
        target.tabs.insert(to, tab);
        self.select_tab(id);
        true
    }

    /// Splits a whole tab in beside the focused pane of another tab on the same machine, keeping its
    /// layout and pane IDs. The source tab closes, and its space too if it was the last tab.
    pub fn merge_tab(&mut self, source: &str, into: &str) -> bool {
        if source == into { return false; }
        let (Some(from), Some(to)) = (self.space_of(source), self.space_of(into)) else { return false };
        if from.machine != to.machine { return false; }
        let machine = from.machine.clone();
        let (Some(tab), Some(destination)) = (from.tab(source).cloned(), to.tab(into)) else { return false };
        let Some(target) = destination.focused_pane() else { return false };
        let mut root = destination.root.clone();
        let mut block = match tab.root.children() {
            [only] => only.clone(),
            _ => Node { id: self.fresh_id_on("s", machine.as_deref()), ..tab.root.clone() },
        };
        block.size = None;
        let container = self.fresh_id_on("s", machine.as_deref());
        if !root.split(&target, Axis::Row, block, container) { return false; }
        self.remove_tab(source);
        let destination = self.tab_mut(into).unwrap();
        destination.root = root;
        destination.zoomed = None;
        match tab.focused_pane() {
            Some(pane) => self.focus_pane(&pane),
            None => self.select_tab(into),
        };
        true
    }

    pub fn move_pane_to(&mut self, pane: &str, space: Option<&str>, tab: Option<&str>, target: Option<&str>, edge: Option<crate::layout::Edge>) -> bool {
        if [space.is_some(), tab.is_some(), target.is_some()].into_iter().filter(|present| *present).count() != 1 { return false; }
        let Some(source_space) = self.space_of(pane) else { return false };
        let Some(block) = self.tab_of(pane).and_then(|t| t.root.find(pane)).filter(|n| n.is_pane()).cloned() else { return false };
        let destination_tab = target.and_then(|id| self.tab_of(id)).or_else(|| tab.and_then(|id| self.tab(id)));
        if target.is_some_and(|id| !destination_tab.is_some_and(|t| t.root.find(id).is_some_and(Node::is_pane))) { return false; }
        if tab.is_some() && destination_tab.is_none() { return false; }
        let destination = destination_tab.and_then(|t| self.space_of(&t.id)).or_else(|| space.and_then(|id| self.space(id)));
        let Some(destination) = destination else { return false };
        if source_space.machine != destination.machine { return false; }
        let machine = destination.machine.clone();
        let destination_space = destination.id.clone();
        let destination_tab = destination_tab.map(|t| t.id.clone());
        if destination_tab.as_deref() == self.tab_of(pane).map(|t| t.id.as_str()) {
            if !target.is_some_and(|target| self.move_pane(pane, target, edge)) { return false; }
            self.focus_pane(pane);
            return true;
        }
        let mut block = block;
        block.size = None;
        if let Some(tab) = destination_tab {
            let target = target.map(str::to_owned).or_else(|| self.tab(&tab).and_then(Tab::focused_pane));
            let Some(target) = target else { return false };
            let edge = edge.unwrap_or(crate::layout::Edge::Right);
            let mut root = self.tab(&tab).unwrap().root.clone();
            let container = self.fresh_id_on("s", machine.as_deref());
            let axis = if matches!(edge, crate::layout::Edge::Left | crate::layout::Edge::Right) { Axis::Row } else { Axis::Column };
            if !root.split(&target, axis, block, container) { return false; }
            if matches!(edge, crate::layout::Edge::Left | crate::layout::Edge::Top) { root.swap(pane, &target); }
            self.remove_pane(pane);
            let tab = self.tab_mut(&tab).unwrap();
            tab.root = root;
            tab.zoomed = None;
        } else {
            if self.tab_of(pane).is_some_and(|t| t.root.panes().len() == 1) && self.space_of(pane).is_some_and(|s| s.id == destination_space) { return false; }
            let id = self.fresh_id_on("c", machine.as_deref());
            self.remove_pane(pane);
            self.add_tab(&destination_space, Tab::with_pane(&id, "", block));
        }
        self.focus_pane(pane);
        true
    }

    pub fn move_to_new_space(&mut self, node: &str, folder: &str, index: Option<usize>) -> Option<String> {
        let source = self.space_of(node)?;
        let machine = source.machine.clone();
        let at = index.unwrap_or_else(|| self.spaces.iter().position(|s| s.id == source.id).unwrap() + 2);
        let tab = if let Some(tab) = source.tab(node).cloned() {
            if source.tabs.len() == 1 { return None; }
            self.remove_tab(node);
            tab
        } else {
            let mut block = self.tab_of(node)?.root.find(node).filter(|n| n.is_pane()).cloned()?;
            if source.tabs.len() == 1 && self.tab_of(node)?.root.panes().len() == 1 { return None; }
            block.size = None;
            self.remove_pane(node);
            Tab::with_pane(&self.fresh_id_on("c", machine.as_deref()), "", block)
        };
        let space = self.fresh_id_on("sp", machine.as_deref());
        self.add_space(&space, "", folder, tab);
        self.space_mut(&space)?.machine = machine;
        self.move_space(&space, at);
        Some(space)
    }

    /// Removes a pane. Returns what else closed: the tab, and the space if it was its last.
    pub fn remove_pane(&mut self, pane_id: &str) -> (bool, bool) {
        let Some(c) = self.tab_of_mut(pane_id) else { return (false, false) };
        c.root.remove(pane_id);
        if c.zoomed.as_deref() == Some(pane_id) {
            c.zoomed = None;
        }
        if !c.root.panes().is_empty() {
            c.before.retain(|p| p != pane_id);
            if c.focused.as_deref() == Some(pane_id) {
                // Back to the pane focused before it that's still here, else the first.
                let here: Vec<String> = c.root.panes().iter().map(|n| n.id.clone()).collect();
                c.before.retain(|p| here.contains(p));
                c.focused = c.before.pop().or_else(|| here.first().cloned());
            }
            return (false, false);
        }
        let id = c.id.clone();
        let (_, space_closed) = self.remove_tab(&id);
        (true, space_closed)
    }

    /// Removes a tab. Returns its terminal addresses and whether its space closed.
    pub fn remove_tab(&mut self, ctx: &str) -> (Vec<String>, bool) {
        let Some(pi) = self.spaces.iter().position(|p| p.tab(ctx).is_some()) else { return (vec![], false) };
        let p = &mut self.spaces[pi];
        let ci = p.tabs.iter().position(|c| c.id == ctx).unwrap();
        let removed = p.tabs.remove(ci);
        if p.active.as_deref() == Some(ctx) {
            // The tab that slides into the slot, or the last one.
            p.active = p.tabs.get(ci).or(p.tabs.last()).map(|c| c.id.clone());
        }
        let closed = p.tabs.is_empty();
        if closed {
            let id = p.id.clone();
            self.remove_space(&id);
        }
        (addresses(&removed.root), closed)
    }

    /// Removes a space (remembered in `recent`). Returns its terminal addresses.
    pub fn remove_space(&mut self, id: &str) -> Vec<String> {
        let Some(pi) = self.spaces.iter().position(|p| p.id == id) else { return vec![] };
        let was_active = self.active_index() == Some(pi);
        let p = self.spaces.remove(pi);
        self.recent.retain(|r| r.name != p.name);
        self.recent.insert(0, Recent { name: p.name.clone(), folder: p.folder.clone() });
        self.recent.truncate(20);
        if was_active {
            self.active = self.spaces.get(pi).or(self.spaces.last()).map(|p| p.id.clone());
            self.closed_active = Some(p.id.clone());
        }
        p.tabs.iter().flat_map(|c| addresses(&c.root)).collect()
    }

    /// The focused pane of the selected space's selected tab.
    pub fn focused_pane(&self) -> Option<String> {
        self.active_tab()?.focused_pane()
    }

    /// Selects a tab and its space. Shown again, a settled tab is back.
    pub fn select_tab(&mut self, ctx: &str) -> bool {
        let Some(p) = self.spaces.iter_mut().find(|p| p.tab(ctx).is_some()) else { return false };
        p.select(ctx);
        self.active = Some(p.id.clone());
        self.closed_active = None;
        self.unsettle(ctx);
        true
    }

    /// Puts a tab away. The shown one hands over to the next unsettled
    /// tab of its space, if there is one.
    pub fn settle(&mut self, ctx: &str, now: u64) -> bool {
        let Some(c) = self.tab_mut(ctx) else { return false };
        c.settled = Some(now);
        let Some(p) = self.spaces.iter_mut().find(|p| p.tab(ctx).is_some()) else { return true };
        if p.active_tab().is_some_and(|c| c.id == ctx) {
            let i = p.tabs.iter().position(|c| c.id == ctx).unwrap_or(0);
            let n = p.tabs.len();
            if let Some(next) = (1..n).map(|k| &p.tabs[(i + k) % n]).find(|c| c.settled.is_none()) {
                p.active = Some(next.id.clone());
            }
        }
        true
    }

    pub fn unsettle(&mut self, ctx: &str) -> bool {
        self.tab_mut(ctx).is_some_and(|c| c.settled.take().is_some())
    }

    /// Focuses a pane anywhere: selects its space and tab.
    pub fn focus_pane(&mut self, pane_id: &str) -> bool {
        let Some(c) = self.tab_of_mut(pane_id) else { return false };
        c.focus(pane_id);
        let ctx = c.id.clone();
        self.select_tab(&ctx)
    }

    /// The address shown in a pane block.
    pub fn address_of(&self, pane_id: &str) -> Option<String> {
        self.tabs().find_map(|c| c.root.find(pane_id)).and_then(|n| n.terminal()).map(str::to_owned)
    }

    pub fn pane_of(&self, address: &str) -> Option<String> {
        self.tabs().flat_map(|c| c.root.terminals()).find(|n| n.terminal() == Some(address)).map(|n| n.id.clone())
    }

    /// Every terminal in every tab, in space → tab → pane order.
    pub fn all_addresses(&self) -> Vec<String> {
        self.tabs().flat_map(|c| addresses(&c.root)).collect()
    }

    /// Applies a status word from core (Herdr's seen rules).
    pub fn set_word(&mut self, address: &str, word: Option<String>, app: Option<String>, looking: bool) -> bool {
        let a = self.agents.entry(address.to_owned()).or_insert_with(|| Agent { seen: true, ..Default::default() });
        a.app = app.or(a.app.take());
        if a.word == word {
            return false;
        }
        let was_busy = matches!(a.word.as_deref(), Some("working" | "blocked"));
        match word.as_deref() {
            Some("working" | "blocked") => a.seen = true,
            // A finish you didn't watch is "done" until you look at it.
            Some(_) if was_busy => a.seen = looking,
            _ => {}
        }
        a.word = word;
        self.seq += 1;
        a.seq = self.seq;
        a.since = now_ms();
        true
    }

    /// Herdr's attention rule for a change of 7501 word: needing you always
    /// alerts; finishing alerts only if the person wasn't looking.
    pub fn alert(prev: Option<&str>, new: Option<&str>, looking: bool) -> Option<Alert> {
        let blocked = |w: Option<&str>| matches!(w, Some("blocked" | "error"));
        let busy = |w: Option<&str>| matches!(w, Some("working" | "blocked" | "error"));
        if blocked(new) && !blocked(prev) {
            Some(Alert::Blocked)
        } else if busy(prev) && new.is_some() && !busy(new) && !looking {
            Some(Alert::Done)
        } else {
            None
        }
    }

    /// `alert` for one terminal: only ours ring. A sub-agent reports to its
    /// parent; a terminal in none of the spaces (another machine's, another
    /// app's) isn't the person's business here.
    pub fn alert_for(&self, addr: &str, sub_agent: bool, prev: Option<&str>, new: Option<&str>, looking: bool) -> Option<Alert> {
        if sub_agent || self.pane_of(addr).is_none() {
            return None;
        }
        Self::alert(prev, new, looking)
    }

    /// Marks what the person is looking at as seen.
    pub fn mark_seen(&mut self, addresses: &[String]) -> bool {
        let mut changed = false;
        for addr in addresses {
            if let Some(a) = self.agents.get_mut(addr)
                && !a.seen
            {
                a.seen = true;
                changed = true;
            }
        }
        changed
    }

    /// Core's turn and the shared seen turn for an agent; true when either changed.
    pub fn set_turn(&mut self, address: &str, turn: u64, seen_turn: Option<u64>) -> bool {
        let Some(a) = self.agents.get_mut(address) else { return false };
        let changed = (a.turn, a.seen_turn) != (turn, seen_turn);
        (a.turn, a.seen_turn) = (turn, seen_turn);
        changed
    }

    /// What the UI shows: working, blocked, done (finished, unseen), idle, or None (not an agent).
    pub fn status(&self, address: &str) -> Option<&'static str> {
        let a = self.agents.get(address)?;
        Some(match a.word.as_deref()? {
            "working" => "working",
            "blocked" | "error" => "blocked",
            _ if a.seen_turn.map_or(!a.seen, |s| a.turn > s) => "done",
            _ => "idle",
        })
    }

    /// When something in a tab last changed state, ms (None: nothing since the app started).
    pub fn changed_at(&self, c: &Tab) -> Option<u64> {
        addresses(&c.root).iter().filter_map(|a| self.agents.get(a)).map(|a| a.since).filter(|t| *t > 0).max()
    }

    /// Since when an agent in a tab has been working, ms (the earliest, if several).
    pub fn working_since(&self, c: &Tab) -> Option<u64> {
        addresses(&c.root)
            .iter()
            .filter_map(|a| self.agents.get(a))
            .filter(|a| a.word.as_deref() == Some("working") && a.since > 0)
            .map(|a| a.since)
            .min()
    }

    /// The most urgent status among some terminals.
    pub fn rollup<'a>(&self, addresses: impl IntoIterator<Item = &'a String>) -> Option<&'static str> {
        addresses.into_iter().filter_map(|a| self.status(a)).max_by_key(|s| priority(Some(s)))
    }


}

pub fn pane(id: &str, address: &str) -> Node {
    Node::block(id, Content::Terminal { terminal: address.to_owned() })
}

/// A folder as a name: its last part, `~` for the home folder (`/` and `\` both).
pub fn folder_name(path: &str, home: &str) -> String {
    let full = path;
    let path = path.trim_end_matches(['/', '\\']);
    let home = home.trim_end_matches(['/', '\\']);
    let same = if cfg!(windows) { path.eq_ignore_ascii_case(home) } else { path == home };
    if full.is_empty() || same {
        return "~".into();
    }
    if path.is_empty() {
        return full[..1].to_owned();
    }
    path.rsplit(['/', '\\']).find(|s| !s.is_empty()).unwrap_or(path).to_owned()
}

/// Terminal addresses in a subtree, in tree order.
pub fn now_ms() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

pub fn addresses(node: &Node) -> Vec<String> {
    node.terminals().iter().filter_map(|n| n.terminal().map(str::to_owned)).collect()
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct FolderInfo {
    /// The checkout's top folder (a worktree's own), else the folder itself.
    pub top: String,
    pub branch: Option<String>,
}

/// A space as mods see it. `name` is what to call it; `named`: someone gave it
/// (else it's Herdr's automatic name, which a mod may show its own way).
pub fn space_json(m: &Model, p: &Space, index: usize, branch: Option<&str>, home: &str) -> Value {
    let active = p.active_tab().map(|c| c.id.clone());
    let tabs: Vec<Value> = p
        .tabs
        .iter()
        .enumerate()
        .map(|(i, c)| {
            json!({
                "id": c.id,
                "index": i + 1,
                "name": Model::tab_name(p, c),
                "named": !c.name.is_empty(),
                "active": Some(&c.id) == active.as_ref(),
                "status": m.rollup(&addresses(&c.root)),
                "panes": c.root.panes().len(),
                "zoomed": c.zoomed.is_some(),
                "settled": c.settled.is_some(),
                "settled_at": c.settled,
                "changed_at": m.changed_at(c),
                "working_since": m.working_since(c),
            })
        })
        .collect();
    let all: Vec<String> = p.tabs.iter().flat_map(|c| addresses(&c.root)).collect();
    json!({
        "id": p.id,
        "index": index + 1,
        "name": m.space_name(p, home),
        "named": !p.name.is_empty(),
        "folder": p.folder,
        "machine": p.machine,
        "branch": branch,
        "active": m.active.as_deref() == Some(&p.id),
        "status": m.rollup(&all),
        "tabs": tabs,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn folders_name_as_in_herdr_on_every_system() {
        assert_eq!(folder_name("/home/can", "/home/can"), "~");
        assert_eq!(folder_name("/home/can/", "/home/can"), "~");
        assert_eq!(folder_name("/Users/can/Projects/herdr", "/Users/can"), "herdr");
        assert_eq!(folder_name("/", "/home/can"), "/");
        assert_eq!(folder_name("", "/home/can"), "~");
        assert_eq!(folder_name(r"C:\Users\can\src\api", r"C:\Users\can"), "api");
        assert_eq!(folder_name(r"\\?\C:\Users\can\src\api\", r"C:\Users\can"), "api");
        assert_eq!(folder_name("C:/Users/can/src/web", r"C:\Users\can"), "web");
    }

    #[test]
    fn new_spaces_go_first_or_last_among_their_machines_spaces() {
        use crate::settings::NewSpaces;
        let mut m = Model::default();
        let add = |m: &mut Model, id: &str, machine: Option<&str>, at: NewSpaces| {
            m.add_space(id, id, "", Tab::new(&format!("tab-{id}"), "", &format!("pane-{id}"), &format!("t-{id}")));
            m.space_mut(id).unwrap().machine = machine.map(str::to_owned);
            m.place_new_space(id, at);
        };
        add(&mut m, "a", None, NewSpaces::Bottom);
        add(&mut m, "b", None, NewSpaces::Bottom);
        add(&mut m, "r1", Some("vps"), NewSpaces::Top);
        add(&mut m, "c", None, NewSpaces::Top);
        add(&mut m, "r2", Some("vps"), NewSpaces::Top);
        add(&mut m, "d", None, NewSpaces::Bottom);
        m.order_spaces();
        let order: Vec<&str> = m.spaces.iter().map(|s| s.id.as_str()).collect();
        assert_eq!(order, ["c", "a", "b", "d", "r2", "r1"]);
    }

    #[test]
    fn unnamed_spaces_follow_their_first_terminal_and_tabs_count() {
        let mut m = Model::default();
        m.add_space("p1", "", "/home/me", Tab::new("c1", "", "x1", "t1"));
        m.add_tab("p1", Tab::new("c2", "review", "x2", "t2"));
        m.add_tab("p1", Tab::new("c3", "", "x3", "t3"));
        let p = m.space("p1").unwrap().clone();
        assert_eq!(m.space_name(&p, "/home/me"), "~");
        m.pane_folders.insert("x1".into(), "/src/notes".into());
        assert_eq!(m.space_name(&p, "/home/me"), "notes");
        m.folder_info.insert("t1".into(), FolderInfo { top: "/src/herdr".into(), branch: Some("main".into()) });
        assert_eq!(m.space_name(&p, "/home/me"), "herdr");
        let names: Vec<String> = p.tabs.iter().map(|c| Model::tab_name(&p, c)).collect();
        assert_eq!(names.iter().map(String::as_str).collect::<Vec<_>>(), ["1", "review", "3"]);
        m.space_mut("p1").unwrap().name = "api".into();
        assert_eq!(m.space_name(m.space("p1").unwrap(), "/home/me"), "api");
    }

    #[test]
    fn alerts_follow_herdr() {
        let alert = Model::alert;
        assert_eq!(alert(Some("working"), Some("blocked"), true), Some(Alert::Blocked));
        assert_eq!(alert(Some("blocked"), Some("error"), false), None);
        assert_eq!(alert(Some("working"), Some("idle"), false), Some(Alert::Done));
        assert_eq!(alert(Some("blocked"), Some("done"), false), Some(Alert::Done));
        assert_eq!(alert(Some("working"), Some("idle"), true), None);
        assert_eq!(alert(None, Some("idle"), false), None);
        assert_eq!(alert(Some("working"), None, false), None);
    }

    #[test]
    fn only_our_own_agents_alert() {
        let m = model_with_one();
        // In a space: it rings.
        assert_eq!(m.alert_for("t1", false, Some("working"), Some("done"), false), Some(Alert::Done));
        // Another machine's, or another app's, in none of the spaces: quiet.
        assert_eq!(m.alert_for("vps/t7", false, Some("working"), Some("done"), false), None);
        assert_eq!(m.alert_for("t9", false, Some("working"), Some("blocked"), false), None);
        // A sub-agent reports to its parent, not to the person.
        assert_eq!(m.alert_for("t1", true, Some("working"), Some("blocked"), false), None);
    }

    fn model_with_one() -> Model {
        let mut m = Model::default();
        m.add_space("p1", "api", "/src/api", Tab::new("c1", "fix login", "x1", "t1"));
        m
    }

    #[test]
    fn settling_the_shown_tab_hands_over_and_showing_it_brings_it_back() {
        let mut m = model_with_one();
        m.add_tab("p1", Tab::new("c2", "docs", "x2", "t2"));
        m.select_tab("c1");
        assert!(m.settle("c1", 5));
        assert_eq!(m.active_tab().map(|c| c.id.as_str()), Some("c2"));
        assert_eq!(m.tab("c1").unwrap().settled, Some(5));
        // The last unsettled one stays shown, settled.
        assert!(m.settle("c2", 6));
        assert_eq!(m.active_tab().map(|c| c.id.as_str()), Some("c2"));
        m.select_tab("c1");
        assert_eq!(m.tab("c1").unwrap().settled, None);
    }

    #[test]
    fn closing_the_last_pane_closes_tab_then_space_and_remembers_it() {
        let mut m = model_with_one();
        m.add_tab("p1", Tab::new("c2", "docs", "x2", "t2"));
        m.add_space("p2", "web", "/src/web", Tab::new("c3", "deploy", "x3", "t3"));
        assert_eq!(m.active.as_deref(), Some("p2"));
        assert_eq!(m.remove_pane("x3"), (true, true));
        assert_eq!(m.active.as_deref(), Some("p1"));
        assert_eq!(m.recent, [Recent { name: "web".into(), folder: "/src/web".into() }]);
        // A tab closes with its last pane; the space stays while it has another.
        assert_eq!(m.remove_pane("x2"), (true, false));
        assert_eq!(m.active_tab().map(|c| c.id.as_str()), Some("c1"));
        // Opening it again takes it off the recent list.
        m.add_space("p4", "web", "/src/web", Tab::new("c4", "x", "x4", "t4"));
        assert!(m.recent.is_empty());
    }

    #[test]
    fn a_mod_is_a_pane_beside_terminals() {
        let mut m = model_with_one();
        let viewer = Node::block("x2", Content::Mod { name: "markdown".into(), props: json!({ "file": "README.md" }) });
        assert!(m.split_with("x1", Axis::Row, viewer));
        let c = m.tab("c1").unwrap();
        assert_eq!(c.root.panes().len(), 2);
        assert_eq!(c.focused.as_deref(), Some("x2"));
        // It has no terminal: nothing to restart or kill, and the tab survives
        // its terminal pane closing.
        assert_eq!(m.address_of("x2"), None);
        assert_eq!(m.remove_pane("x1"), (false, false));
        assert_eq!(m.tab("c1").unwrap().root.panes().len(), 1);
    }

    #[test]
    fn pane_moves_preserve_terminals_and_focus_for_swap_and_every_edge() {
        use crate::layout::Edge;
        for edge in [None, Some(Edge::Left), Some(Edge::Right), Some(Edge::Top), Some(Edge::Bottom)] {
            let mut m = model_with_one();
            m.split("x1", Axis::Row, "x2", "t2");
            m.split("x2", Axis::Column, "x3", "t3");
            assert!(m.move_pane("x1", "x3", edge));
            assert_eq!(m.focused_pane().as_deref(), Some("x1"));
            for (pane, address) in [("x1", "t1"), ("x2", "t2"), ("x3", "t3")] {
                assert_eq!(m.address_of(pane).as_deref(), Some(address));
            }
            let root = &m.active_tab().unwrap().root;
            assert_eq!(root.panes().len(), 3);
            if let Some(edge) = edge {
                let parent = root.parent_of("x1").unwrap();
                let expected_axis = if matches!(edge, Edge::Left | Edge::Right) { Axis::Row } else { Axis::Column };
                assert_eq!(parent.axis(), Some(expected_axis));
                let ids: Vec<_> = parent.children().iter().map(|n| n.id.as_str()).collect();
                let source = ids.iter().position(|id| *id == "x1").unwrap();
                let target = ids.iter().position(|id| *id == "x3").unwrap();
                assert_eq!(source < target, matches!(edge, Edge::Left | Edge::Top));
                assert_eq!(source.abs_diff(target), 1);
            }
        }
    }

    #[test]
    fn cross_axis_pane_moves_split_equally_not_with_the_old_slot_size() {
        use crate::layout::{Edge, Size};
        for old_size in [Some(Size::Weight { weight: 0.5 }), Some(Size::Px { px: 200. })] {
            let mut m = model_with_one();
            m.split("x1", Axis::Row, "x2", "t2");
            m.tab_of_mut("x2").unwrap().root.find_mut("x2").unwrap().size = old_size;
            assert!(m.move_pane("x2", "x1", Some(Edge::Bottom)));
            let parent = m.active_tab().unwrap().root.parent_of("x2").unwrap();
            assert_eq!(parent.children()[0].size, None);
            assert_eq!(parent.children()[1].size, None);
        }
    }

    #[test]
    fn invalid_pane_moves_leave_the_model_alone() {
        let mut m = model_with_one();
        m.add_tab("p1", Tab::new("c2", "docs", "x2", "t2"));
        let before = format!("{:?}", m.spaces);
        for (source, target) in [("x1", "x1"), ("x1", "missing"), ("missing", "x1"), ("x1", "x2"), ("c1", "x1")] {
            assert!(!m.move_pane(source, target, None));
            assert_eq!(format!("{:?}", m.spaces), before);
        }
    }

    #[test]
    fn transferring_tabs_preserves_the_tree_and_repairs_the_source_selection() {
        let mut m = model_with_one();
        m.split("x1", Axis::Column, "x4", "t4");
        m.add_tab("p1", Tab::new("c2", "other", "x2", "t2"));
        m.add_space("p2", "web", "/web", Tab::new("c3", "target", "x3", "t3"));
        m.select_tab("c1");
        m.tab_mut("c1").unwrap().zoomed = Some("x4".into());
        let root = serde_json::to_value(&m.tab("c1").unwrap().root).unwrap();
        assert!(m.move_tab("c1", "p2", Some(1)));
        assert_eq!(serde_json::to_value(&m.tab("c1").unwrap().root).unwrap(), root);
        assert_eq!(m.tab("c1").unwrap().name, "fix login");
        assert_eq!(m.tab("c1").unwrap().zoomed.as_deref(), Some("x4"));
        assert_eq!(m.focused_pane().as_deref(), Some("x4"));
        assert_eq!(m.space("p1").unwrap().active.as_deref(), Some("c2"));
        assert_eq!(m.space("p2").unwrap().tabs[0].id, "c1");
        assert!(m.move_tab("c2", "p2", None));
        assert!(m.space("p1").is_none());
        assert_eq!(m.recent[0].name, "api");
        assert!(m.move_tab("c2", "p2", Some(1)));
        assert_eq!(m.space("p2").unwrap().tabs[0].id, "c2");
    }

    #[test]
    fn merged_tabs_split_in_beside_the_focused_pane_and_keep_their_layout() {
        let mut m = model_with_one();
        m.split("x1", Axis::Column, "x4", "t4");
        m.tab_mut("c1").unwrap().focus("x1");
        m.add_tab("p1", Tab::new("c2", "single", "x2", "t2"));
        m.add_space("p2", "web", "/web", Tab::new("c3", "target", "x3", "t3"));
        m.split("x3", Axis::Row, "x5", "t5");
        m.tab_mut("c3").unwrap().focus("x3");
        let before = format!("{:?}", m.spaces);
        for (source, into) in [("c1", "c1"), ("missing", "c3"), ("c1", "missing"), ("x1", "c3")] {
            assert!(!m.merge_tab(source, into));
            assert_eq!(format!("{:?}", m.spaces), before);
        }
        assert!(m.merge_tab("c1", "c3"));
        assert!(m.tab("c1").is_none());
        let target = m.tab("c3").unwrap();
        assert_eq!(target.root.panes().iter().map(|n| n.id.as_str()).collect::<Vec<_>>(), ["x3", "x1", "x4", "x5"]);
        assert_eq!(target.root.parent_of("x1").unwrap().axis(), Some(Axis::Column));
        assert!(target.root.find("c1").is_none());
        assert_eq!(m.address_of("x4").as_deref(), Some("t4"));
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
        assert!(m.merge_tab("c2", "c3"));
        assert!(m.space("p1").is_none());
        assert_eq!(m.focused_pane().as_deref(), Some("x2"));
        assert_eq!(m.tab("c3").unwrap().root.panes().len(), 5);
    }

    #[test]
    fn panes_move_between_tabs_and_spaces_without_changing_identity() {
        let mut m = model_with_one();
        let viewer = Node::block("viewer", Content::Mod { name: "markdown".into(), props: json!({"file":"notes.md"}) });
        m.split_with("x1", Axis::Column, viewer.clone());
        m.add_space("p2", "web", "/web", Tab::new("c2", "target", "x2", "t2"));
        assert!(m.move_pane_to("viewer", Some("p2"), None, None, None));
        assert_eq!(m.space_of("viewer").unwrap().id, "p2");
        assert_eq!(serde_json::to_value(m.tab_of("viewer").unwrap().root.find("viewer").unwrap()).unwrap(), serde_json::to_value(viewer).unwrap());
        assert_eq!(m.tab("c1").unwrap().root.panes().len(), 1);
        assert!(m.move_pane_to("x1", None, None, Some("x2"), Some(crate::layout::Edge::Bottom)));
        assert!(m.space("p1").is_none());
        assert_eq!(m.address_of("x1").as_deref(), Some("t1"));
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
        assert_eq!(m.tab("c2").unwrap().root.panes().len(), 2);
        assert!(m.move_pane_to("viewer", None, Some("c2"), None, None));
        assert_eq!(m.space("p2").unwrap().tabs.len(), 1);
        assert_eq!(m.tab("c2").unwrap().root.panes().len(), 3);
    }

    #[test]
    fn panes_and_tabs_become_new_spaces_beside_their_source() {
        let mut m = model_with_one();
        assert!(m.move_to_new_space("x1", "/src/api", None).is_none());
        assert!(m.move_to_new_space("c1", "/src/api", None).is_none());
        assert!(m.split("x1", Axis::Row, "x2", "t2"));
        m.add_space("p2", "web", "/web", Tab::new("c2", "web", "x3", "t3"));
        let broken = m.move_to_new_space("x2", "/src/api/ui", None).unwrap();
        assert_eq!(m.spaces.iter().map(|s| s.id.as_str()).collect::<Vec<_>>(), ["p1", broken.as_str(), "p2"]);
        assert_eq!(m.active_space().unwrap().id, broken);
        assert_eq!(m.focused_pane().as_deref(), Some("x2"));
        assert_eq!(m.address_of("x2").as_deref(), Some("t2"));
        assert_eq!(m.space(&broken).unwrap().folder, "/src/api/ui");
        assert_eq!(m.tab("c1").unwrap().root.panes().len(), 1);
        m.add_tab("p2", Tab::new("c3", "docs", "x4", "t4"));
        let first = m.move_to_new_space("c3", "/web", Some(1)).unwrap();
        assert_eq!(m.spaces[0].id, first);
        assert_eq!(m.spaces[0].tabs[0].id, "c3");
        assert_eq!(m.space("p2").unwrap().tabs.len(), 1);
    }

    #[test]
    fn moving_within_an_inactive_tab_selects_it_only_after_success() {
        let mut m = model_with_one();
        assert!(m.split("x1", Axis::Row, "x2", "t2"));
        m.add_space("p2", "visible", "", Tab::new("c2", "visible", "x3", "t3"));
        for (pane, tab, target) in [("x1", None, Some("x1")), ("missing", None, Some("x2")), ("x1", Some("c1"), None)] {
            assert!(!m.move_pane_to(pane, None, tab, target, None));
            assert_eq!(m.active_tab().unwrap().id, "c2");
            assert_eq!(m.focused_pane().as_deref(), Some("x3"));
        }
        assert!(m.move_pane_to("x1", None, None, Some("x2"), None));
        assert_eq!(m.active_space().unwrap().id, "p1");
        assert_eq!(m.active_tab().unwrap().id, "c1");
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
    }

    #[test]
    fn remote_transfers_round_trip_in_their_machine_document_and_reject_other_machines() {
        let mut local = model_with_one();
        local.add_space("p2", "target", "", Tab::new("c2", "target", "x2", "t2"));
        let mut m = model_with_one();
        crate::mirror::Document::capture(&local, None).replace(&mut m, Some("vps"));
        let before = format!("{:?}", m.spaces);
        for (source, destination) in [("x1", "vps/p2"), ("missing", "p1"), ("vps/x1", "missing")] {
            assert!(!m.move_pane_to(source, Some(destination), None, None, None));
            assert_eq!(format!("{:?}", m.spaces), before);
        }
        assert!(!m.move_tab("c1", "vps/p2", None));
        assert!(!m.move_tab("missing", "p1", None));
        assert_eq!(format!("{:?}", m.spaces), before);
        assert!(m.move_pane_to("vps/x1", Some("vps/p2"), None, None, None));
        let moved_tab = m.tab_of("vps/x1").unwrap().id.clone();
        assert!(moved_tab.starts_with("vps/"));
        let document = crate::mirror::Document::capture(&m, Some("vps"));
        let encoded = serde_json::to_string(&document).unwrap();
        assert!(!encoded.contains("vps/"));
        let mut restored = Model::default();
        serde_json::from_str::<crate::mirror::Document>(&encoded).unwrap().replace(&mut restored, Some("vps"));
        assert_eq!(restored.address_of("vps/x1").as_deref(), Some("vps/t1"));
        assert_eq!(restored.tab_of("vps/x1").unwrap().id, moved_tab);
        assert_eq!(restored.space_of("vps/x1").unwrap().id, "vps/p2");
        assert_eq!(m.address_of("x1").as_deref(), Some("t1"));
    }

    #[test]
    fn new_tabs_go_at_the_end() {
        let mut m = model_with_one();
        m.add_tab("p1", Tab::new("c2", "b", "x2", "t2"));
        m.select_tab("c1");
        m.add_tab("p1", Tab::new("c3", "c", "x3", "t3"));
        let order: Vec<&str> = m.spaces[0].tabs.iter().map(|c| c.id.as_str()).collect();
        assert_eq!(order, ["c1", "c2", "c3"]);
        assert_eq!(m.active_tab().map(|c| c.id.as_str()), Some("c3"));
    }

    #[test]
    fn splits_focus_the_new_pane_and_closing_it_moves_focus() {
        let mut m = model_with_one();
        assert!(m.split("x1", Axis::Row, "x9", "t9"));
        assert_eq!(m.focused_pane().as_deref(), Some("x9"));
        assert_eq!(m.remove_pane("x9"), (false, false));
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
        // The arrangement keeps the tab's id with one pane left.
        assert_eq!(m.active_tab().unwrap().root.id, "c1");
    }

    #[test]
    fn closing_the_focused_pane_goes_back_to_the_one_before() {
        let mut m = model_with_one();
        m.split("x1", Axis::Row, "x2", "t2");
        m.split("x2", Axis::Row, "x3", "t3");
        // From x2 to x3; closing x3 lands on x2, not on the first pane.
        m.remove_pane("x3");
        assert_eq!(m.focused_pane().as_deref(), Some("x2"));
        // Clicked around: x1, then x2; close x2 and it's x1.
        m.split("x2", Axis::Row, "x4", "t4");
        m.focus_pane("x1");
        m.focus_pane("x4");
        m.remove_pane("x4");
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
        // The one before is gone too: the next one back that's still there.
        m.split("x2", Axis::Row, "x5", "t5");
        m.focus_pane("x2");
        m.remove_pane("x5");
        m.remove_pane("x2");
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
    }

    #[test]
    fn finishes_you_did_not_watch_are_done_until_seen() {
        let mut m = model_with_one();
        m.set_word("t1", Some("working".into()), Some("claude".into()), false);
        assert_eq!(m.status("t1"), Some("working"));
        m.set_word("t1", Some("idle".into()), None, false);
        assert_eq!(m.status("t1"), Some("done"));
        assert_eq!(m.rollup(&m.all_addresses()), Some("done"));
        m.mark_seen(&["t1".into()]);
        assert_eq!(m.status("t1"), Some("idle"));
        // Watching it finish: straight to idle.
        m.set_word("t1", Some("working".into()), None, true);
        m.set_word("t1", Some("done".into()), None, true);
        assert_eq!(m.status("t1"), Some("idle"));
        m.set_word("t1", Some("blocked".into()), None, true);
        assert_eq!(m.rollup(&m.all_addresses()), Some("blocked"));
    }

    #[test]
    fn a_shared_seen_turn_decides_over_this_screen() {
        let mut m = model_with_one();
        m.set_word("t1", Some("working".into()), None, true);
        m.set_word("t1", Some("idle".into()), None, true);
        assert_eq!(m.status("t1"), Some("idle"));
        // Another client hasn't seen turn 3 (marked unread): done, though we watched.
        assert!(m.set_turn("t1", 3, Some(2)));
        assert_eq!(m.status("t1"), Some("done"));
        assert!(!m.set_turn("t1", 3, Some(2)));
        // Seen elsewhere: idle, though we didn't watch.
        m.set_word("t1", Some("working".into()), None, false);
        m.set_word("t1", Some("idle".into()), None, false);
        m.set_turn("t1", 4, Some(4));
        assert_eq!(m.status("t1"), Some("idle"));
        // Needing you or working beats seen.
        m.set_word("t1", Some("blocked".into()), None, false);
        assert_eq!(m.status("t1"), Some("blocked"));
        // No label: this screen's own rule.
        m.set_word("t1", Some("idle".into()), None, false);
        m.set_turn("t1", 5, None);
        assert_eq!(m.status("t1"), Some("done"));
    }

    #[test]
    fn focus_follows_panes_across_tabs_and_spaces() {
        let mut m = model_with_one();
        m.add_tab("p1", Tab::new("c2", "b", "x2", "t2"));
        assert_eq!(m.focused_pane().as_deref(), Some("x2"));
        m.add_space("p2", "web", "/w", Tab::new("c3", "c", "x3", "t3"));
        assert!(m.focus_pane("x1"));
        assert_eq!(m.active.as_deref(), Some("p1"));
        assert_eq!(m.focused_pane().as_deref(), Some("x1"));
        assert_eq!(m.active_tab().map(|c| addresses(c.shown())).unwrap_or_default(), ["t1"]);
    }
}
