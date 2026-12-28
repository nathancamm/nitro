use super::*;

const LOADING: [&str; 8] = [
    "OptimisticDnsForTcp:use_stale_connectors/true",
    "EnableIntermediateDnsResults",
    "AdjustIPv6FallbackTime:fallback_time/100ms",
    "IPv6FallbackBasedOnRTT:IPv6FallbackRTTMultiplier/1.1/IPv6FallbackMin/50ms/IPv6FallbackMax/1500ms",
    "BackForwardCacheCCNSIgnoreUnchangedCookies",
    "AsyncBeforeUnload:AsyncBeforeUnloadTimeout/500ms",
    "InitialDelayForBrokenAlternativeService:InitialDelayForBrokenAlternativeServiceParam/10s",
    "MaxDelayForBrokenAlternativeService:MaxDelayForBrokenAlternativeServiceParam/30m",
];

#[test]
fn a_users_switch_turns_off_one_loading_feature_and_the_others_keep_their_settings() {
    for off in LOADING {
        let mut options = LaunchOptions::new("/tmp/x");
        options.extra_switches = strings(&[&format!("--disable-features={}", feature_name(off))]);
        let args = options.to_args();
        for feature in LOADING {
            assert_eq!(
                enabled_features(&args).contains(&feature.to_owned()),
                feature != off,
                "{feature}: {args:?}"
            );
        }
        assert!(disabled_features(&args).contains(&feature_name(off).to_owned()));
    }
}

#[test]
fn a_users_own_setting_for_a_loading_feature_replaces_ours() {
    let mut options = LaunchOptions::new("/tmp/x");
    let theirs = "AsyncBeforeUnload:AsyncBeforeUnloadTimeout/50ms".to_owned();
    options.extra_switches = strings(&[&format!("--enable-features={theirs}")]);
    let enabled = enabled_features(&options.to_args());
    let settings: Vec<_> = enabled
        .iter()
        .filter(|entry| feature_name(entry) == "AsyncBeforeUnload")
        .collect();
    assert_eq!(settings, [&theirs]);
}
