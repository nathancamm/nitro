import re
p='crates/ardia-app/src/reconcile.rs'; s=open(p).read()
a='    fn sync_profile_scripts(&self, profile: &ProfileId) {\n'; assert s.count(a)==1
s=s.replace(a,a+'        self.probe_suggestions(profile);\n')
a='    fn sync_profile_scripts(&self, profile: &ProfileId) {\n'
s=s.replace(a,'''    fn probe_suggestions(&self, profile: &ProfileId) {
        static ONCE: std::sync::Once = std::sync::Once::new();
        let Some(out) = std::env::var_os("ARDIA_SUGGEST_PROBE") else {
            return;
        };
        let (Some(engine), Some(dir)) = (self.engine(), self.service_profile_dir(profile)) else {
            return;
        };
        ONCE.call_once(|| {
            self.spawn(async move {
                let mut asks: Vec<(String, String)> = ardia_state::omnibox::built_in_engines()
                    .iter()
                    .filter_map(|e| Some((e.id.clone(), e.suggest_request("weather")?.into_url())))
                    .collect();
                asks.push(("REDIRECT".into(), "https://www.wikipedia.com/".into()));
                asks.push(("HTTP".into(), "http://www.google.com/complete/search?client=chrome&q=weather".into()));
                let mut text = String::new();
                for (at, (name, url)) in asks.iter().enumerate() {
                    let args = serde_json::json!({ "url": url, "id": 9000 + at }).to_string();
                    let line = match engine.call_service("ac_search_suggest", &dir, &args).await {
                        Ok(reply) => {
                            let body = reply["body"].as_str().unwrap_or_default();
                            let rows = serde_json::from_str::<serde_json::Value>(body.trim_start_matches(")]}'"))
                                .ok()
                                .and_then(|v| v.get(1).and_then(|l| l.as_array().map(Vec::len)));
                            format!("{name}: status {} netError {} bytes {} rows {rows:?}", reply["status"], reply["netError"], body.len())
                        }
                        Err(problem) => format!("{name}: refused: {problem}"),
                    };
                    text.push_str(&line);
                    text.push('\\n');
                    let _ = std::fs::write(&out, &text);
                }
                text.push_str("DONE\\n");
                let _ = std::fs::write(&out, &text);
            });
        });
    }

'''+a); open(p,'w').write(s)
