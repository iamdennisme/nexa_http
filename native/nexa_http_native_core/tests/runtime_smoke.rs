use nexa_http_native_core::api::ffi::{
    NexaHttpBinaryResult, NexaHttpClientConfigArgs, NexaHttpHeaderEntry, NexaHttpRequestArgs,
};
use nexa_http_native_core::platform::{PlatformRuntimeState, PlatformRuntimeView, ProxySettings};
use nexa_http_native_core::runtime::NexaHttpRuntime;
use std::collections::HashMap;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::sync::Arc;
use std::sync::LazyLock;
use std::sync::Mutex;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::sync::mpsc::{self, Sender};
use std::time::Duration;

fn httpbin_base_url() -> String {
    std::env::var("NEXA_HTTP_TEST_BASE_URL")
        .ok()
        .map(|value| value.trim().trim_end_matches('/').to_string())
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| "https://httpbin.org".to_string())
}

fn free_result<P: PlatformRuntimeState>(value: *mut NexaHttpBinaryResult) {
    unsafe {
        NexaHttpRuntime::<P>::binary_result_free(value);
    }
}

#[derive(Clone, Default)]
struct TestCapabilities;

impl PlatformRuntimeState for TestCapabilities {
    fn proxy_generation(&self) -> u64 {
        0
    }

    fn current_platform_state(&self) -> PlatformRuntimeView {
        PlatformRuntimeView::with_proxy_settings(0, ProxySettings::default())
    }
}

#[derive(Clone)]
struct CountingCapabilities {
    proxy_settings_calls: Arc<AtomicUsize>,
    generation: Arc<AtomicU64>,
}

impl PlatformRuntimeState for CountingCapabilities {
    fn proxy_generation(&self) -> u64 {
        self.generation.load(Ordering::Relaxed)
    }

    fn current_platform_state(&self) -> PlatformRuntimeView {
        self.proxy_settings_calls.fetch_add(1, Ordering::Relaxed);
        PlatformRuntimeView::with_proxy_settings(
            self.generation.load(Ordering::Relaxed),
            ProxySettings::default(),
        )
    }
}

struct TestRequestArgs {
    _method: CString,
    _url: CString,
    _header_names: Vec<CString>,
    _header_values: Vec<CString>,
    _headers: Vec<NexaHttpHeaderEntry>,
    _body: Vec<u8>,
    args: NexaHttpRequestArgs,
}

impl TestRequestArgs {
    fn new(method: &str, url: &str, timeout_ms: u64) -> Self {
        Self::full(method, url, &[], &[], Some(timeout_ms))
    }

    fn full(
        method: &str,
        url: &str,
        headers: &[(&str, &str)],
        body: &[u8],
        timeout_ms: Option<u64>,
    ) -> Self {
        let method = CString::new(method).expect("request method");
        let url = CString::new(url).expect("request url");
        let header_names = headers
            .iter()
            .map(|(name, _)| CString::new(*name).expect("header name"))
            .collect::<Vec<_>>();
        let header_values = headers
            .iter()
            .map(|(_, value)| CString::new(*value).expect("header value"))
            .collect::<Vec<_>>();
        let header_entries = header_names
            .iter()
            .zip(header_values.iter())
            .map(|(name, value)| NexaHttpHeaderEntry {
                name_ptr: name.as_ptr(),
                name_len: name.as_bytes().len(),
                value_ptr: value.as_ptr(),
                value_len: value.as_bytes().len(),
            })
            .collect::<Vec<_>>();
        let mut owned_body = body.to_vec();
        let body_ptr = if owned_body.is_empty() {
            std::ptr::null_mut()
        } else {
            owned_body.as_mut_ptr()
        };
        let body_len = owned_body.len();
        let args = NexaHttpRequestArgs {
            method_ptr: method.as_ptr() as *const c_char,
            method_len: method.as_bytes().len(),
            url_ptr: url.as_ptr() as *const c_char,
            url_len: url.as_bytes().len(),
            headers_ptr: if header_entries.is_empty() {
                std::ptr::null()
            } else {
                header_entries.as_ptr()
            },
            headers_len: header_entries.len(),
            body_ptr,
            body_len,
            body_owned: 0,
            timeout_ms: timeout_ms.unwrap_or(0),
            has_timeout: u8::from(timeout_ms.is_some()),
        };
        Self {
            _method: method,
            _url: url,
            _header_names: header_names,
            _header_values: header_values,
            _headers: header_entries,
            _body: owned_body,
            args,
        }
    }

