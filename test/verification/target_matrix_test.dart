import 'dart:convert';

import 'package:nexa_http/src/native/nexa_http_native_build_hook.dart';
import 'package:test/test.dart';

import '../../scripts/verification/model.dart';
import '../../scripts/verification/target_matrix.dart';

void main() {
  test('integration execution rows cover all 5 platforms and 6 targets once', () {
    final rows = buildIntegrationExecutionRows();
    expect(
      rows.map((row) => (row.executionId.value, row.runner.value)).toList(),
      const <(String, String)>[
        ('linux-x64', 'ubuntu-latest'),
        ('apple-android-macos', 'macos-14'),
        ('windows-x64', 'windows-latest'),
      ],
    );
    expect(
      rows.expand((row) => row.targets).length,
      nexaHttpSupportedNativeTargets.length,
    );
  });

  test('release candidate execution rows cover all 5 platforms individually', () {
    final rows = buildReleaseCandidateExecutionRows();
    expect(
      rows.map((row) => (row.executionId.value, row.runner.value)).toList(),
      const <(String, String)>[
        ('candidate-android', 'macos-14'),
        ('candidate-ios', 'macos-14'),
        ('candidate-macos', 'macos-14'),
        ('candidate-windows', 'windows-latest'),
        ('candidate-linux', 'ubuntu-latest'),
      ],
    );
  });

  test('Actions matrix JSON projects all 3 verification suites cleanly', () {
    final staticMatrix =
        jsonDecode(buildActionsMatrixJson(VerificationSuiteId.verifyStatic))
            as Map<String, Object?>;
    expect((staticMatrix['include']! as List).length, 1);

    final integrationMatrix =
        jsonDecode(
              buildActionsMatrixJson(VerificationSuiteId.verifyIntegration),
            )
            as Map<String, Object?>;
    expect((integrationMatrix['include']! as List).length, 3);

    final candidateMatrix =
        jsonDecode(
              buildActionsMatrixJson(
                VerificationSuiteId.verifyReleaseCandidate,
              ),
            )
            as Map<String, Object?>;
    expect((candidateMatrix['include']! as List).length, 5);
  });

  test('validateIntegrationExecutionRows rejects missing or duplicate targets', () {
    final rows = buildIntegrationExecutionRows();
    expect(
      () => validateIntegrationExecutionRows(rows.sublist(0, rows.length - 1)),
      throwsStateError,
    );
    expect(
      () => validateIntegrationExecutionRows(<IntegrationExecutionRow>[
        ...rows,
        rows.first,
      ]),
      throwsStateError,
    );
  });
}
