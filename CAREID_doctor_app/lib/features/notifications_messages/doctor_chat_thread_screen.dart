import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';
import '../chat/data/chat_service.dart';

class _UiDoctorMessage {
  final String id;
  final String? clientMessageId;
  final String? senderUserId;
  final String content;
  final bool isFromMe;
  final bool isRead;
  final DateTime createdAt;
  final bool isPending;
  final bool isFailed;

  const _UiDoctorMessage({
    required this.id,
    this.clientMessageId,
    this.senderUserId,
    required this.content,
    required this.isFromMe,
    required this.isRead,
    required this.createdAt,
    this.isPending = false,
    this.isFailed = false,
  });

  _UiDoctorMessage copyWith({bool? isRead}) {
    return _UiDoctorMessage(
      id: id,
      clientMessageId: clientMessageId,
      senderUserId: senderUserId,
      content: content,
      isFromMe: isFromMe,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      isPending: isPending,
      isFailed: isFailed,
    );
  }

  factory _UiDoctorMessage.fromBackend(DirectMessageModel m) {
    return _UiDoctorMessage(
      id: m.id,
      senderUserId: m.senderId,
      content: m.text,
      isFromMe: m.isFromMe,
      isRead: m.isRead,
      createdAt: DateTime.tryParse(m.timestamp)?.toLocal() ?? DateTime.now(),
    );
  }
}

class DoctorChatThreadScreen extends StatefulWidget {
  final String conversationId;
  final String patientName;
  final String? subject;

  const DoctorChatThreadScreen({
    super.key,
    required this.conversationId,
    required this.patientName,
    this.subject,
  });

  @override
  State<DoctorChatThreadScreen> createState() => _DoctorChatThreadScreenState();
}