    fn as_args(&self) -> *const NexaHttpRequestArgs {
        &self.args
    }
}

struct TestClientConfigArgs {
    _user_agent: Option<CString>,
    args: NexaHttpClientConfigArgs,
}

impl TestClientConfigArgs {
    fn new() -> Self {
        Self::with_options(None, None)
    }

    fn with_options(user_agent: Option<&str>, timeout_ms: Option<u64>) -> Self {
        let user_agent = user_agent.map(|value| CString::new(value).expect("user agent"));
        let user_agent_ptr = user_agent
            .as_ref()
            .map_or(std::ptr::null(), |value| value.as_ptr());
        let user_agent_len = user_agent
            .as_ref()
            .map_or(0, |value| value.as_bytes().len());
        Self {
            _user_agent: user_agent,
            args: NexaHttpClientConfigArgs {
                user_agent_ptr,
                user_agent_len,
                timeout_ms: timeout_ms.unwrap_or(0),
                has_timeout: u8::from(timeout_ms.is_some()),
            },
        }
    }

    fn as_args(&self) -> *const NexaHttpClientConfigArgs {
        &self.args
    }
}

struct CapturedResponse {
    is_success: bool,
    status_code: u16,
    headers: HashMap<String, Vec<String>>,
    final_url: Option<String>,
    body: Vec<u8>,
    error_json: Option<String>,
}

impl CapturedResponse {
    fn body_text(&self) -> String {
        String::from_utf8_lossy(&self.body).into_owned()
    }
}

static EXECUTE_ASYNC_THREAD_SENDER: LazyLock<Mutex<Option<Sender<String>>>> =
    LazyLock::new(|| Mutex::new(None));
static NEXT_EXECUTE_ASYNC_REQUEST_ID: AtomicU64 = AtomicU64::new(1);
static EXECUTE_ASYNC_RESULT_SENDERS: LazyLock<Mutex<HashMap<u64, Sender<usize>>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

unsafe extern "C" fn capture_execute_async_thread(
    _request_id: u64,
    result: *mut NexaHttpBinaryResult,
) {
    if let Some(sender) = EXECUTE_ASYNC_THREAD_SENDER.lock().unwrap().as_ref() {
        let thread_name = format!("{:?}", std::thread::current().id());
        let _ = sender.send(thread_name);
    }
    free_result::<TestCapabilities>(result);
}

unsafe extern "C" fn capture_execute_async_result(
    request_id: u64,
    result: *mut NexaHttpBinaryResult,
) {
    if let Some(sender) = EXECUTE_ASYNC_RESULT_SENDERS
        .lock()
        .unwrap()
        .remove(&request_id)
    {
        let _ = sender.send(result as usize);
    } else {
        free_result::<TestCapabilities>(result);
    }
}

fn execute_for_test_with_wait<P: PlatformRuntimeState>(
    runtime: &NexaHttpRuntime<P>,
    client_id: u64,
    request_args: *const NexaHttpRequestArgs,
    wait: Duration,
) -> *mut NexaHttpBinaryResult {
    let (sender, receiver) = mpsc::channel();
    let request_id = NEXT_EXECUTE_ASYNC_REQUEST_ID.fetch_add(1, Ordering::Relaxed);
    EXECUTE_ASYNC_RESULT_SENDERS
        .lock()
        .unwrap()
        .insert(request_id, sender);
    assert_eq!(
        runtime.execute_async(
            client_id,
            request_id,
            request_args,
            Some(capture_execute_async_result),
        ),
        1,
    );
    let result = receiver
        .recv_timeout(wait)
        .expect("execute_async should deliver a result");
    result as *mut NexaHttpBinaryResult
}

