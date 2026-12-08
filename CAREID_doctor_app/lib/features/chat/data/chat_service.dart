import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/constants/api_constants.dart';
import '../../../core/services/session_service.dart';

enum ChatConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

enum ChatDeliveryState {
  sending,
  sent,
  delivered,
  read,
  failed,
}

class ChatMessageEvent {
  final String? id;
  final String? clientMessageId;
  final String conversationId;
  final String senderId;
  final String content;
  final DateTime timestamp;
  final ChatDeliveryState deliveryState;
  final Map<String, dynamic> raw;

  const ChatMessageEvent({
    this.id,
    this.clientMessageId,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.timestamp,
    this.deliveryState = ChatDeliveryState.sent,
    this.raw = const {},
  });

  factory ChatMessageEvent.fromMap(Map<String, dynamic> map) {
    final rawTs = map['createdAt'] ?? map['timestamp'];
    DateTime parsedTs = DateTime.now();
    if (rawTs is String) {
      parsedTs = DateTime.tryParse(rawTs) ?? parsedTs;
    }

    return ChatMessageEvent(
      id: map['id']?.toString() ?? map['_id']?.toString(),
      clientMessageId: map['clientMessageId']?.toString(),
      conversationId: map['conversationId']?.toString() ?? '',
      senderId:
          map['senderUserId']?.toString() ?? map['senderId']?.toString() ?? '',
      content: map['content']?.toString() ?? map['message']?.toString() ?? '',
      timestamp: parsedTs,
      deliveryState: _parseDeliveryState(map['status']?.toString()),
      raw: map,
    );
  }

  static ChatDeliveryState _parseDeliveryState(String? status) {
    switch (status?.toLowerCase()) {
      case 'delivered':
        return ChatDeliveryState.delivered;
      case 'read':
        return ChatDeliveryState.read;
      case 'failed':
        return ChatDeliveryState.failed;
      case 'sending':
        return ChatDeliveryState.sending;
      default:
        return ChatDeliveryState.sent;
    }
  }
}

class ChatReadReceiptEvent {
  final String conversationId;
  final String messageId;
  final String readBy;
  final DateTime readAt;

  const ChatReadReceiptEvent({
    required this.conversationId,
    required this.messageId,
    required this.readBy,
    required this.readAt,
  });

