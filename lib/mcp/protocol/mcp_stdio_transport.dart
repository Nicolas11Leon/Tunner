import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/logging/domain/i_studio_logger.dart';
import '../../core/logging/infrastructure/studio_stderr_logger.dart';
import 'mcp_dispatcher.dart';
import 'mcp_error_codes.dart';
import 'mcp_json_rpc_message.dart';

/// Reactive `stdio` JSON-RPC 2.0 transport for the Tunner MCP Server.
class McpStdioTransport {
  final McpDispatcher _dispatcher;
  final Stream<List<int>> _input;
  final IOSink _output;
  final IStudioLogger _logger;
  final McpJsonRpcCodec _codec;
  final int maxIncomingFrameBytes;
  final int maxOutgoingResponseBytes;

  StreamSubscription<List<int>>? _inputSub;
  Completer<void>? _loopCompleter;
  final Set<Future<void>> _inFlightTasks = <Future<void>>{};
  Future<void> _writeChain = Future<void>.value();
  bool _isRunning = false;

  McpStdioTransport({
    required McpDispatcher dispatcher,
    Stream<List<int>>? input,
    IOSink? output,
    IStudioLogger logger = StudioStderrLogger.instance,
    McpJsonRpcCodec codec = const McpJsonRpcCodec(),
    this.maxIncomingFrameBytes = 4 * 1024 * 1024,
    this.maxOutgoingResponseBytes = 8 * 1024 * 1024,
  }) : _dispatcher = dispatcher,
       _input = input ?? stdin,
       _output = output ?? stdout,
       _logger = logger,
       _codec = codec;

  /// Returns `true` while the transport is actively listening on [_input].
  bool get isRunning => _isRunning;

  /// Serializes an unsolicited JSON-RPC notification to [_output] on the same
  /// write chain as responses so concurrent tool execution never interleaves frames.
  Future<void> sendNotification(McpJsonRpcRequest notification) {
    return _enqueueWrite(jsonEncode(notification.toJson()), responseId: null);
  }