fn execute_for_test<P: PlatformRuntimeState>(
    runtime: &NexaHttpRuntime<P>,
    client_id: u64,
    request_args: *const NexaHttpRequestArgs,
) -> *mut NexaHttpBinaryResult {
    execute_for_test_with_wait(runtime, client_id, request_args, Duration::from_secs(30))
}

fn take_captured_response<P: PlatformRuntimeState>(
    result: *mut NexaHttpBinaryResult,
) -> CapturedResponse {
    assert!(!result.is_null(), "binary result must not be null");
    let captured = unsafe {
        let r = &*result;
        if r.is_success == 0 {
            let error_json = if r.error_json.is_null() {
                None
            } else {
                Some(CStr::from_ptr(r.error_json).to_string_lossy().into_owned())
            };
            CapturedResponse {
                is_success: false,
                status_code: 0,
                headers: HashMap::new(),
                final_url: None,
                body: Vec::new(),
                error_json,
            }
        } else {
            let mut headers = HashMap::<String, Vec<String>>::new();
            if !r.headers_ptr.is_null() && r.headers_len > 0 {
                let entries = std::slice::from_raw_parts(r.headers_ptr, r.headers_len);
                for entry in entries {
                    let name = std::str::from_utf8(std::slice::from_raw_parts(
                        entry.name_ptr.cast::<u8>(),
                        entry.name_len,
                    ))
                    .unwrap()
                    .to_ascii_lowercase();
                    let value = std::str::from_utf8(std::slice::from_raw_parts(
                        entry.value_ptr.cast::<u8>(),
                        entry.value_len,
                    ))
                    .unwrap()
                    .to_string();
                    headers.entry(name).or_default().push(value);
                }
            }
            let final_url = if !r.final_url_ptr.is_null() && r.final_url_len > 0 {
                Some(
                    std::str::from_utf8(std::slice::from_raw_parts(
                        r.final_url_ptr.cast::<u8>(),
                        r.final_url_len,
                    ))
                    .unwrap()
                    .to_string(),
                )
            } else {
                None
            };
            let body = if !r.body_ptr.is_null() && r.body_len > 0 {
                std::slice::from_raw_parts(r.body_ptr, r.body_len).to_vec()
            } else {
                Vec::new()
            };
            CapturedResponse {
                is_success: true,
                status_code: r.status_code,
                headers,
                final_url,
                body,
                error_json: None,
            }
        }
    };
    free_result::<P>(result);
    captured
}

/// Test-harness retry solely for transient public httpbin.org 502/503/504 responses.
fn execute_httpbin<P: PlatformRuntimeState>(
    runtime: &NexaHttpRuntime<P>,
    client_id: u64,
    build_request: impl Fn() -> TestRequestArgs,
    allow_gateway_status: bool,
) -> CapturedResponse {
    for attempt in 0..3 {
        let request = build_request();
        let response =
            take_captured_response::<P>(execute_for_test(runtime, client_id, request.as_args()));
        let is_transient_gateway = response.is_success
            && matches!(response.status_code, 502..=504)
            && !allow_gateway_status;
        if !is_transient_gateway || attempt == 2 {
            return response;
        }
        std::thread::sleep(Duration::from_millis(500 * (attempt as u64 + 1)));
    }
    unreachable!()
}

#[test]
fn runtime_creates_a_client_registry() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    assert_eq!(runtime.client_count_for_test(), 0);
}

