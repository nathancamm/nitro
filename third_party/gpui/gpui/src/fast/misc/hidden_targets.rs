use std::time::Duration;

use crate::{App, Task, Window};

const RELEASE_AFTER: Duration = Duration::from_secs(2);

pub(crate) fn release_while_hidden(window: &Window, cx: &App) -> Option<Task<()>> {
    if window.is_visible() {
        return None;
    }
    let handle = window.handle;
    let timer = cx.background_executor().timer(RELEASE_AFTER);
    Some(cx.spawn(async move |cx| {
        timer.await;
        handle
            .update(cx, |_, window, _| {
                window.platform_window.release_hidden_targets()
            })
            .ok();
    }))
}

#[cfg(test)]
mod tests {
    use super::RELEASE_AFTER;
    use crate::{self as gpui, Empty, TestAppContext, WindowVisibility};

    #[gpui::test]
    fn only_a_window_left_hidden_gives_its_targets_back(cx: &mut TestAppContext) {
        let window = cx.add_window(|_, _| Empty);
        let window = cx.test_window(window.into());
        window.simulate_visibility_change(WindowVisibility::Hidden);
        cx.executor().advance_clock(RELEASE_AFTER / 2);
        window.simulate_visibility_change(WindowVisibility::Visible);
        cx.executor().advance_clock(RELEASE_AFTER);
        cx.run_until_parked();
        assert_eq!(window.hidden_target_releases(), 0);

        window.simulate_visibility_change(WindowVisibility::Hidden);
        cx.executor().advance_clock(RELEASE_AFTER);
        cx.run_until_parked();
        assert_eq!(window.hidden_target_releases(), 1);
    }
}
