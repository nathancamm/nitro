use std::cell::RefCell;
use std::collections::HashSet;

use ardia_state::ProfileId;

use super::{CommandPanel, IndexCache};

thread_local! {
    static PARKED: RefCell<Vec<IndexCache>> = const { RefCell::new(Vec::new()) };
}

fn is_for(cache: &IndexCache, profile: &ProfileId, data_store: &str) -> bool {
    cache.key.profile == *profile && cache.key.data_store == data_store
}

fn park(cache: IndexCache) -> Option<IndexCache> {
    PARKED.with_borrow_mut(|parked| {
        let same = parked
            .iter()
            .position(|kept| is_for(kept, &cache.key.profile, &cache.key.data_store));
        let replaced = same.map(|at| parked.swap_remove(at));
        parked.push(cache);
        replaced
    })
}

pub(super) fn take(profile: &ProfileId, data_store: &str) -> Option<IndexCache> {
    PARKED.with_borrow_mut(|parked| {
        let at = parked
            .iter()
            .position(|kept| is_for(kept, profile, data_store))?;
        Some(parked.swap_remove(at))
    })
}

pub(crate) fn trim(active_profiles: &HashSet<ProfileId>) -> usize {
    PARKED.with_borrow_mut(|parked| {
        let before = parked.len();
        parked.retain(|kept| active_profiles.contains(&kept.key.profile));
        before - parked.len()
    })
}

pub(super) fn drop_later(cache: IndexCache, cx: &gpui::App) {
    cx.background_executor()
        .spawn_with_priority(gpui::Priority::Low, async move { drop(cache) })
        .detach();
}

impl CommandPanel {
    pub(super) fn park_index(&mut self, cx: &gpui::App) {
        let Some(cache) = self.index.take_if(|cache| cache.data.get().is_some()) else {
            return;
        };
        self.session.invalidate();
        if let Some(replaced) = park(cache) {
            drop_later(replaced, cx);
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use ardia_state::Action;
    use ardia_state::windows::WindowKind;
    use gpui::TestAppContext;

    use super::*;
    use crate::tests::support::Browser;

    type Built = *const std::sync::OnceLock<super::super::IndexedState>;

    fn built(browser: &Browser, cx: &mut TestAppContext) -> Option<Built> {
        browser.view(cx, |view| {
            let cache = view.panel.index.as_ref()?;
            cache.data.get()?;
            Some(Arc::as_ptr(&cache.data))
        })
    }

    fn two_windows(cx: &mut TestAppContext) -> [Browser; 2] {
        let first = Browser::open(cx);
        let other = first
            .host
            .open_window(WindowKind::Main, Some("https://second.test/"))
            .expect("a second window");
        let second = Browser::show(cx, Arc::clone(&first.host), other);
        [first, second]
    }

    fn focus(windows: &[Browser; 2], front: usize, cx: &mut TestAppContext) {
        let window = windows[front].window.clone();
        windows[front].act(cx, Action::FocusWindow { window });
        cx.run_until_parked();
    }

    #[gpui::test]
    fn windows_on_one_profile_hand_one_index_between_them(cx: &mut TestAppContext) {
        let windows = two_windows(cx);
        for front in [0, 1, 0, 1, 0] {
            focus(&windows, front, cx);
        }
        assert!(built(&windows[0], cx).is_some());
        assert_eq!(built(&windows[1], cx), None);

        windows[0].act(
            cx,
            Action::RecordVisit {
                profile: windows[0].profile(),
                url: "https://fresh.test/".into(),
                title: "Fresh".into(),
                favicon: None,
            },
        );
        focus(&windows, 1, cx);
        let index = built(&windows[1], cx).expect("the front window has its index");
        focus(&windows, 0, cx);
        assert_eq!(built(&windows[0], cx), Some(index));
        focus(&windows, 1, cx);
        assert_eq!(built(&windows[0], cx), None);
        assert_eq!(built(&windows[1], cx), Some(index));
        focus(&windows, 0, cx);
        assert_eq!(built(&windows[0], cx), Some(index));
        windows[0].view(cx, |view| {
            let data = view.panel.index.as_ref().unwrap().data.get().unwrap();
            assert!(data.index.has_host("fresh.test"));
        });
    }

    #[gpui::test]
    fn an_index_no_open_window_can_use_is_let_go(cx: &mut TestAppContext) {
        let browser = Browser::open(cx);
        browser.update(cx, |view, _, cx| view.warm_active_index(false, cx));
        cx.run_until_parked();
        assert!(built(&browser, cx).is_some());
        browser.update(cx, |view, _, cx| view.panel.park_index(cx));
        assert_eq!(built(&browser, cx), None);
        assert_eq!(trim(&HashSet::from([browser.profile()])), 0);
        assert_eq!(trim(&HashSet::new()), 1);
    }
}