  factory ChatReadReceiptEvent.fromMap(Map<String, dynamic> map) {
    final rawTs = map['readAt'] ?? map['timestamp'];
    return ChatReadReceiptEvent(
      conversationId: map['conversationId']?.toString() ?? '',
      messageId: map['messageId']?.toString() ?? '',
      readBy:
          map['readerUserId']?.toString() ??
          map['readBy']?.toString() ??
          map['userId']?.toString() ??
          '',
      readAt: rawTs is String
          ? (DateTime.tryParse(rawTs) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

class ChatDeliveryStatusEvent {
  final String? messageId;
  final String? clientMessageId;
  final ChatDeliveryState state;
  final String? error;

  const ChatDeliveryStatusEvent({
    this.messageId,
    this.clientMessageId,
    required this.state,
    this.error,
  });
}

/// JWT-authenticated Socket.IO client connecting to the `/chat` namespace.
class ChatService {
  static final ChatService _instance = ChatService._internal();
  factory ChatService() => _instance;
  ChatService._internal();

  final SessionService _session = SessionService();

  io.Socket? _socket;
  ChatConnectionState _connectionState = ChatConnectionState.disconnected;

  final StreamController<ChatConnectionState> _connectionController =
      StreamController<ChatConnectionState>.broadcast();
  final StreamController<ChatMessageEvent> _messageController =
      StreamController<ChatMessageEvent>.broadcast();
  final StreamController<ChatReadReceiptEvent> _readReceiptController =
      StreamController<ChatReadReceiptEvent>.broadcast();
  final StreamController<ChatDeliveryStatusEvent> _deliveryController =
      StreamController<ChatDeliveryStatusEvent>.broadcast();
  final StreamController<Map<String, dynamic>> _unreadCountController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();

  ChatConnectionState get connectionState => _connectionState;
  bool get isConnected => _socket?.connected ?? false;

  Stream<ChatConnectionState> get connectionStream =>
      _connectionController.stream;
  Stream<ChatMessageEvent> get messageStream => _messageController.stream;
  Stream<ChatReadReceiptEvent> get readReceiptStream =>
      _readReceiptController.stream;
  Stream<ChatDeliveryStatusEvent> get deliveryStream =>
      _deliveryController.stream;
  Stream<Map<String, dynamic>> get unreadCountStream =>
      _unreadCountController.stream;
  Stream<String> get errorStream => _errorController.stream;

  String get _chatNamespaceUrl {
    final uri = Uri.parse(ApiConstants.baseUrl);
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portPart/chat';
  }

  /// Connects to the `/chat` Socket.IO namespace using the CareID JWT.
  Future<void> connect() async {
    if (_socket != null && _socket!.connected) return;

    final token = await _session.getAccessToken();
    if (token == null || token.isEmpty) {
      _updateConnectionState(ChatConnectionState.error);
      _errorController.add('Missing CareID authentication token.');
      return;
    }

    _updateConnectionState(ChatConnectionState.connecting);

    _socket?.dispose();
    _socket = io.io(
      _chatNamespaceUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(10)
          .setReconnectionDelay(1500)
          .setAuth({'token': token})
          .setExtraHeaders({'Authorization': 'Bearer $token'})
          .build(),
    );

    _registerListeners(_socket!);
    _socket!.connect();
  }

  void _registerListeners(io.Socket socket) {
    socket.onConnect((_) {
      _updateConnectionState(ChatConnectionState.connected);
    });

    socket.onDisconnect((_) {
      _updateConnectionState(ChatConnectionState.disconnected);
    });

    socket.onReconnectAttempt((_) {
      _updateConnectionState(ChatConnectionState.reconnecting);
    });

    socket.onReconnect((_) {
      _updateConnectionState(ChatConnectionState.connected);
    });

    socket.onConnectError((err) {
      _updateConnectionState(ChatConnectionState.error);
      _errorController.add('Chat connection error: $err');
    });

    socket.onError((err) {
      _updateConnectionState(ChatConnectionState.error);
      _errorController.add('Chat socket error: $err');
    });

    socket.on('message', (data) {
      if (data is Map) {
        _messageController.add(
          ChatMessageEvent.fromMap(Map<String, dynamic>.from(data)),
        );
      }
    });

    socket.on('message:received', (data) {
      if (data is Map) {
        _messageController.add(
          ChatMessageEvent.fromMap(Map<String, dynamic>.from(data)),
        );
      }
    });

    socket.on('new_message', (data) {
      if (data is Map) {
        _messageController.add(
          ChatMessageEvent.fromMap(Map<String, dynamic>.from(data)),
        );
      }
    });

    socket.on('message:read', (data) {
      if (data is Map) {
        _readReceiptController.add(
          ChatReadReceiptEvent.fromMap(Map<String, dynamic>.from(data)),
        );
      }
    });

    socket.on('messages_read', (data) {
      if (data is Map) {
        _readReceiptController.add(
          ChatReadReceiptEvent.fromMap(Map<String, dynamic>.from(data)),
        );
      }
    });

    socket.on('unread_count', (data) {
      if (data is Map) {
        _unreadCountController.add(Map<String, dynamic>.from(data));
      }
    });

    socket.on('message:delivered', (data) {
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        _deliveryController.add(
          ChatDeliveryStatusEvent(
            messageId: map['messageId']?.toString(),
            clientMessageId: map['clientMessageId']?.toString(),
            state: ChatDeliveryState.delivered,
          ),
        );
      }
    });
  }

  /// Joins a conversation room.
  void joinConversation(String conversationId) {
    if (!isConnected) return;
    _socket?.emit('join_conversation', {'conversationId': conversationId});
  }

  /// Leaves a conversation room.
  void leaveConversation(String conversationId) {
    if (!isConnected) return;
    _socket?.emit('conversation:leave', {'conversationId': conversationId});
  }

  /// Sends a chat message and emits delivery/error state updates.
  void sendMessage({
    required String conversationId,
    required String content,
    String? clientMessageId,
  }) {
    final localId =
        clientMessageId ?? DateTime.now().microsecondsSinceEpoch.toString();

    _deliveryController.add(
      ChatDeliveryStatusEvent(
        clientMessageId: localId,
        state: ChatDeliveryState.sending,
      ),
    );

    if (!isConnected) {
      _deliveryController.add(
        ChatDeliveryStatusEvent(
          clientMessageId: localId,
          state: ChatDeliveryState.failed,
          error: 'Socket is not connected.',
        ),
      );
      _errorController.add('Cannot send message while disconnected.');
      return;
    }

    _socket!.emitWithAck(
      'message:send',
      {
        'conversationId': conversationId,
        'content': content,
        'clientMessageId': localId,
      },
      ack: (response) {
        if (response is Map && response['error'] != null) {
          _deliveryController.add(
            ChatDeliveryStatusEvent(
              clientMessageId: localId,
              state: ChatDeliveryState.failed,
              error: response['error'].toString(),
            ),
          );
          _errorController.add(response['error'].toString());
        } else {
          final msgId = response is Map ? response['messageId']?.toString() : null;
          _deliveryController.add(
            ChatDeliveryStatusEvent(
              messageId: msgId,
              clientMessageId: localId,
              state: ChatDeliveryState.sent,
            ),
          );
        }
      },
    );
  }

  /// Emits a read receipt for a message in a conversation.
  void markAsRead({
    required String conversationId,
    required String messageId,
  }) {
    if (!isConnected) return;
    _socket?.emit('message:read', {
      'conversationId': conversationId,
      'messageId': messageId,
    });
  }

  void _updateConnectionState(ChatConnectionState state) {
    _connectionState = state;
    if (!_connectionController.isClosed) {
      _connectionController.add(state);
    }
  }

  void disconnect() {
    _socket?.disconnect();
    _updateConnectionState(ChatConnectionState.disconnected);
  }

  Future<void> dispose() async {
    try {
      _socket?.dispose();
    } catch (e) {
      debugPrint('ChatService.dispose error: $e');
    }
    _socket = null;
    await _connectionController.close();
    await _messageController.close();
    await _readReceiptController.close();
    await _deliveryController.close();
    await _errorController.close();
  }
}