#[test]
fn repeated_requests_reuse_existing_client_without_refresh() {
    let proxy_settings_calls = Arc::new(AtomicUsize::new(0));
    let generation = Arc::new(AtomicU64::new(0));
    let runtime = NexaHttpRuntime::new(CountingCapabilities {
        proxy_settings_calls: Arc::clone(&proxy_settings_calls),
        generation: Arc::clone(&generation),
    });
    let config = TestClientConfigArgs::new();
    let request = TestRequestArgs::new("GET", "http://127.0.0.1:9/ping", 1);

    let client_id = runtime.create_client(config.as_args());
    assert_ne!(client_id, 0);
    let calls_after_create = proxy_settings_calls.load(Ordering::Relaxed);

    for _ in 0..5 {
        let result = execute_for_test(&runtime, client_id, request.as_args());
        free_result::<CountingCapabilities>(result);
    }

    assert_eq!(
        proxy_settings_calls.load(Ordering::Relaxed),
        calls_after_create,
        "steady-state requests should not re-read platform features",
    );
}

#[test]
fn invalid_request_error_callback_does_not_run_on_the_caller_thread() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let config = TestClientConfigArgs::new();
    let client_id = runtime.create_client(config.as_args());
    assert_ne!(client_id, 0);

    let request = NexaHttpRequestArgs {
        method_ptr: std::ptr::null(),
        method_len: 1,
        url_ptr: std::ptr::null(),
        url_len: 0,
        headers_ptr: std::ptr::null(),
        headers_len: 0,
        body_ptr: std::ptr::null_mut(),
        body_len: 0,
        body_owned: 0,
        timeout_ms: 0,
        has_timeout: 0,
    };

    let (sender, receiver) = mpsc::channel();
    *EXECUTE_ASYNC_THREAD_SENDER.lock().unwrap() = Some(sender);

    let caller_thread = format!("{:?}", std::thread::current().id());
    assert_eq!(
        runtime.execute_async(client_id, 7, &request, Some(capture_execute_async_thread)),
        1,
    );

    let callback_thread = receiver
        .recv_timeout(Duration::from_secs(1))
        .expect("execute_async should deliver an error callback");
    *EXECUTE_ASYNC_THREAD_SENDER.lock().unwrap() = None;

    assert_ne!(
        callback_thread, caller_thread,
        "error callbacks should not re-enter Dart on the originating FFI thread",
    );
}

#[test]
fn httpbin_get_and_query_parameters() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id = runtime.create_client(
        TestClientConfigArgs::with_options(Some("nexa-http-rust-test/3.0"), Some(20_000)).as_args(),
    );
    assert_ne!(client_id, 0);

    let url = format!("{}/get?foo=bar&lang=rust", httpbin_base_url());
    let response = execute_httpbin(
        &runtime,
        client_id,
        || TestRequestArgs::full("GET", &url, &[("x-nexa-case", "get-query")], &[], None),
        false,
    );
    assert!(response.is_success, "error: {:?}", response.error_json);
    assert_eq!(response.status_code, 200);
    let body = response.body_text();
    assert!(body.contains("\"foo\": \"bar\""), "body: {body}");
    assert!(body.contains("\"lang\": \"rust\""), "body: {body}");
    assert!(body.contains("get-query"), "body: {body}");
    assert!(body.contains("nexa-http-rust-test/3.0"), "body: {body}");
    runtime.close_client(client_id);
}

