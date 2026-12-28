use gpui::accesskit::{Action as A11yAction, NodeId};
use gpui::{AnyWindowHandle, TestAppContext, WindowHandle};

use super::a11y_scenes_onboarding::{onboarding_window, show_question};
use super::support::{AnyWindow, OpenWindow};
use crate::host::OnboardingSystemChoice;
use crate::mock::{HostCall, MockUiHost};
use crate::onboarding::OnboardingWindowView;
use crate::onboarding::flow::QuestionId;

const SWITCH: &str = "as default browser";
const TRIAL: &str = "as default for seven days";

fn option(cx: &mut TestAppContext, window: AnyWindowHandle, label: &str) -> NodeId {
    window.with_view(cx, |_, window, _| window.activate_a11y_for_tests());
    cx.run_until_parked();
    window.with_view(cx, |_, _, cx| cx.refresh_windows());
    cx.run_until_parked();
    let tree = window
        .with_view(cx, |_, window, _| window.a11y_tree_for_tests())
        .expect("an accessibility tree");
    tree.nodes
        .iter()
        .find(|(_, node)| node.label().is_some_and(|shown| shown.contains(label)))
        .map(|(id, _)| *id)
        .unwrap_or_else(|| panic!("an option that says {label:?}"))
}

fn press(cx: &mut TestAppContext, handle: WindowHandle<OnboardingWindowView>, label: &str) {
    let window: AnyWindowHandle = handle.into();
    let node = option(cx, window, label);
    window.with_view(cx, |_, window, cx| {
        window.perform_a11y_action_for_tests(node, A11yAction::Click, cx)
    });
    cx.run_until_parked();
}

fn asked_of_the_system(
    cx: &mut TestAppContext,
    host: &MockUiHost,
    handle: WindowHandle<OnboardingWindowView>,
) -> (bool, bool) {
    host.take_calls();
    handle.with_view(cx, |view, _, _| view.apply_system());
    host.take_calls()
        .into_iter()
        .find_map(|call| match call {
            HostCall::OnboardingSystem(OnboardingSystemChoice {
                set_default, trial, ..
            }) => Some((set_default, trial)),
            _ => None,
        })
        .expect("setup applies the system choices")
}

#[gpui::test]
fn setup_leaves_the_default_browser_alone_unless_asked(cx: &mut TestAppContext) {
    let (host, handle) = onboarding_window(cx);
    show_question(cx, handle, QuestionId::Default);
    assert_eq!(asked_of_the_system(cx, &host, handle), (false, false));

    press(cx, handle, SWITCH);
    assert_eq!(asked_of_the_system(cx, &host, handle), (true, false));
}

#[gpui::test]
fn turning_the_default_browser_switch_back_off_asks_for_nothing(cx: &mut TestAppContext) {
    let (host, handle) = onboarding_window(cx);
    show_question(cx, handle, QuestionId::Default);
    press(cx, handle, SWITCH);
    press(cx, handle, SWITCH);
    assert_eq!(asked_of_the_system(cx, &host, handle), (false, false));

    press(cx, handle, TRIAL);
    assert_eq!(asked_of_the_system(cx, &host, handle), (true, true));
}
