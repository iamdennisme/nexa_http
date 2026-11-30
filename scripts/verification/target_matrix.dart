import 'dart:convert';

import 'package:nexa_http/src/native/nexa_http_native_build_hook.dart';

import 'model.dart';

final class IntegrationExecutionRow {
  const IntegrationExecutionRow({
    required this.executionId,
    required this.runner,
    required this.targets,
  });

  final VerificationExecutionId executionId;
  final VerificationRunner runner;
  final List<NexaHttpNativeTarget> targets;
}

List<IntegrationExecutionRow> buildIntegrationExecutionRows() {
  final rows = <IntegrationExecutionRow>[
    IntegrationExecutionRow(
      executionId: const VerificationExecutionId('linux-x64'),
      runner: const VerificationRunner('ubuntu-latest'),
      targets: _targetsForOperatingSystems(const <String>{'linux'}),
    ),
    IntegrationExecutionRow(
      executionId: const VerificationExecutionId('apple-android-macos'),
      runner: const VerificationRunner('macos-14'),
      targets: _targetsForOperatingSystems(
        const <String>{'android', 'ios', 'macos'},
      ),
    ),
    IntegrationExecutionRow(
      executionId: const VerificationExecutionId('windows-x64'),
      runner: const VerificationRunner('windows-latest'),
      targets: _targetsForOperatingSystems(const <String>{'windows'}),
    ),
  ];
  validateIntegrationExecutionRows(rows);
  return rows;
}

String buildActionsMatrixJson(VerificationSuiteId suiteId) {
  if (suiteId == VerificationSuiteId.verifyStatic) {
    return jsonEncode(<String, Object?>{
      'include': <Map<String, Object?>>[
        <String, Object?>{
          'suite': suiteId.value,
          'execution_id': 'static-linux',
          'runner': 'ubuntu-latest',
          'logical_targets': <Object?>[],
        },
      ],
    });
  }
  if (suiteId == VerificationSuiteId.verifyIntegration) {
    return _encodeRowsMatrix(suiteId, buildIntegrationExecutionRows());
  }
  if (suiteId == VerificationSuiteId.verifyReleaseCandidate) {
    return _encodeRowsMatrix(suiteId, buildReleaseCandidateExecutionRows());
  }
  throw StateError('Actions matrix is not implemented for suite $suiteId');
}

String _encodeRowsMatrix(
  VerificationSuiteId suiteId,
  List<IntegrationExecutionRow> rows,
) {
  return jsonEncode(<String, Object?>{
    'include': <Map<String, Object?>>[
      for (final row in rows)
        <String, Object?>{
          'suite': suiteId.value,
          'execution_id': row.executionId.value,
          'runner': row.runner.value,
          'logical_targets': row.targets
              .map(_targetKey)
              .toList(growable: false),
        },
    ],
  });
}

List<IntegrationExecutionRow> buildReleaseCandidateExecutionRows() {
  final rows = <IntegrationExecutionRow>[
    _platformCandidateRow(
      executionId: 'candidate-android',
      runner: 'macos-14',
      targetOS: 'android',
    ),
    _platformCandidateRow(
      executionId: 'candidate-ios',
      runner: 'macos-14',
      targetOS: 'ios',
    ),
    _platformCandidateRow(
      executionId: 'candidate-macos',
      runner: 'macos-14',
      targetOS: 'macos',
    ),
    _platformCandidateRow(
      executionId: 'candidate-windows',
      runner: 'windows-latest',
      targetOS: 'windows',
    ),
    _platformCandidateRow(
      executionId: 'candidate-linux',
      runner: 'ubuntu-latest',
      targetOS: 'linux',
    ),
  ];
  validateIntegrationExecutionRows(rows);
  return rows;
}

List<NexaHttpNativeTarget> _targetsForOperatingSystems(Set<String> osSet) {
  return nexaHttpSupportedNativeTargets
      .where((target) => osSet.contains(target.targetOS))
      .toList(growable: false);
}

IntegrationExecutionRow _platformCandidateRow({
  required String executionId,
  required String runner,
  required String targetOS,
}) {
  return IntegrationExecutionRow(
    executionId: VerificationExecutionId(executionId),
    runner: VerificationRunner(runner),
    targets: _targetsForOperatingSystems(<String>{targetOS}),
  );
}

void validateIntegrationExecutionRows(List<IntegrationExecutionRow> rows) {
  final coveredTargetKeys = <String>{};
  for (final row in rows) {
    for (final target in row.targets) {
      final key = _targetKey(target);
      if (!coveredTargetKeys.add(key)) {
        throw StateError('Native target is covered more than once: $key');
      }
    }
  }

  final canonicalTargetKeys = nexaHttpSupportedNativeTargets
      .map(_targetKey)
      .toSet();
  if (!coveredTargetKeys.containsAll(canonicalTargetKeys)) {
    final missing = canonicalTargetKeys.difference(coveredTargetKeys).toList()
      ..sort();
    throw StateError('Native targets have no execution coverage: $missing');
  }
  if (!canonicalTargetKeys.containsAll(coveredTargetKeys)) {
    final unknown = coveredTargetKeys.difference(canonicalTargetKeys).toList()
      ..sort();
    throw StateError('Execution rows contain unknown native targets: $unknown');
  }
}

String _targetKey(NexaHttpNativeTarget target) {
  return <String>[
    target.targetOS,
    target.targetArchitecture,
    target.targetSdk ?? '',
  ].join(':');
}
