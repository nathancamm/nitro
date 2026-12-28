use std::sync::Arc;
use std::time::Duration;

use ardia_engine::{BrowserEngine, EngineTabId};
use ardia_state::{BrowserState, TabId};
use ardia_ui::host_data::HostTopics;
use serde_json::{Value, json};

use super::{
    PICTURE_QUALITY, PICTURE_SCALE, PictureFit, capture_params, may_picture, picture_bytes,
};
use crate::control_ops::tab_engine::{EngineTab, engine_tab};
use crate::coordinator::AppCoordinator;

const CAPTURE_DEADLINE: Duration = Duration::from_secs(2);
const SMALL_PICTURE_SERVICE: &str = "ac_cli_screenshot";
const SMALL_PICTURE_EDGE: u32 = 640;

fn only_tab_in_window(state: &BrowserState, tab: &TabId) -> bool {
    state
        .tab(tab.as_str())
        .and_then(|listed| state.window(listed.window_id.as_str()))
        .is_some_and(|window| matches!(window.tab_ids.as_slice(), [only] if only == tab))
}

fn small_picture_args(chrome_tab: i32) -> Value {
    json!({
        "tab": chrome_tab,
        "format": "jpeg",
        "quality": PICTURE_QUALITY,
        "maxEdge": SMALL_PICTURE_EDGE,
        "freshFrame": false,
    })
}

async fn capture_small(engine: &dyn BrowserEngine, target: &EngineTab) -> Option<Vec<u8>> {
    let args = small_picture_args(target.chrome_tab).to_string();
    let reply = engine.call_service(SMALL_PICTURE_SERVICE, &target.profile, &args);
    match reply.await {
        Ok(answer) => picture_bytes(&answer),
        Err(problem) => {
            log::debug!("the tab's small switcher picture wasn't taken: {problem}");
            None
        }
    }
}

async fn capture(engine: Arc<dyn BrowserEngine>, tab: EngineTabId) -> Option<Vec<u8>> {
    let reply = engine
        .devtools_call(
            tab,
            "Page.captureScreenshot",
            Some(capture_params()),
            CAPTURE_DEADLINE,
        )
        .await;
    match reply {
        Ok(answer) => picture_bytes(&answer),
        Err(problem) => {
            log::debug!("the tab's switcher picture wasn't taken: {problem}");
            None
        }
    }
}

impl AppCoordinator {
    pub(crate) fn remember_picture(&self, tab: &TabId) {
        let state = self.store.snapshot();
        if !may_picture(&state, tab) {
            return;
        }
        if crate::webkit::page::has(tab) {
            let ask = self.bridge.lock().tab_pictures.ask(tab);
            let me = self.weak();
            let taken = tab.clone();
            crate::webkit::page::picture(
                tab,
                PICTURE_SCALE,
                Box::new(move |bytes| {
                    let Some(bytes) = bytes else {
                        return;
                    };
                    if let Some(me) = me.upgrade() {
                        me.switcher_picture_bytes_taken(taken, ask, bytes, PictureFit::Cap);
                    }
                }),
            );
            return;
        }
        let Some((engine, live)) = self.engine().zip(self.engine_tab(tab)) else {
            return;
        };
        let target = engine_tab(self, tab);
        let ask = self.bridge.lock().tab_pictures.ask(tab);
        let me = self.weak();
        let tab = tab.clone();
        self.spawn(async move {
            let small = match &target {
                Some(target) => capture_small(engine.as_ref(), target).await,
                None => None,
            };
            let (bytes, fit) = match small {
                Some(bytes) => (bytes, PictureFit::Cap),
                None => match capture(engine, live).await {
                    Some(bytes) => (bytes, PictureFit::Shrink),
                    None => return,
                },
            };
            if let Some(me) = me.upgrade() {
                me.switcher_picture_bytes_taken(tab, ask, bytes, fit);
            }
        });
    }

    pub(crate) fn settle_picture(&self, tab: &TabId) {
        if !crate::webkit::page::has(tab)
            && only_tab_in_window(&self.store.snapshot(), tab)
            && self.bridge.lock().tab_pictures.defer_refresh(tab)
        {
            return;
        }
        self.remember_picture(tab);
    }

    pub(super) fn refresh_deferred_picture(&self, tab: &TabId) {
        let awake = self
            .store
            .snapshot()
            .tab(tab.as_str())
            .is_some_and(|listed| listed.page.has_page());
        if awake {
            self.remember_picture(tab);
        }
    }

    fn switcher_picture_bytes_taken(&self, tab: TabId, ask: u64, bytes: Vec<u8>, fit: PictureFit) {
        let state = self.store.snapshot();
        {
            let mut bridge = self.bridge.lock();
            bridge.tab_pictures.forget_closed(&state);
            if !may_picture(&state, &tab) || !bridge.tab_pictures.is_latest_ask(&tab, ask) {
                return;
            }
            bridge.tab_pictures.keep_fitted_bytes(tab, bytes, fit);
        }
        self.signal.emit(HostTopics::PICTURES);
    }
}

#[cfg(test)]
mod tests {
    use base64::Engine as _;

    use super::*;
    use crate::tab_lifecycle::tests::World;

    fn answers(bytes: &[u8]) -> Value {
        json!({ "data": base64::engine::general_purpose::STANDARD.encode(bytes) })
    }

    fn full_size_captures(world: &World) -> usize {
        let calls = world.engine.calls();
        let full = |call: &&ardia_engine::mock::MockCall| matches!(call, ardia_engine::mock::MockCall::DevTools(_, method, _) if method == "Page.captureScreenshot");
        calls.iter().filter(full).count()
    }

    fn kept(world: &World, tab: &TabId) -> Option<(Vec<u8>, PictureFit)> {
        let (_, job) = world.app.bridge.lock().tab_pictures.wanted(tab);
        job.map(|job| (job.bytes.to_vec(), job.fit))
    }

    #[test]
    fn a_switcher_picture_is_made_small_by_the_engine() {
        let world = World::new(0);
        let tab = world.front.clone();
        let chrome_tab = world
            .engine
            .tab_info(world.engine_tab(&tab))
            .expect("tab info")
            .tab_id;
        world
            .engine
            .set_service_handler(SMALL_PICTURE_SERVICE, move |_, args| {
                assert_eq!(args["tab"], chrome_tab);
                assert_eq!(args["maxEdge"], SMALL_PICTURE_EDGE);
                assert_eq!(args["freshFrame"], false);
                Ok(answers(b"small"))
            });
        world.app.remember_picture(&tab);
        world.pump();
        assert_eq!(
            kept(&world, &tab),
            Some((b"small".to_vec(), PictureFit::Cap))
        );
        assert_eq!(full_size_captures(&world), 0);
    }

    #[test]
    fn a_page_the_small_picture_refuses_is_still_pictured() {
        let world = World::new(0);
        let tab = world.front.clone();
        world
            .engine
            .set_service_handler(SMALL_PICTURE_SERVICE, |_, _| {
                Err(ardia_engine::EngineError::failed("not inspectable"))
            });
        world
            .engine
            .set_devtools_handler("Page.captureScreenshot", |_, _| Ok(answers(b"full")));
        world.app.remember_picture(&tab);
        world.pump();
        assert_eq!(
            kept(&world, &tab),
            Some((b"full".to_vec(), PictureFit::Shrink))
        );
        assert_eq!(full_size_captures(&world), 1);
    }
}