#[test]
fn httpbin_post_put_patch_delete_and_head() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id =
        runtime.create_client(TestClientConfigArgs::with_options(None, Some(20_000)).as_args());
    assert_ne!(client_id, 0);

    for (method, path, payload) in [
        ("POST", "/post", r#"{"verb":"post"}"#),
        ("PUT", "/put", r#"{"verb":"put"}"#),
        ("PATCH", "/patch", r#"{"verb":"patch"}"#),
        ("DELETE", "/delete", r#"{"verb":"delete"}"#),
    ] {
        let url = format!("{}{path}", httpbin_base_url());
        let response = execute_httpbin(
            &runtime,
            client_id,
            || {
                TestRequestArgs::full(
                    method,
                    &url,
                    &[("content-type", "application/json")],
                    payload.as_bytes(),
                    None,
                )
            },
            false,
        );
        assert!(
            response.is_success,
            "{method} failed: {:?}",
            response.error_json
        );
        assert_eq!(response.status_code, 200, "{method} status");
        let body = response.body_text();
        assert!(
            body.contains(&format!("\"verb\": \"{}\"", method.to_ascii_lowercase()))
                || body.contains(payload),
            "{method} body missing payload: {body}",
        );
    }

    let head_url = format!("{}/get", httpbin_base_url());
    let head = execute_httpbin(
        &runtime,
        client_id,
        || TestRequestArgs::full("HEAD", &head_url, &[], &[], None),
        false,
    );
    assert!(head.is_success, "HEAD failed: {:?}", head.error_json);
    assert_eq!(head.status_code, 200);
    assert!(head.body.is_empty(), "HEAD response should have empty body");
    runtime.close_client(client_id);
}

#[test]
fn httpbin_headers_override_client_user_agent() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id = runtime.create_client(
        TestClientConfigArgs::with_options(Some("nexa-default-ua/3.0"), Some(20_000)).as_args(),
    );
    assert_ne!(client_id, 0);

    let url = format!("{}/headers", httpbin_base_url());
    let response = execute_httpbin(
        &runtime,
        client_id,
        || {
            TestRequestArgs::full(
                "GET",
                &url,
                &[
                    ("user-agent", "nexa-override-ua/3.0"),
                    ("x-custom-token", "abc-123"),
                ],
                &[],
                None,
            )
        },
        false,
    );
    assert!(response.is_success, "error: {:?}", response.error_json);
    assert_eq!(response.status_code, 200);
    let body = response.body_text();
    assert!(body.contains("nexa-override-ua/3.0"), "body: {body}");
    assert!(body.contains("abc-123"), "body: {body}");
    runtime.close_client(client_id);
}

#[test]
fn httpbin_non_2xx_status_codes_return_as_responses() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id =
        runtime.create_client(TestClientConfigArgs::with_options(None, Some(20_000)).as_args());
    assert_ne!(client_id, 0);

    for expected_status in [204u16, 404, 500] {
        let url = format!("{}/status/{expected_status}", httpbin_base_url());
        let response = execute_httpbin(
            &runtime,
            client_id,
            || TestRequestArgs::full("GET", &url, &[], &[], None),
            false,
        );
        assert!(
            response.is_success,
            "status {expected_status} failed: {:?}",
            response.error_json
        );
        assert_eq!(response.status_code, expected_status);
    }
    runtime.close_client(client_id);
}

#[test]
fn httpbin_redirect_updates_final_url() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id =
        runtime.create_client(TestClientConfigArgs::with_options(None, Some(20_000)).as_args());
    assert_ne!(client_id, 0);

    let url = format!("{}/redirect/1", httpbin_base_url());
    let response = execute_httpbin(
        &runtime,
        client_id,
        || TestRequestArgs::full("GET", &url, &[], &[], None),
        false,
    );
    assert!(response.is_success, "error: {:?}", response.error_json);
    assert_eq!(response.status_code, 200);
    let final_url = response
        .final_url
        .as_deref()
        .expect("redirect response should populate final_url");
    assert!(
        final_url.ends_with("/get"),
        "expected final_url ending in /get, got: {final_url}",
    );
    runtime.close_client(client_id);
}

