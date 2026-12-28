use std::time::Duration;

use ardia_state::{Action, NewTab};
use gpui::TestAppContext;

use super::ambient_frames::{asked_from, step};
use super::support::{Browser, FRAME, SteppedClock};
use crate::host::UiHost as _;
use crate::ntp::power_up::PAGE_SECONDS;

const GLOW: &str = "ntp/power_up.rs";
const FRAMES: usize = 12;
const MARK_AT_REST: Duration = Duration::from_millis(2_500);

fn open_a_new_tab_page(browser: &Browser, cx: &mut TestAppContext) {
    browser.host.dispatch(Action::NewTab {
        window: browser.window.clone(),
        tab: NewTab {
            url: None,
            ..NewTab::default()
        },
    });
    cx.run_until_parked();
    browser.drawn(cx, "ntp-mark");
}

fn frames_the_glow_asked_for(browser: &Browser, cx: &mut TestAppContext) -> usize {
    gpui::take_frame_request_sites();
    (0..FRAMES)
        .filter(|_| {
            step(browser, cx, FRAME);
            asked_from(GLOW)
        })
        .count()
}

#[gpui::test]
fn the_new_tab_glow_moves_without_redrawing_the_browser_window(cx: &mut TestAppContext) {
    let _clock = SteppedClock::start();
    let browser = Browser::open(cx);
    browser.host.paint_glow();
    open_a_new_tab_page(&browser, cx);
    step(&browser, cx, MARK_AT_REST);
    for _ in 0..FRAMES {
        step(&browser, cx, FRAME);
    }
    let roots = browser.view(cx, |view| view.root_renders());
    let panes = browser.update(cx, |view, _, cx| view.pane_render_counts(cx));
    let painted = browser.host.painted_glow().len();
    let asked = frames_the_glow_asked_for(&browser, cx);
    assert!(asked >= FRAMES - 1, "the glow keeps moving: {asked}");
    assert_eq!(
        browser.view(cx, |view| view.root_renders()) - roots,
        0,
        "a glow frame splices the browser window around it instead of rendering it"
    );
    assert_eq!(
        browser.update(cx, |view, _, cx| view.pane_render_counts(cx)),
        panes,
        "a glow frame leaves the sidebar, card and strip panes cached"
    );
    let images = browser.host.painted_glow();
    assert!(images.len() >= painted + FRAMES - 1);
    let (shown, replaced) = images.split_last().expect("a painted frame");
    browser.update(cx, |_, window, _| {
        assert!(window.has_image_atlas_entry(shown), "the newest is shown");
        assert!(
            !replaced
                .iter()
                .any(|image| window.has_image_atlas_entry(image)),
            "each frame lets go of the one before it"
        );
    });
    step(&browser, cx, Duration::from_secs_f32(PAGE_SECONDS));
    step(&browser, cx, FRAME);
    assert_eq!(frames_the_glow_asked_for(&browser, cx), 0, "it ends");
}

#[gpui::test]
fn reduced_motion_opens_a_new_tab_without_its_glow(cx: &mut TestAppContext) {
    let _clock = SteppedClock::start();
    let browser = Browser::open(cx);
    cx.update(|cx| cx.set_reduce_motion(true));
    browser.redraw(cx);
    open_a_new_tab_page(&browser, cx);
    assert_eq!(frames_the_glow_asked_for(&browser, cx), 0);
    let mut visual = browser.visual(cx);
    assert!(
        !visual.window_deep_color(),
        "with no glow to show the window stays eight-bit"
    );
}
