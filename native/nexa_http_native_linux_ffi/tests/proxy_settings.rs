use nexa_http_native_core::platform::{ProxyConfigSource, RefreshMode};
use nexa_http_native_linux_ffi::{LinuxProxySource, current_proxy_settings_for_test};
use std::collections::BTreeMap;

#[test]
fn linux_proxy_source_reads_standard_env_vars_and_bypass_rules() {
    let mut env_map = BTreeMap::new();
    env_map.insert("HTTP_PROXY".to_string(), "127.0.0.1:8080".to_string());
    env_map.insert(
        "https_proxy".to_string(),
        "https://proxy.local:8443".to_string(),
    );
    env_map.insert(
        "ALL_PROXY".to_string(),
        "socks5://127.0.0.1:1080".to_string(),
    );
    env_map.insert(
        "NO_PROXY".to_string(),
        "localhost, 127.0.0.1, .internal.local".to_string(),
    );

    let settings = current_proxy_settings_for_test(&env_map);

    assert_eq!(settings.http.as_deref(), Some("http://127.0.0.1:8080/"));
    assert_eq!(settings.https.as_deref(), Some("https://proxy.local:8443/"));
    assert_eq!(settings.all.as_deref(), Some("socks5://127.0.0.1:1080"));
    assert_eq!(
        settings.bypass,
        vec![
            ".internal.local".to_string(),
            "127.0.0.1".to_string(),
            "localhost".to_string(),
        ],
    );
}

#[test]
fn linux_proxy_source_uses_construction_boundary_refresh_mode() {
    let source = LinuxProxySource::new();
    assert_eq!(source.refresh_mode(), RefreshMode::ConstructionBoundary);
}