  /// Starts listening for JSON-RPC frames and completes when [_input] reaches
  /// EOF (after all in-flight requests finish) or [stop] is invoked.
  Future<void> start() {
    if (_isRunning && _loopCompleter != null) {
      return _loopCompleter!.future;
    }

    _isRunning = true;
    final completer = Completer<void>();
    _loopCompleter = completer;

    final currentLine = BytesBuilder(copy: false);
    bool oversizedCurrentLine = false;
    int oversizedByteCount = 0;

    void dispatchBufferedLine() {
      if (oversizedCurrentLine) {
        final totalBytes = oversizedByteCount;
        oversizedCurrentLine = false;
        oversizedByteCount = 0;
        currentLine.clear();
        _trackTask(_handleOversizedIncomingFrame(totalBytes));
        return;
      }

      if (currentLine.isEmpty) {
        return;
      }
      final rawBytes = currentLine.takeBytes();
      if (rawBytes.isNotEmpty && rawBytes.last == 0x0D) {
        if (rawBytes.length == 1) return;
        _processFrameBytesSyncStart(rawBytes.sublist(0, rawBytes.length - 1));
      } else {
        _processFrameBytesSyncStart(rawBytes);
      }
    }

    _inputSub = _input.listen(
      (chunk) {
        if (!_isRunning) return;
        for (int i = 0; i < chunk.length; i++) {
          final byte = chunk[i];
          if (byte == 0x0A) {
            dispatchBufferedLine();
          } else if (oversizedCurrentLine) {
            oversizedByteCount++;
          } else if (currentLine.length + 1 > maxIncomingFrameBytes) {
            oversizedByteCount = currentLine.length + 1;
            currentLine.clear();
            oversizedCurrentLine = true;
          } else {
            currentLine.addByte(byte);
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!_isRunning) return;
        _logger.error(
          'McpStdioTransport',
          'Input stream error on stdio transport',
          error: error,
          stackTrace: stackTrace,
        );
      },
      onDone: () {
        if (_isRunning && (oversizedCurrentLine || currentLine.isNotEmpty)) {
          dispatchBufferedLine();
        }
        unawaited(_finalizeAfterInputDone(completer));
      },
      cancelOnError: false,
    );

    return completer.future;
  }

  void _trackTask(Future<void> task) {
    _inFlightTasks.add(task);
    unawaited(
      task.whenComplete(() {
        _inFlightTasks.remove(task);
      }),
    );
  }

  Future<void> _finalizeAfterInputDone(Completer<void> completer) async {
    while (_inFlightTasks.isNotEmpty) {
      await Future.wait(List<Future<void>>.from(_inFlightTasks));
    }
    await _writeChain;
    _isRunning = false;
    await _inputSub?.cancel();
    _inputSub = null;
    _loopCompleter = null;
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  /// Gracefully stops listening on [_input] and cancels the underlying stream subscription.
  Future<void> stop() async {
    if (!_isRunning) return;
    _isRunning = false;
    await _inputSub?.cancel();
    _inputSub = null;
    await _writeChain;
    final completer = _loopCompleter;
    _loopCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Future<void> _handleOversizedIncomingFrame(int byteLength) async {
    _logger.warning(
      'McpStdioTransport',
      'Incoming frame size ($byteLength bytes) exceeds maxIncomingFrameBytes ($maxIncomingFrameBytes bytes).',
    );
    await _writeResponse(
      McpJsonRpcResponse.failure(
        id: null,
        error: const McpJsonRpcError(
          code: McpErrorCodes.invalidRequest,
          message: 'Incoming JSON-RPC frame exceeds maximum size cap.',
        ),
      ),
    );
  }

  void _processFrameBytesSyncStart(List<int> frameBytes) {
    final String rawLine;
    try {
      rawLine = utf8.decode(frameBytes);
    } on FormatException catch (e) {
      _trackTask(
        _writeResponse(
          McpJsonRpcResponse.failure(
            id: null,
            error: McpJsonRpcError(
              code: McpErrorCodes.parseError,
              message: 'Invalid UTF-8 in JSON-RPC frame: ${e.message}',
            ),
          ),
        ),
      );
      return;
    }

    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) {
      return;
    }

    final McpJsonRpcRequest request;
    try {
      request = _codec.decodeLine(trimmed);
    } on McpException catch (e) {
      _trackTask(
        _writeResponse(
          McpJsonRpcResponse.failure(
            id: null,
            error: McpJsonRpcError.fromException(e),
          ),
        ),
      );
      return;
    } catch (e, st) {
      _logger.error(
        'McpStdioTransport',
        'Unexpected error decoding JSON-RPC frame',
        error: e,
        stackTrace: st,
      );
      _trackTask(
        _writeResponse(
          McpJsonRpcResponse.failure(
            id: null,
            error: McpJsonRpcError(
              code: McpErrorCodes.parseError,
              message: 'Failed to decode JSON-RPC frame: $e',
            ),
          ),
        ),
      );
      return;
    }

    // Fast synchronous paths enqueue their write immediately before the next
    // frame in the same chunk is parsed, while async tools run concurrently.
    final fast = _dispatcher.tryDispatchSync(request);
    if (fast.handled) {
      if (fast.response != null) {
        _trackTask(_writeResponse(fast.response!));
      }
      return;
    }

    _trackTask(_dispatchRequest(request));
  }

  Future<void> _dispatchRequest(McpJsonRpcRequest request) async {
    final response = await _dispatcher.dispatch(request);
    if (response != null) {
      await _writeResponse(response);
    }
  }

  Future<void> _writeResponse(McpJsonRpcResponse response) {
    final encoded = _codec.encode(response);
    return _enqueueWrite(encoded, responseId: response.id);
  }

  Future<void> _enqueueWrite(String encoded, {required Object? responseId}) {
    final next = _writeChain.then((_) async {
      try {
        final byteLength = utf8.encode(encoded).length;
        if (byteLength > maxOutgoingResponseBytes) {
          _logger.error(
            'McpStdioTransport',
            'Outgoing response size ($byteLength bytes) exceeds maxOutgoingResponseBytes ($maxOutgoingResponseBytes bytes).',
          );
          final errorResp = McpJsonRpcResponse.failure(
            id: responseId,
            error: const McpJsonRpcError(
              code: McpErrorCodes.internalError,
              message: 'Outgoing response exceeds maximum size cap.',
            ),
          );
          _output.writeln(_codec.encode(errorResp));
          await _output.flush();
          return;
        }

        _output.writeln(encoded);
        await _output.flush();
      } catch (e, st) {
        _logger.error(
          'McpStdioTransport',
          'Failed to write JSON-RPC response to output stream',
          error: e,
          stackTrace: st,
        );
      }
    });
    _writeChain = next;
    return next;
  }
}
