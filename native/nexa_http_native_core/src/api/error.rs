use serde::Serialize;
use std::collections::HashMap;

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "snake_case")]
pub struct NativeError {
    pub code: &'static str,
    pub message: String,
    pub is_timeout: bool,
    pub uri: Option<String>,
    pub details: Option<Box<HashMap<String, String>>>,
}

impl NativeError {
    pub(crate) fn new(code: &'static str, message: impl Into<String>) -> Self {
        Self {
            code,
            message: message.into(),
            is_timeout: false,
            uri: None,
            details: None,
        }
    }

    pub(crate) fn with_uri(mut self, uri: impl Into<String>) -> Self {
        self.uri = Some(uri.into());
        self
    }

    pub(crate) fn with_timeout(mut self) -> Self {
        self.is_timeout = true;
        self
    }

    pub(crate) fn with_details(mut self, details: HashMap<String, String>) -> Self {
        self.details = Some(Box::new(details));
        self
    }
}
