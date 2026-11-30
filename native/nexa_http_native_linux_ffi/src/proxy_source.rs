use nexa_http_native_core::platform::{
    ProxyConfigSource, ProxySettings, RefreshMode, canonicalize_bypass_rules, clean_proxy_value,
    normalize_proxy_url, split_bypass_rules,
};
use std::collections::BTreeMap;
use std::env;

#[derive(Clone, Debug, Default)]
pub struct LinuxProxySource;

impl LinuxProxySource {
    pub fn new() -> Self {
        Self
    }
}

impl ProxyConfigSource for LinuxProxySource {
    fn load_current(&self) -> ProxySettings {
        let env_map = env::vars().collect::<BTreeMap<_, _>>();
        proxy_settings_from_env_map(&env_map)
    }

    fn refresh_mode(&self) -> RefreshMode {
        RefreshMode::ConstructionBoundary
    }
}

pub fn current_proxy_settings_for_test(env_map: &BTreeMap<String, String>) -> ProxySettings {
    proxy_settings_from_env_map(env_map)
}

fn proxy_settings_from_env_map(env_map: &BTreeMap<String, String>) -> ProxySettings {
    let mut settings = ProxySettings {
        http: lookup(env_map, "HTTP_PROXY", "http_proxy")
            .and_then(|value| normalize_proxy_url(&value, "http")),
        https: lookup(env_map, "HTTPS_PROXY", "https_proxy")
            .and_then(|value| normalize_proxy_url(&value, "http")),
        all: lookup(env_map, "ALL_PROXY", "all_proxy")
            .or_else(|| lookup(env_map, "SOCKS_PROXY", "socks_proxy"))
            .and_then(|value| normalize_proxy_url(&value, "http")),
        bypass: lookup(env_map, "NO_PROXY", "no_proxy")
            .map(|value| split_bypass_rules(&value))
            .unwrap_or_default(),
    };
    settings.bypass = canonicalize_bypass_rules(settings.bypass);
    settings
}

fn lookup(env_map: &BTreeMap<String, String>, primary: &str, secondary: &str) -> Option<String> {
    env_map
        .get(primary)
        .or_else(|| env_map.get(secondary))
        .and_then(|value| clean_proxy_value(value))
}
