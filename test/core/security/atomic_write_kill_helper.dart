import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:tunner/core/file_system/data/atomic_file_writer.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln(
      'Usage: atomic_write_kill_helper.dart <targetPath> <payload>',
    );
    exitCode = 2;
    return;
  }

  final targetPath = args[0];
  final payload = args[1];
  const writer = AtomicFileWriter();
  final keepAlivePort = ReceivePort();

  try {
    await writer.writeBytesAtomically(
      targetPath,
      utf8.encode(payload),
      onBeforeRename: (tempPath) async {
        stdout.writeln('READY:$tempPath');
        await stdout.flush();
        // Suspend isolate on an open ReceivePort until SIGKILL terminates it.
        await keepAlivePort.first;
      },
    );
  } finally {
    keepAlivePort.close();
  }
}
