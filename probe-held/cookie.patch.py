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
                let site = "https://suggest.probe.example";
                let list: Vec<_> = ["lax", "strict", "none"]
                    .iter()
                    .map(|same| serde_json::json!({ "domain": "suggest.probe.example", "sourceScheme": "secure", "name": format!("sid_{same}"), "value": "secret", "path": "/", "secure": true, "httpOnly": true, "sameSite": same }))
                    .collect();
                let put = ardia_engine::Services::new(engine.as_ref(), &dir).call_secret("ac_cookies_import", serde_json::json!({ "cookies": list, "replaceOlder": false })).await;
                let asks = [("told", Some(true)), ("told-not", Some(false)), ("not-told", None)];
                let mut text = format!("cookies set: {put:?}\\n");
                for (at, (name, cookies)) in asks.iter().enumerate() {
                    let mut args = serde_json::json!({ "url": format!("{site}/{name}?q=weather"), "id": 9000 + at });
                    if let Some(cookies) = cookies {
                        args["cookies"] = serde_json::json!(cookies);
                    }
                    let args = args.to_string();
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
