import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group(
    'A2-US-0.5 CI Contract: MCP AOT CLI & Linux Xvfb Integration Tests',
    () {
      test('ci.yml defines mcp-aot-e2e and integration-tests-linux jobs', () {
        final ciFile = File('.github/workflows/ci.yml');
        expect(ciFile.existsSync(), isTrue);
        final content = ciFile.readAsStringSync();

        expect(content, contains('mcp-aot-e2e:'));
        expect(content, contains('scripts/build_mcp_cli.sh'));
        expect(
          content,
          contains('test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart'),
        );
        expect(content, contains('TUNNER_MCP_BINARY:'));

        expect(content, contains('integration-tests-linux:'));
        expect(content, contains('xvfb-run -a flutter test'));
        expect(content, contains('integration_test/*_integration_test.dart'));
      });

      test('MCP CLI build scripts exist and invoke dart build cli', () {
        final shScript = File('scripts/build_mcp_cli.sh');
        final psScript = File('scripts/build_mcp_cli.ps1');
        expect(shScript.existsSync(), isTrue);
        expect(psScript.existsSync(), isTrue);

        expect(
          shScript.readAsStringSync(),
          contains('build cli --target=bin/tunner_mcp_server.dart'),
        );
        expect(
          psScript.readAsStringSync(),
          contains('--target=bin/tunner_mcp_server.dart'),
        );
      });
    },
  );
}
