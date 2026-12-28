use std::time::Duration;

use ardia_state::TabId;
use ardia_state::actions::PageUpdate;
use gpui::{AnyWindowHandle, AppContext as _, TestAppContext};

use super::ambient_frames::{Hosted, look, step};
use super::support::{Browser, FRAME, SteppedClock};

const SETTLE_FRAMES: usize = 30;
const TWENTY_A_SECOND: Duration = Duration::from_millis(50);

fn open_with_a_tab(cx: &mut TestAppContext) -> (Browser, TabId) {
    let browser = Browser::open(cx);
    let tab = browser.new_tab(cx, "https://slow.test/page");
    settle(&browser, cx);
    (browser, tab)
}

fn settle(browser: &Browser, cx: &mut TestAppContext) {
    for _ in 0..SETTLE_FRAMES {
        step(browser, cx, FRAME);
    }
}

fn start_loading(browser: &Browser, cx: &mut TestAppContext, tab: &TabId) {
    browser.update_page(
        cx,
        tab,
        PageUpdate {
            loading: Some(true),
            progress: Some(0.3),
            ..PageUpdate::default()
        },
    );
    settle(browser, cx);
}

fn interval(window: AnyWindowHandle, cx: &mut TestAppContext) -> Option<Duration> {
    cx.update_window(window, |_, window, _| {
        window.pending_frame_demand().scene_animation_interval
    })
    .expect("the window is open")
}

#[gpui::test]
fn a_tab_loading_behind_turns_its_spinner_at_twenty_frames_a_second(cx: &mut TestAppContext) {
    let _clock = SteppedClock::start();
    let (browser, tab) = open_with_a_tab(cx);
    let front = browser.new_tab(cx, "https://done.test/");
    browser.activate_tab(cx, &front);
    settle(&browser, cx);
    assert_eq!(interval(browser.handle.into(), cx), None);
    start_loading(&browser, cx, &tab);
    assert_eq!(
        interval(browser.handle.into(), cx),
        Some(TWENTY_A_SECOND),
        "the row's spinner is all that moves"
    );
}

#[gpui::test]
fn a_tab_loading_in_front_breathes_its_stop_button_at_twenty_frames_a_second(
    cx: &mut TestAppContext,
) {
    let _clock = SteppedClock::start();
    let (browser, tab) = open_with_a_tab(cx);
    browser.activate_tab(cx, &tab);
    start_loading(&browser, cx, &tab);
    browser.drawn(cx, "nav-stop-glyph");
    assert_eq!(
        interval(browser.handle.into(), cx),
        Some(TWENTY_A_SECOND),
        "the fastest glyph in a window paces them all, so neither may be uncapped"
    );
}

#[gpui::test]
fn reduced_motion_keeps_the_spinner_and_the_stop_button_still(cx: &mut TestAppContext) {
    let _clock = SteppedClock::start();
    let (browser, tab) = open_with_a_tab(cx);
    cx.update(|cx| cx.set_reduce_motion(true));
    browser.activate_tab(cx, &tab);
    start_loading(&browser, cx, &tab);
    browser.drawn(cx, "nav-stop-glyph");
    assert_eq!(interval(browser.handle.into(), cx), None);
}

#[gpui::test]
fn a_loading_live_folder_turns_its_glyph_at_twenty_frames_a_second(cx: &mut TestAppContext) {
    use crate::icon_picker::symbols::SymbolWeight;
    use crate::primitives::icons::Icon;
    use crate::sidebar::live_folders::glyphs::{refresh_spinner, sf};
    let hosted = Hosted::open(cx, |_, _| {
        refresh_spinner(
            sf("arrow.triangle.2.circlepath", Icon::Sync),
            SymbolWeight::Regular,
            look().p.text_secondary,
        )
    });
    hosted.step(cx, false);
    assert_eq!(interval(hosted.window(), cx), Some(TWENTY_A_SECOND));
}
