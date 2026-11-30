import 'dart:collection';

enum NexaHttpFailureKind {
  canceled,
  timeout,
  network,
  invalidRequest,
  configuration,
  unavailable,
  internal,
}

final class NexaHttpException implements Exception {
  NexaHttpException({
    required this.kind,
    required this.message,
    this.uri,
    Map<String, Object?>? diagnostics,
  }) : diagnostics = diagnostics == null
           ? null
           : UnmodifiableMapView<String, Object?>(
               Map<String, Object?>.of(diagnostics),
             );

  final NexaHttpFailureKind kind;
  final String message;
  final Uri? uri;
  final Map<String, Object?>? diagnostics;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is NexaHttpException &&
        kind == other.kind &&
        message == other.message &&
        uri == other.uri &&
        _mapEquals(diagnostics, other.diagnostics);
  }

  @override
  int get hashCode => Object.hash(
    kind,
    message,
    uri,
    diagnostics == null
        ? null
        : Object.hashAllUnordered(
            diagnostics!.entries.map(
              (entry) => Object.hash(entry.key, entry.value),
            ),
          ),
  );

  @override
  String toString() => 'NexaHttpException(kind: $kind, message: $message)';

  static bool _mapEquals(
    Map<String, Object?>? left,
    Map<String, Object?>? right,
  ) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null || left.length != right.length) {
      return false;
    }
    for (final entry in left.entries) {
      if (!right.containsKey(entry.key) || right[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }
}
