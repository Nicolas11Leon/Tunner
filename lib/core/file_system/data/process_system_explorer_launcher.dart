import 'dart:io';

import '../domain/i_system_explorer_launcher.dart';

/// Launches the native file explorer without waiting for it to exit.
class ProcessSystemExplorerLauncher implements ISystemExplorerLauncher {
  const ProcessSystemExplorerLauncher();

  @override
  Future<bool> openDirectory(String directoryPath) async {
    final String executable;
    if (Platform.isLinux) {
      executable = 'xdg-open';
    } else if (Platform.isMacOS) {
      executable = 'open';
    } else if (Platform.isWindows) {
      executable = 'explorer';
    } else {
      return false;
    }

    await Process.start(executable, [
      directoryPath,
    ], mode: ProcessStartMode.detached);
    return true;
  }
}
