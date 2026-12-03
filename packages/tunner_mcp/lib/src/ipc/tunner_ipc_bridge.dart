import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../logging/studio_logger.dart';

/// Immutable event envelope exchanged over the local Tunner IPC loopback socket.
@immutable
class TunnerIpcEvent {
  final String event;
  final Map<String, dynamic> payload;
  final DateTime timestampUtc;

  const TunnerIpcEvent({
    required this.event,
    required this.payload,
    required this.timestampUtc,
  });

  factory TunnerIpcEvent.now({
    required String event,
    Map<String, dynamic> payload = const <String, dynamic>{},
  }) {
    return TunnerIpcEvent(
      event: event,
      payload: Map<String, dynamic>.unmodifiable(payload),
      timestampUtc: DateTime.now().toUtc(),
    );
  }

  factory TunnerIpcEvent.fromJson(Map<String, dynamic> json) {
    final rawEvent = json['event'];
    if (rawEvent is! String || rawEvent.trim().isEmpty) {
      throw const FormatException(
        'IPC event requires a non-empty "event" string.',
      );
    }

    final rawPayload = json['payload'];
    final payload = rawPayload is Map<String, dynamic>
        ? Map<String, dynamic>.unmodifiable(rawPayload)
        : rawPayload is Map
        ? Map<String, dynamic>.unmodifiable(
            rawPayload.map((k, v) => MapEntry(k.toString(), v)),
          )
        : const <String, dynamic>{};

    final rawTimestamp = json['timestampUtc'];
    final timestampUtc = rawTimestamp is String
        ? (DateTime.tryParse(rawTimestamp)?.toUtc() ?? DateTime.now().toUtc())
        : DateTime.now().toUtc();

    return TunnerIpcEvent(
      event: rawEvent,
      payload: payload,
      timestampUtc: timestampUtc,
    );
  }

  Map<String, dynamic> toJson() => {
    'event': event,
    'payload': payload,
    'timestampUtc': timestampUtc.toIso8601String(),
  };
}

/// Pure Dart local loopback IPC bridge (`127.0.0.1`) using newline-delimited
/// JSON frames over `dart:io` TCP sockets with optional shared-token handshake.
///
/// Supports bidirectional communication across two operational roles:
/// - **Server mode** (`startServer`, `broadcastEvent`): used by Tunner Desktop
///   GUI or integration tests to receive and broadcast live synchronization
///   events via [events] and [broadcastEvent].
/// - **Client mode** (`connect`, `emitEvent`): used by the headless MCP server
///   to notify a running GUI instance and receive GUI edits via [events]. If no
///   GUI is listening on the target port, connection and emission degrade
///   silently (logging a warning to [logger] -> `stderr`) while keeping the MCP
///   server 100% operational.
class TunnerIpcBridge {
  static const String _logTag = 'TunnerIpcBridge';
  static const String authEventName = 'ipc.auth';
  static const String authAckEventName = 'ipc.auth.ack';
  static const String authErrorEventName = 'ipc.auth.error';
  static const Duration defaultConnectTimeout = Duration(milliseconds: 500);
  static const Duration defaultAuthTimeout = Duration(seconds: 2);
  static const int defaultMaxFrameBytes = 1024 * 1024;

  final IStudioLogger logger;
  final int maxFrameBytes;
  final String? authToken;
  final Duration authTimeout;

  ServerSocket? _serverSocket;
  StreamSubscription<Socket>? _serverSub;
  String? _activeServerAuthToken;
  final Set<Socket> _acceptedClients = <Socket>{};
  final Set<Socket> _authenticatedClients = <Socket>{};
  final Map<Socket, Timer> _pendingAuthTimers = <Socket, Timer>{};
  final List<StreamSubscription<List<int>>> _clientLineSubs =
      <StreamSubscription<List<int>>>[];
  final StreamController<TunnerIpcEvent> _eventsController =
      StreamController<TunnerIpcEvent>.broadcast();

  Socket? _clientSocket;
  StreamSubscription<List<int>>? _clientDrainSub;
  Completer<bool>? _clientAuthCompleter;
  int? _connectedPort;
  bool _isClosed = false;

  TunnerIpcBridge({
    this.logger = StudioStderrLogger.instance,
    this.maxFrameBytes = defaultMaxFrameBytes,
    this.authToken,
    this.authTimeout = defaultAuthTimeout,
  });

