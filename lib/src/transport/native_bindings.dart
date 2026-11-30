import 'dart:ffi';

import '../native/nexa_http_native_ffi.dart' as native;

export '../native/nexa_http_native_ffi.dart'
    show
        NexaHttpBinaryResult,
        NexaHttpClientConfigArgs,
        NexaHttpExecuteCallback,
        NexaHttpExecuteCallbackFunction,
        NexaHttpHeaderEntry,
        NexaHttpRequestArgs;

abstract interface class NexaHttpBindings {
  int createClient(Pointer<native.NexaHttpClientConfigArgs> configArgs);

  Pointer<Char> takeLastErrorJson();

  void freeString(Pointer<Char> value);

  Pointer<Uint8> allocRequestBody(int bodyLength);

  void freeRequestBody(Pointer<Uint8> body, int bodyLength);

  int executeAsync(
    int clientId,
    int requestId,
    Pointer<native.NexaHttpRequestArgs> requestArgs,
    native.NexaHttpExecuteCallback callback,
  );

  int cancelRequest(int clientId, int requestId);

  void closeClient(int clientId);

  void freeBinaryResult(Pointer<native.NexaHttpBinaryResult> result);

  Pointer<NativeFunction<Void Function(Pointer<native.NexaHttpBinaryResult>)>>
  get binaryResultFreeAddress;
}

final class FfiNexaHttpBindings implements NexaHttpBindings {
  const FfiNexaHttpBindings();

  @override
  int createClient(Pointer<native.NexaHttpClientConfigArgs> configArgs) =>
      native.nexa_http_client_create(configArgs);

  @override
  Pointer<Char> takeLastErrorJson() => native.nexa_http_take_last_error_json();

  @override
  void freeString(Pointer<Char> value) => native.nexa_http_string_free(value);

  @override
  Pointer<Uint8> allocRequestBody(int bodyLength) =>
      native.nexa_http_request_body_alloc(bodyLength);

  @override
  void freeRequestBody(Pointer<Uint8> body, int bodyLength) =>
      native.nexa_http_request_body_free(body, bodyLength);

  @override
  int executeAsync(
    int clientId,
    int requestId,
    Pointer<native.NexaHttpRequestArgs> requestArgs,
    native.NexaHttpExecuteCallback callback,
  ) => native.nexa_http_client_execute_async(
    clientId,
    requestId,
    requestArgs,
    callback,
  );

  @override
  int cancelRequest(int clientId, int requestId) =>
      native.nexa_http_client_cancel_request(clientId, requestId);

  @override
  void closeClient(int clientId) => native.nexa_http_client_close(clientId);

  @override
  void freeBinaryResult(Pointer<native.NexaHttpBinaryResult> result) =>
      native.nexa_http_binary_result_free(result);

  @override
  Pointer<NativeFunction<Void Function(Pointer<native.NexaHttpBinaryResult>)>>
  get binaryResultFreeAddress => native.addresses.nexa_http_binary_result_free;
}
