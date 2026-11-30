import 'response_body.dart';

final class NexaHttpResponse {
  NexaHttpResponse({
    required this.statusCode,
    required Map<String, List<String>> headers,
    required this.body,
    this.finalUrl,
  }) : headers = Map<String, List<String>>.unmodifiable(
         headers.map(
           (key, values) =>
               MapEntry(key, List<String>.unmodifiable(List<String>.of(values))),
         ),
       );

  final int statusCode;
  final Map<String, List<String>> headers;
  final Uri? finalUrl;
  final ResponseBody body;

  bool get isSuccessful => statusCode >= 200 && statusCode < 300;
}