  /// Generates a cryptographically secure 256-bit hex token for loopback IPC
  /// session authentication.
  static String generateAuthToken({int byteLength = 32}) {
    final rng = Random.secure();
    final buffer = StringBuffer();
    for (int i = 0; i < byteLength; i++) {
      buffer.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static bool _constantTimeEquals(String a, String b) {
    final aUnits = utf8.encode(a);
    final bUnits = utf8.encode(b);
    var diff = aUnits.length ^ bUnits.length;
    final len = aUnits.length < bUnits.length ? aUnits.length : bUnits.length;
    for (int i = 0; i < len; i++) {
      diff |= aUnits[i] ^ bUnits[i];
    }
    return diff == 0;
  }

  /// Broadcast stream of incoming [TunnerIpcEvent]s received in server or client mode.
  Stream<TunnerIpcEvent> get events => _eventsController.stream;

  /// Bound local TCP port when running in server mode, or `null` if not listening.
  int? get boundPort => _serverSocket?.port;

  /// Whether the local loopback server socket is currently active.
  bool get isServerRunning => _serverSocket != null;

  /// Whether the client socket is currently connected (and authenticated if required).
  bool get isConnected => _clientSocket != null;

  /// Target port currently connected in client mode, if any.
  int? get connectedPort => _connectedPort;

  /// Number of currently authenticated connected server clients.
  int get authenticatedClientCount => _authenticatedClients.length;

  /// Whether [close] has been invoked on this bridge.
  bool get isClosed => _isClosed;

  /// Starts a local loopback IPC server on `127.0.0.1:[port]`.
  ///
  /// When [authToken] (or the constructor `authToken`) is non-empty, every
  /// incoming client must complete an `ipc.auth` handshake before any event is
  /// accepted or broadcast. Pass `port: 0` to request an ephemeral OS-assigned
  /// port. Returns the actual bound port.
  Future<int> startServer({int port = 0, String? authToken}) async {
    if (_isClosed) {
      throw StateError('Cannot start IPC server on a closed TunnerIpcBridge.');
    }
    if (_serverSocket != null) {
      return _serverSocket!.port;
    }

    final resolvedToken = (authToken ?? this.authToken)?.trim();
    _activeServerAuthToken = (resolvedToken != null && resolvedToken.isNotEmpty)
        ? resolvedToken
        : null;

    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    _serverSocket = server;

    _serverSub = server.listen(
      _handleIncomingClient,
      onError: (Object error, StackTrace stackTrace) {
        logger.warning(
          _logTag,
          'IPC server socket error on port ${server.port}',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );

    return server.port;
  }

  void _handleIncomingClient(Socket socket) {
    if (_isClosed) {
      socket.destroy();
      return;
    }
    _acceptedClients.add(socket);

    final requiresAuth = _activeServerAuthToken != null;
    if (!requiresAuth) {
      _authenticatedClients.add(socket);
    } else {
      _pendingAuthTimers[socket] = Timer(authTimeout, () {
        if (_isClosed || _authenticatedClients.contains(socket)) return;
        logger.warning(
          _logTag,
          'Closing unauthenticated IPC client after ${authTimeout.inMilliseconds}ms handshake timeout.',
        );
        _rejectAndCloseServerClient(socket, sendError: false);
      });
    }

    late final StreamSubscription<List<int>> subscription;
    subscription = _attachLineReader(
      socket: socket,
      onLine: (line) => _handleServerJsonLine(socket, line),
      onError: (Object error, StackTrace stackTrace) {
        logger.warning(
          _logTag,
          'Error reading IPC frame from client socket',
          error: error,
          stackTrace: stackTrace,
        );
      },
      onDone: () {
        _pendingAuthTimers.remove(socket)?.cancel();
        _authenticatedClients.remove(socket);
        _acceptedClients.remove(socket);
        _clientLineSubs.remove(subscription);
      },
    );
    _clientLineSubs.add(subscription);
  }

  StreamSubscription<List<int>> _attachLineReader({
    required Socket socket,
    required void Function(String line) onLine,
    required void Function(Object error, StackTrace stackTrace) onError,
    required void Function() onDone,
    bool cancelOnError = false,
  }) {
    final buffer = BytesBuilder(copy: false);
    bool oversized = false;

    return socket.listen(
      (chunk) {
        for (int i = 0; i < chunk.length; i++) {
          final byte = chunk[i];
          if (byte == 0x0A) {
            if (oversized) {
              logger.warning(
                _logTag,
                'Dropping oversized IPC frame exceeding $maxFrameBytes bytes.',
              );
              oversized = false;
              buffer.clear();
            } else if (buffer.isNotEmpty) {
              final raw = buffer.takeBytes();
              try {
                final trimmed = utf8.decode(raw).trim();
                if (trimmed.isNotEmpty) {
                  onLine(trimmed);
                }
              } catch (e, st) {
                logger.warning(
                  _logTag,
                  'Ignoring non-UTF8 IPC frame',
                  error: e,
                  stackTrace: st,
                );
              }
            }
          } else if (!oversized) {
            if (buffer.length + 1 > maxFrameBytes) {
              buffer.clear();
              oversized = true;
            } else {
              buffer.addByte(byte);
            }
          }
        }
      },
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  TunnerIpcEvent? _decodeEvent(String jsonLine) {
    try {
      final decoded = jsonDecode(jsonLine);
      if (decoded is! Map<String, dynamic>) {
        logger.warning(_logTag, 'Ignoring non-object IPC payload frame.');
        return null;
      }
      return TunnerIpcEvent.fromJson(decoded);
    } catch (e, st) {
      logger.warning(
        _logTag,
        'Ignoring malformed JSON IPC frame',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  void _handleServerJsonLine(Socket socket, String jsonLine) {
    if (_isClosed || _eventsController.isClosed) return;
    final event = _decodeEvent(jsonLine);
    if (event == null) return;

    final expectedToken = _activeServerAuthToken;
    if (expectedToken != null && !_authenticatedClients.contains(socket)) {
      if (event.event != authEventName) {
        logger.warning(
          _logTag,
          'Rejected unauthenticated IPC event "${event.event}"; closing client.',
        );
        _rejectAndCloseServerClient(socket, sendError: true);
        return;
      }
      final presented = event.payload['token'];
      if (presented is! String ||
          !_constantTimeEquals(presented, expectedToken)) {
        logger.warning(
          _logTag,
          'Rejected IPC client with invalid authentication token.',
        );
        _rejectAndCloseServerClient(socket, sendError: true);
        return;
      }

      _pendingAuthTimers.remove(socket)?.cancel();
      _authenticatedClients.add(socket);
      _writeEnvelope(
        socket,
        TunnerIpcEvent.now(
          event: authAckEventName,
          payload: const {'ok': true},
        ),
      );
      return;
    }

    if (event.event == authEventName) {
      return;
    }

    _eventsController.add(event);
  }

  void _rejectAndCloseServerClient(Socket socket, {required bool sendError}) {
    _pendingAuthTimers.remove(socket)?.cancel();
    _authenticatedClients.remove(socket);
    _acceptedClients.remove(socket);
    if (sendError) {
      try {
        _writeEnvelope(
          socket,
          TunnerIpcEvent.now(
            event: authErrorEventName,
            payload: const {'ok': false, 'reason': 'unauthorized'},
          ),
        );
      } catch (_) {}
    }
    socket.destroy();
  }

  void _writeEnvelope(Socket socket, TunnerIpcEvent envelope) {
    final encoded = '${jsonEncode(envelope.toJson())}\n';
    socket.add(utf8.encode(encoded));
  }

  /// Attempts to connect to a local Tunner GUI IPC server on `127.0.0.1:[port]`.
  ///
  /// When [authToken] (or the constructor `authToken`) is non-empty, performs
  /// the `ipc.auth` handshake before completing. Returns `true` if connected
  /// (and authenticated). If no server is listening or authentication fails,
  /// logs a warning to [logger] (`stderr`) and returns `false` without throwing.
  Future<bool> connect({
    required int port,
    String? authToken,
    Duration timeout = defaultConnectTimeout,
  }) async {
    if (_isClosed) {
      return false;
    }
    if (port <= 0 || port > 65535) {
      logger.warning(
        _logTag,
        'Invalid IPC port $port; continuing in headless mode without IPC.',
      );
      return false;
    }

    await disconnectClient();

    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: timeout,
      );
      if (_isClosed) {
        socket.destroy();
        return false;
      }

      _clientSocket = socket;
      _connectedPort = port;

      final resolvedToken = (authToken ?? this.authToken)?.trim();
      final requiresHandshake =
          resolvedToken != null && resolvedToken.isNotEmpty;
      final authCompleter = requiresHandshake ? Completer<bool>() : null;
      _clientAuthCompleter = authCompleter;

      _clientDrainSub = _attachLineReader(
        socket: socket,
        onLine: _handleClientJsonLine,
        onError: (Object error, StackTrace stackTrace) {
          logger.warning(
            _logTag,
            'IPC client socket error on 127.0.0.1:$port; detaching IPC bridge.',
            error: error,
            stackTrace: stackTrace,
          );
          _completeClientAuth(false);
          _detachDeadClientSocket();
        },
        onDone: () {
          _completeClientAuth(false);
          _detachDeadClientSocket();
        },
        cancelOnError: true,
      );

      if (requiresHandshake && authCompleter != null) {
        _writeEnvelope(
          socket,
          TunnerIpcEvent.now(
            event: authEventName,
            payload: {'token': resolvedToken},
          ),
        );
        final authed = await authCompleter.future.timeout(
          timeout,
          onTimeout: () => false,
        );
        _clientAuthCompleter = null;
        if (!authed) {
          logger.warning(
            _logTag,
            'IPC authentication handshake failed on 127.0.0.1:$port.',
          );
          await disconnectClient();
          return false;
        }
      }

      return true;
    } catch (e) {
      logger.warning(
        _logTag,
        'No Tunner GUI IPC listener reachable on 127.0.0.1:$port; '
        'continuing in headless mode ($e).',
      );
      _clientAuthCompleter = null;
      _clientSocket = null;
      _connectedPort = null;
      return false;
    }
  }

  void _handleClientJsonLine(String jsonLine) {
    if (_isClosed) return;
    final event = _decodeEvent(jsonLine);
    if (event == null) return;

    if (event.event == authAckEventName) {
      _completeClientAuth(event.payload['ok'] == true);
      return;
    }
    if (event.event == authErrorEventName) {
      _completeClientAuth(false);
      return;
    }

    if (!_eventsController.isClosed) {
      _eventsController.add(event);
    }
  }

  void _completeClientAuth(bool ok) {
    final completer = _clientAuthCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(ok);
    }
  }

  /// Emits a newline-delimited JSON event to the connected IPC server peer.
  ///
  /// Designed to match `McpIpcEventCallback`. When disconnected or if the peer
  /// closes unexpectedly, degrades silently without throwing.
  void emitEvent(String event, Map<String, dynamic> payload) {
    final socket = _clientSocket;
    if (_isClosed || socket == null) return;

    try {
      _writeEnvelope(
        socket,
        TunnerIpcEvent.now(event: event, payload: payload),
      );
    } catch (e, st) {
      logger.warning(
        _logTag,
        'Failed to write IPC event "$event"; detaching IPC bridge.',
        error: e,
        stackTrace: st,
      );
      _detachDeadClientSocket();
    }
  }

  /// Broadcasts a newline-delimited JSON event from the server to all
  /// authenticated connected clients.
  void broadcastEvent(String event, Map<String, dynamic> payload) {
    if (_isClosed || _authenticatedClients.isEmpty) return;
    final envelope = TunnerIpcEvent.now(event: event, payload: payload);
    final dead = <Socket>[];
    for (final client in List<Socket>.from(_authenticatedClients)) {
      try {
        _writeEnvelope(client, envelope);
      } catch (_) {
        dead.add(client);
      }
    }
    for (final client in dead) {
      _authenticatedClients.remove(client);
      _acceptedClients.remove(client);
      client.destroy();
    }
  }

  /// Flushes pending outbound bytes on the client socket when connected.
  Future<void> flush() async {
    final socket = _clientSocket;
    if (socket == null) return;
    try {
      await socket.flush();
    } catch (e) {
      logger.warning(
        _logTag,
        'Failed to flush IPC client socket; detaching IPC bridge ($e).',
      );
      _detachDeadClientSocket();
    }
  }

  /// Disconnects only the client socket while preserving any active server.
  Future<void> disconnectClient() async {
    _completeClientAuth(false);
    _clientAuthCompleter = null;

    final sub = _clientDrainSub;
    _clientDrainSub = null;
    await sub?.cancel();

    final socket = _clientSocket;
    _clientSocket = null;
    _connectedPort = null;
    if (socket != null) {
      try {
        await socket.flush();
      } catch (_) {
        // Ignore broken-pipe flush errors during teardown.
      }
      try {
        await socket.close();
      } catch (_) {
        socket.destroy();
      }
    }
  }

  void _detachDeadClientSocket() {
    final sub = _clientDrainSub;
    _clientDrainSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final socket = _clientSocket;
    _clientSocket = null;
    _connectedPort = null;
    socket?.destroy();
  }

  /// Closes both client and server sockets and releases all stream resources.
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;

    for (final timer in _pendingAuthTimers.values) {
      timer.cancel();
    }
    _pendingAuthTimers.clear();
    _authenticatedClients.clear();

    await _clientDrainSub?.cancel();
    _clientDrainSub = null;
    await disconnectClient();

    await _serverSub?.cancel();
    _serverSub = null;

    final subs = List<StreamSubscription<List<int>>>.from(_clientLineSubs);
    _clientLineSubs.clear();
    for (final sub in subs) {
      await sub.cancel();
    }

    final clients = List<Socket>.from(_acceptedClients);
    _acceptedClients.clear();
    for (final client in clients) {
      try {
        await client.close();
      } catch (_) {
        client.destroy();
      }
    }

    final server = _serverSocket;
    _serverSocket = null;
    if (server != null) {
      await server.close();
    }

    if (!_eventsController.isClosed) {
      await _eventsController.close();
    }
  }
}
