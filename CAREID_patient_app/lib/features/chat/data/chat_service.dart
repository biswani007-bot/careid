import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/network/api_constants.dart';
import '../../../core/session/session_manager.dart';

/// Connection lifecycle states for the CareID `/chat` Socket.IO client.
enum ChatConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

/// Delivery lifecycle states for an individual chat message.
enum ChatMessageStatus {
  sending,
  sent,
  delivered,
  read,
  failed,
}

/// JWT-authenticated Socket.IO client for real-time CareID `/chat`.
class ChatService {
  static final ChatService _instance = ChatService._internal();
  factory ChatService() => _instance;
  static ChatService get instance => _instance;

  ChatService._internal();

  final SessionManager _sessionManager = SessionManager.instance;

  io.Socket? _socket;
  ChatConnectionState _connectionState = ChatConnectionState.disconnected;

  final StreamController<ChatConnectionState> _connectionStateController =
      StreamController<ChatConnectionState>.broadcast();
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _deliveryStatusController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _readReceiptController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _unreadCountController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();

  ChatConnectionState get connectionState => _connectionState;
  bool get isConnected => _socket?.connected ?? false;

  Stream<ChatConnectionState> get connectionStateStream =>
      _connectionStateController.stream;
  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;
  Stream<Map<String, dynamic>> get deliveryStatusStream =>
      _deliveryStatusController.stream;
  Stream<Map<String, dynamic>> get readReceiptStream =>
      _readReceiptController.stream;
  Stream<Map<String, dynamic>> get unreadCountStream =>
      _unreadCountController.stream;
  Stream<String> get errorStream => _errorController.stream;

  String _resolveChatNamespaceUrl() {
    var base = ApiConstants.baseUrl;
    if (base.endsWith('/api/v1')) {
      base = base.substring(0, base.length - '/api/v1'.length);
    } else if (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    return '$base/chat';
  }

  void _setConnectionState(ChatConnectionState state) {
    _connectionState = state;
    if (!_connectionStateController.isClosed) {
      _connectionStateController.add(state);
    }
  }

  /// Connects to the `/chat` namespace using the current CareID JWT.
  void connect() {
    final token = _sessionManager.accessToken;
    if (token == null || token.isEmpty) {
      _setConnectionState(ChatConnectionState.error);
      _errorController.add('Missing CareID access token for chat connection.');
      return;
    }

    if (_socket != null && _socket!.connected) {
      return;
    }

    _socket?.dispose();
    _setConnectionState(ChatConnectionState.connecting);

    final url = _resolveChatNamespaceUrl();
    final socket = io.io(
      url,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(10)
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(10000)
          .setAuth({'token': token})
          .setExtraHeaders({'Authorization': 'Bearer $token'})
          .build(),
    );

    socket.onConnect((_) {
      _setConnectionState(ChatConnectionState.connected);
    });

    socket.onDisconnect((_) {
      _setConnectionState(ChatConnectionState.disconnected);
    });

    socket.onReconnectAttempt((_) {
      _setConnectionState(ChatConnectionState.reconnecting);
    });

    socket.onReconnect((_) {
      _setConnectionState(ChatConnectionState.connected);
    });

    socket.onConnectError((data) {
      _setConnectionState(ChatConnectionState.error);
      _errorController.add('Chat connection error: $data');
    });

    socket.onError((data) {
      _setConnectionState(ChatConnectionState.error);
      _errorController.add('Chat socket error: $data');
    });

    socket.on('message', (data) {
      if (data is Map) {
        _messageController.add(Map<String, dynamic>.from(data));
      }
    });

    socket.on('message:new', (data) {
      if (data is Map) {
        _messageController.add(Map<String, dynamic>.from(data));
      }
    });

    socket.on('new_message', (data) {
      if (data is Map) {
        _messageController.add(Map<String, dynamic>.from(data));
      }
    });

    socket.on('message:delivered', (data) {
      if (data is Map) {
        _deliveryStatusController.add({
          ...Map<String, dynamic>.from(data),
          'status': ChatMessageStatus.delivered.name,
        });
      }
    });

    socket.on('message:read', (data) {
      if (data is Map) {
        _readReceiptController.add({
          ...Map<String, dynamic>.from(data),
          'status': ChatMessageStatus.read.name,
        });
      }
    });

    socket.on('messages_read', (data) {
      if (data is Map) {
        _readReceiptController.add({
          ...Map<String, dynamic>.from(data),
          'status': ChatMessageStatus.read.name,
        });
      }
    });

    socket.on('unread_count', (data) {
      if (data is Map) {
        _unreadCountController.add(Map<String, dynamic>.from(data));
      }
    });

    socket.on('message:error', (data) {
      debugPrint('ChatService message:error: $data');
      _errorController.add('Message delivery failed: $data');
      if (data is Map) {
        _deliveryStatusController.add({
          ...Map<String, dynamic>.from(data),
          'status': ChatMessageStatus.failed.name,
        });
      }
    });

    _socket = socket;
    socket.connect();
  }

  /// Joins a chat room/conversation.
  void joinRoom(String roomId) {
    _socket?.emit('join_conversation', {'conversationId': roomId});
  }

  /// Joins a backend conversation room (`join_conversation`).
  void joinConversation(String conversationId) {
    _socket?.emit('join_conversation', {'conversationId': conversationId});
  }

  /// Leaves a chat room/conversation.
  void leaveRoom(String roomId) {
    _socket?.emit('room:leave', {'roomId': roomId});
  }

  /// Sends a chat message and emits a local `sending` state update.
  void sendMessage({
    required String roomId,
    required String content,
    String? clientMessageId,
    Map<String, dynamic>? metadata,
  }) {
    final msgId =
        clientMessageId ?? DateTime.now().microsecondsSinceEpoch.toString();

    if (_socket == null || !_socket!.connected) {
      _deliveryStatusController.add({
        'clientMessageId': msgId,
        'roomId': roomId,
        'status': ChatMessageStatus.failed.name,
      });
      _errorController.add('Cannot send message: chat socket is disconnected.');
      return;
    }

    _deliveryStatusController.add({
      'clientMessageId': msgId,
      'roomId': roomId,
      'status': ChatMessageStatus.sending.name,
    });

    _socket!.emitWithAck(
      'message:send',
      {
        'roomId': roomId,
        'content': content,
        'clientMessageId': msgId,
        if (metadata != null) 'metadata': metadata,
      },
      ack: (dynamic ackData) {
        _deliveryStatusController.add({
          'clientMessageId': msgId,
          'roomId': roomId,
          'status': ChatMessageStatus.sent.name,
          if (ackData is Map) ...Map<String, dynamic>.from(ackData),
        });
      },
    );
  }

  /// Emits a read receipt for a message in a room.
  void markAsRead({
    required String roomId,
    required String messageId,
  }) {
    if (_socket == null || !_socket!.connected) return;
    _socket!.emit('message:read', {
      'roomId': roomId,
      'messageId': messageId,
    });
  }

  /// Disconnects the Socket.IO client.
  void disconnect() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _setConnectionState(ChatConnectionState.disconnected);
  }

  /// Disposes the socket and closes all stream controllers.
  Future<void> dispose() async {
    disconnect();
    await _connectionStateController.close();
    await _messageController.close();
    await _deliveryStatusController.close();
    await _readReceiptController.close();
    await _errorController.close();
  }
}