class _DoctorChatThreadScreenState extends State<DoctorChatThreadScreen> {
  final MessagingService _messagingService = MessagingService();
  final ChatService _chatService = ChatService();
  final TextEditingController _composerController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<_UiDoctorMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  bool _isRealtimeOffline = false;
  String? _error;
  StreamSubscription<ChatMessageEvent>? _socketSub;
  StreamSubscription<ChatReadReceiptEvent>? _readSub;
  StreamSubscription<ChatConnectionState>? _connSub;
  String? _myUserId;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _initRealtime();
  }

  Future<void> _initRealtime() async {
    try {
      await _chatService.connect();
      _chatService.joinConversation(widget.conversationId);
      _connSub = _chatService.connectionStream.listen((state) {
        if (!mounted) return;
        setState(() {
          _isRealtimeOffline =
              state == ChatConnectionState.disconnected ||
              state == ChatConnectionState.error;
        });
        if (state == ChatConnectionState.connected) {
          _chatService.joinConversation(widget.conversationId);
        }
      });
      _socketSub = _chatService.messageStream.listen((event) {
        if (!mounted || event.conversationId != widget.conversationId) return;
        final rawRole = event.raw['senderRole']?.toString().toUpperCase() ?? '';
        final incoming = _UiDoctorMessage(
          id: event.id ?? 'ws-${event.timestamp.millisecondsSinceEpoch}',
          senderUserId: event.senderId,
          content: event.content,
          isFromMe: rawRole == 'DOCTOR',
          isRead: event.raw['isRead'] == true,
          createdAt: event.timestamp.toLocal(),
        );
        final alreadyExists = _messages.any((m) =>
            (incoming.id.isNotEmpty && m.id == incoming.id) ||
            (m.content == incoming.content &&
                m.isFromMe == incoming.isFromMe &&
                m.createdAt.difference(incoming.createdAt).abs().inSeconds <= 2));
        if (!alreadyExists) {
          setState(() {
            _messages = [..._messages, incoming];
          });
          _scrollToBottom();
          if (!incoming.isFromMe) {
            _messagingService.markAsRead(widget.conversationId);
          } else if (incoming.senderUserId != null &&
              incoming.senderUserId!.isNotEmpty) {
            _myUserId ??= incoming.senderUserId;
          }
        }
      });
      _readSub = _chatService.readReceiptStream.listen((event) {
        if (!mounted || event.conversationId != widget.conversationId) return;
        if (event.readBy.isNotEmpty &&
            _myUserId != null &&
            event.readBy == _myUserId) {
          return;
        }
        setState(() {
          _messages = _messages
              .map((m) => m.isFromMe && !m.isPending && !m.isFailed
                  ? m.copyWith(isRead: true)
                  : m)
              .toList();
        });
      });
    } catch (_) {}
  }

  Future<void> _loadMessages() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final fetched = await _messagingService.getMessages(widget.conversationId);
      await _messagingService.markAsRead(widget.conversationId);
      if (!mounted) return;
      final uiMessages = fetched.map(_UiDoctorMessage.fromBackend).toList();
      for (final m in uiMessages) {
        if (m.isFromMe &&
            m.senderUserId != null &&
            m.senderUserId!.isNotEmpty) {
          _myUserId ??= m.senderUserId;
          break;
        }
      }
      setState(() {
        _messages = uiMessages;
        _isLoading = false;
      });
      _scrollToBottom();
    } catch (e) {
      debugPrint('[DoctorChatThreadScreen] Failed to load messages: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load conversation. Please check your connection and tap Retry.';
        _isLoading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage({_UiDoctorMessage? failedRetry}) async {
    final text = (failedRetry?.content ?? _composerController.text).trim();
    if (text.isEmpty || _isSending) return;

    final clientMsgId = failedRetry?.clientMessageId ??
        'doc-${DateTime.now().microsecondsSinceEpoch}';
    final pendingId = failedRetry?.id ?? 'pending-$clientMsgId';

    if (failedRetry == null) {
      _composerController.clear();
    }

    final optimistic = _UiDoctorMessage(
      id: pendingId,
      clientMessageId: clientMsgId,
      content: text,
      isFromMe: true,
      isRead: false,
      createdAt: DateTime.now(),
      isPending: true,
      isFailed: false,
    );

    setState(() {
      _isSending = true;
      if (failedRetry != null) {
        _messages = _messages
            .map((m) => m.id == failedRetry.id ? optimistic : m)
            .toList();
      } else {
        _messages = [..._messages, optimistic];
      }
    });
    _scrollToBottom();

    try {
      final sent = await _messagingService.sendMessage(
        widget.conversationId,
        text,
        clientMessageId: clientMsgId,
      );
      if (!mounted) return;
      if (sent != null) {
        final confirmed = _UiDoctorMessage.fromBackend(sent);
        setState(() {
          _isSending = false;
          _messages = _messages
              .map((m) => m.id == pendingId ? confirmed : m)
              .where((m) => m.id == confirmed.id ? true : m.id != pendingId)
              .toList();
        });
      } else {
        await _loadMessages();
        setState(() => _isSending = false);
      }
      _scrollToBottom();
    } catch (e) {
      debugPrint('[DoctorChatThreadScreen] Send failed: $e');
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _messages = _messages
            .map((m) => m.id == pendingId
                ? _UiDoctorMessage(
                    id: pendingId,
                    clientMessageId: clientMsgId,
                    content: text,
                    isFromMe: true,
                    isRead: false,
                    createdAt: m.createdAt,
                    isPending: false,
                    isFailed: true,
                  )
                : m)
            .toList();
      });
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _formatDateHeader(DateTime dt) {
    final now = DateTime.now();
    if (_isSameDay(dt, now)) return 'Today';
    if (_isSameDay(dt, now.subtract(const Duration(days: 1)))) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _readSub?.cancel();
    _connSub?.cancel();
    _chatService.leaveConversation(widget.conversationId);
    _composerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFFE0F2FE),
              child: Text(
                widget.patientName.isNotEmpty
                    ? widget.patientName[0].toUpperCase()
                    : 'P',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0066CC),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.patientName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    (widget.subject != null && widget.subject!.isNotEmpty)
                        ? widget.subject!
                        : 'Clinical Consultation',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loadMessages,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh messages',
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isRealtimeOffline)
            Container(
              width: double.infinity,
              color: const Color(0xFFFEF3C7),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: const Row(
                children: [
                  Icon(Icons.wifi_off, size: 14, color: Color(0xFF92400E)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Reconnecting to live updates. You can still send or refresh.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: _buildBody()),
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 42, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF475569)),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadMessages,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No messages yet. Send a clinical message below to start the conversation.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadMessages,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        itemCount: _messages.length,
        itemBuilder: (context, index) {
          final msg = _messages[index];
          final showDate = index == 0 ||
              !_isSameDay(_messages[index - 1].createdAt, msg.createdAt);

          return Column(
            children: [
              if (showDate)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _formatDateHeader(msg.createdAt),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
              _buildBubble(msg),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBubble(_UiDoctorMessage msg) {
    final isMe = msg.isFromMe;
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: msg.isFailed ? () => _sendMessage(failedRetry: msg) : null,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
          decoration: BoxDecoration(
            color: msg.isFailed
                ? const Color(0xFFDC2626)
                : (isMe ? const Color(0xFF0066CC) : Colors.white),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMe ? 16 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 16),
            ),
            border: isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(
                msg.content,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  color: isMe ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    msg.isFailed
                        ? 'Failed · Tap to retry'
                        : _formatTime(msg.createdAt),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.8)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      msg.isFailed
                          ? Icons.error_outline
                          : msg.isPending
                              ? Icons.schedule
                              : msg.isRead
                                  ? Icons.done_all
                                  : Icons.done,
                      size: 13.5,
                      color: msg.isRead && !msg.isPending && !msg.isFailed
                          ? const Color(0xFF38BDF8)
                          : Colors.white.withValues(alpha: 0.85),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _composerController,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(),
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Write a message to ${widget.patientName}...',
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: const Color(0xFF0066CC),
              child: IconButton(
                onPressed: _isSending ? null : () => _sendMessage(),
                icon: _isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send, color: Colors.white, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