#[test]
fn httpbin_timeout_and_per_request_timeout_override() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id =
        runtime.create_client(TestClientConfigArgs::with_options(None, Some(400)).as_args());
    assert_ne!(client_id, 0);

    let slow_url = format!("{}/delay/3", httpbin_base_url());
    let timeout_req = TestRequestArgs::full("GET", &slow_url, &[], &[], None);
    let timeout_resp = take_captured_response::<TestCapabilities>(execute_for_test(
        &runtime,
        client_id,
        timeout_req.as_args(),
    ));
    assert!(!timeout_resp.is_success, "client default timeout must fire");
    assert!(
        timeout_resp
            .error_json
            .as_deref()
            .unwrap_or("")
            .contains("\"code\":\"timeout\""),
        "expected timeout error, got: {:?}",
        timeout_resp.error_json,
    );

    let override_url = format!("{}/delay/1", httpbin_base_url());
    let ok_resp = execute_httpbin(
        &runtime,
        client_id,
        || TestRequestArgs::full("GET", &override_url, &[], &[], Some(20_000)),
        false,
    );
    assert!(
        ok_resp.is_success,
        "request timeout override should succeed: {:?}",
        ok_resp.error_json,
    );
    assert_eq!(ok_resp.status_code, 200);
    runtime.close_client(client_id);
}

#[test]
fn httpbin_cancel_inflight_request_suppresses_callback() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id =
        runtime.create_client(TestClientConfigArgs::with_options(None, Some(20_000)).as_args());
    assert_ne!(client_id, 0);

    let url = format!("{}/delay/5", httpbin_base_url());
    let request = TestRequestArgs::full("GET", &url, &[], &[], None);
    let (sender, receiver) = mpsc::channel();
    let request_id = NEXT_EXECUTE_ASYNC_REQUEST_ID.fetch_add(1, Ordering::Relaxed);
    EXECUTE_ASYNC_RESULT_SENDERS
        .lock()
        .unwrap()
        .insert(request_id, sender);

    assert_eq!(
        runtime.execute_async(
            client_id,
            request_id,
            request.as_args(),
            Some(capture_execute_async_result),
        ),
        1,
    );
    let canceled = runtime.cancel_request(client_id, request_id);
    assert_eq!(canceled, 1, "inflight delay request should accept cancel");
    assert!(
        receiver.recv_timeout(Duration::from_millis(500)).is_err(),
        "callback must be suppressed after accepted cancel",
    );
    EXECUTE_ASYNC_RESULT_SENDERS
        .lock()
        .unwrap()
        .remove(&request_id);
    runtime.close_client(client_id);
}

#[test]
fn httpbin_binary_bytes_and_png_image() {
    let runtime = NexaHttpRuntime::new(TestCapabilities);
    let client_id =
        runtime.create_client(TestClientConfigArgs::with_options(None, Some(20_000)).as_args());
    assert_ne!(client_id, 0);

    let bytes_url = format!("{}/bytes/4096", httpbin_base_url());
    let bytes_resp = execute_httpbin(
        &runtime,
        client_id,
        || TestRequestArgs::full("GET", &bytes_url, &[], &[], None),
        false,
    );
    assert!(bytes_resp.is_success, "error: {:?}", bytes_resp.error_json);
    assert_eq!(bytes_resp.status_code, 200);
    assert_eq!(bytes_resp.body.len(), 4096);

    let image_url = format!("{}/image/png", httpbin_base_url());
    let image_resp = execute_httpbin(
        &runtime,
        client_id,
        || TestRequestArgs::full("GET", &image_url, &[], &[], None),
        false,
    );
    assert!(image_resp.is_success, "error: {:?}", image_resp.error_json);
    assert_eq!(image_resp.status_code, 200);
    assert!(
        image_resp
            .body
            .starts_with(&[0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A]),
        "expected PNG magic header",
    );
    assert!(
        image_resp
            .headers
            .get("content-type")
            .and_then(|values| values.first())
            .is_some_and(|value| value.contains("image/png")),
        "expected image/png content-type, got: {:?}",
        image_resp.headers,
    );
    runtime.close_client(client_id);
}
