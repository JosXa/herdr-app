use super::{AppWindow, remember_pane};
use gpui::{App, Context, NavigationDirection, Window};
use serde_json::json;

pub(super) use crate::mirror::FocusHistory;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn visits_are_recent_unique_bounded_and_skip_closed_panes() {
        let mut history = FocusHistory::default();
        for pane in ["a", "b", "c", "a"] { history.visit(pane); }
        assert_eq!(history.past, ["b", "c", "a"]);
        assert_eq!(history.destination(NavigationDirection::Back, Some("a"), |pane| pane != "c", |_| true, |_| true).as_deref(), Some("b"));
        history.visit("b");
        assert_eq!(history.destination(NavigationDirection::Forward, Some("b"), |_| true, |_| true, |_| true).as_deref(), Some("a"));
        assert_eq!(history.destination(NavigationDirection::Back, Some("a"), |_| true, |_| true, |_| true).as_deref(), Some("b"));
        history.visit("new");
        assert_eq!(history.destination(NavigationDirection::Forward, Some("new"), |_| true, |_| true, |_| true), None);
        for pane in 0..100 { history.visit(&pane.to_string()); }
        assert_eq!(history.past.len(), 64);
    }
}

impl FocusHistory {
    pub(super) fn visit(&mut self, pane: &str) -> bool {
        if self.past.last().is_some_and(|last| last == pane) {
            return false;
        }
        remember_pane(&mut self.past, pane);
        if self.past.len() > 64 {
            self.past.remove(0);
        }
        self.future.clear();
        true
    }

    fn destination(&mut self, direction: NavigationDirection, current: Option<&str>, live: impl Fn(&str) -> bool, loaded: impl Fn(&str) -> bool, wanted: impl Fn(&str) -> bool) -> Option<String> {
        self.past.retain(|pane| live(pane) || !loaded(pane));
        self.future.retain(|pane| live(pane) || !loaded(pane));
        match direction {
            NavigationDirection::Back => {
                let destination = self.past.iter().rev().find(|pane| Some(pane.as_str()) != current && live(pane) && wanted(pane))?.clone();
                self.past.retain(|pane| Some(pane.as_str()) != current);
                remember_pane(&mut self.past, &destination);
                if let Some(current) = current.filter(|pane| live(pane)) {
                    self.future.retain(|pane| pane != current);
                    self.future.insert(0, current.to_owned());
                }
                Some(destination)
            }
            NavigationDirection::Forward => {
                self.future.retain(|pane| Some(pane.as_str()) != current);
                let index = self.future.iter().position(|pane| live(pane))?;
                let destination = self.future.remove(index);
                remember_pane(&mut self.past, &destination);
                Some(destination)
            }
        }
    }
}

impl AppWindow {
    pub(super) fn keyboard_pane(&self, window: &Window, cx: &App) -> Option<String> {
        if !window.is_window_active() { return None; }
        self.terms.iter().find(|(pane, term)| self.model.tab_of(pane).is_some() && term.view.read(cx).owns_keyboard_focus(window, cx)).map(|(pane, _)| pane.clone())
    }

    pub(super) fn navigate_history(&mut self, direction: NavigationDirection, leave_space: bool, window: &mut Window, cx: &mut Context<Self>) {
        if self.overlays.iter().any(|overlay| overlay.kind.modal_keys()) { return; }
        let current = self.keyboard_pane(window, cx);
        let previous = self.focus_history.clone();
        let model = &self.model;
        let documents = &self.documents;
        let shown_space = leave_space.then(|| model.active_space().map(|space| space.id.clone())).flatten();
        let Some(pane) = self.focus_history.destination(direction, current.as_deref(), |pane| model.tab_of(pane).is_some(), |pane| documents.get(pane.split_once('/').map_or("", |(machine, _)| machine)).is_some_and(|slot| slot.document.is_some()), |pane| shown_space.is_none() || model.space_of(pane).map(|space| &space.id) != shown_space.as_ref()) else { return; };
        self.run("pane.focus", json!({"pane": pane}), window, cx);
        if self.keyboard_pane(window, cx).as_deref() != Some(&pane) {
            self.focus_history = previous;
        }
        self.save_view();
    }

    pub(super) fn return_from_closed_space(&mut self) {
        let Some(closed) = self.model.closed_active.take() else { return };
        let model = &self.model;
        let documents = &self.documents;
        let groups = &self.space_groups;
        let closed_group = groups.get(&closed);
        let live = |pane: &str| model.tab_of(pane).is_some();
        let loaded = |pane: &str| documents.get(pane.split_once('/').map_or("", |(machine, _)| machine)).is_some_and(|slot| slot.document.is_some());
        let same_group = |pane: &str| model.space_of(pane).map(|space| groups.get(&space.id)) == Some(closed_group);
        let pane = self.focus_history.destination(NavigationDirection::Back, None, live, loaded, same_group)
            .or_else(|| self.focus_history.destination(NavigationDirection::Back, None, live, loaded, |_| true));
        if let Some(pane) = pane {
            self.model.focus_pane(&pane);
        }
    }
}
