use ardia_state::TabId;
use ardia_state::model::TabPin;
use gpui::{Modifiers, MouseButton, TestAppContext};

use super::support::{Browser, SteppedClock, release, tab_selector, top_strip};

fn switches_before_release(browser: &Browser, cx: &mut TestAppContext, kind: &str, tab: &TabId) {
    assert_ne!(browser.active(), *tab);
    let at = browser.drawn(cx, tab_selector(kind, tab)).center();
    let mut visual = browser.visual(cx);
    visual.simulate_mouse_down(at, MouseButton::Left, Modifiers::none());
    visual.run_until_parked();
    assert_eq!(
        browser.active(),
        *tab,
        "{kind}: the press alone shows the tab"
    );
    release(&mut visual, at);
    assert_eq!(browser.active(), *tab, "{kind}: the release keeps it");
}

#[gpui::test]
fn a_plain_press_shows_a_row_and_a_tile_before_the_release(cx: &mut TestAppContext) {
    let browser = Browser::open(cx);
    let row = browser.new_tab(cx, "https://row.test/");
    let tile = browser.new_tab(cx, "https://tile.test/");
    let shown = browser.new_tab(cx, "https://shown.test/");
    browser.set_pin(cx, &tile, Some(TabPin::TILE));
    browser.activate_tab(cx, &shown);
    browser.redraw(cx);
    browser.settle_rows(cx);
    browser.settle_tiles(cx);
    switches_before_release(&browser, cx, "tab-row", &row);
    switches_before_release(&browser, cx, "tile", &tile);
}

#[gpui::test]
fn a_plain_press_shows_a_top_strip_tab_before_the_release(cx: &mut TestAppContext) {
    let browser = top_strip(cx);
    let _clock = SteppedClock::start();
    let first = browser.new_tab(cx, "https://first.test/");
    browser.new_tab(cx, "https://second.test/");
    browser.settle_strip(cx);
    switches_before_release(&browser, cx, "strip-tab", &first);
}
