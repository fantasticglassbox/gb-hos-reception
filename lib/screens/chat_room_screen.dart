import 'package:flutter/material.dart';

import '../services/reception_chat.dart';
import '../services/reception_api.dart';

class ChatRoomScreen extends StatefulWidget {
  final String roomNumber;
  final int?
      roomId; // Optional room_id - if not provided, will try to parse from roomNumber

  const ChatRoomScreen({super.key, required this.roomNumber, this.roomId});

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _api = ReceptionApi();
  bool _isConnecting = true;
  String? _connectionError;

  @override
  void initState() {
    super.initState();
    ReceptionChat.instance.setActiveRoom(widget.roomNumber);
    _initializeChat();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  Future<void> _initializeChat() async {
    setState(() {
      _isConnecting = true;
      _connectionError = null;
    });

    try {
      // Get room_id - use provided, or try to get from ReceptionChat, or look up by room number
      int? roomId = widget.roomId ??
          ReceptionChat.instance.getRoomIdForRoomNumber(widget.roomNumber);

      // If still no roomId, try to look up the room by number
      if (roomId == null) {
        try {
          final rooms = await _api.getRooms();
          final room = rooms.firstWhere(
            (r) => r.number == widget.roomNumber,
            orElse: () => throw Exception('Room not found'),
          );
          roomId = room.id;
        } catch (e) {
          // If room lookup fails, try parsing roomNumber as ID (fallback for legacy)
          roomId = int.tryParse(widget.roomNumber);
          if (roomId == null || roomId == 0) {
            throw Exception('Invalid room ID or room number not found');
          }
        }
      }

      // Get or create chat
      Map<String, dynamic> chat;
      try {
        final chats = await _api.getChats(roomId: roomId);
        if (chats.isNotEmpty) {
          chat = chats.first;
        } else {
          chat = await _api.createChat(roomId);
        }
      } catch (e) {
        // If getting chats fails, try to create one
        chat = await _api.createChat(roomId);
      }

      final chatId = chat['ID'] ?? chat['id'];
      if (chatId == null) {
        throw Exception('Failed to get chat ID');
      }

      final chatIdInt =
          chatId is int ? chatId : int.tryParse(chatId.toString());
      if (chatIdInt == null) {
        throw Exception('Invalid chat ID format');
      }

      // Connect to websocket (this will reload existing messages)
      await ReceptionChat.instance.connectToRoom(
        widget.roomNumber,
        chatId: chatIdInt,
        roomId: roomId,
      );

      // Mark messages as read in the backend
      try {
        await _api.markMessagesAsRead(chatIdInt);
        // Reload messages after marking as read to reflect updated read status
        // Disconnect and reconnect to reload messages
        ReceptionChat.instance.disconnectFromRoom(widget.roomNumber);
        await ReceptionChat.instance.connectToRoom(
          widget.roomNumber,
          chatId: chatIdInt,
          roomId: roomId,
        );
      } catch (e) {
        // Log error but don't fail the chat connection if marking as read fails
        debugPrint('Failed to mark messages as read: $e');
      }

      setState(() {
        _isConnecting = false;
      });
    } catch (e) {
      setState(() {
        _isConnecting = false;
        _connectionError = e.toString();
      });
    }
  }

  Future<void> _reloadMessages() async {
    setState(() {
      _isConnecting = true;
    });

    try {
      // Get current chat ID and room ID from ReceptionChat
      final roomId = widget.roomId ??
          ReceptionChat.instance.getRoomIdForRoomNumber(widget.roomNumber);

      if (roomId == null) {
        // If we don't have room ID, reinitialize
        await _initializeChat();
        return;
      }

      // Get chat to ensure we have the latest chat ID
      Map<String, dynamic> chat;
      try {
        final chats = await _api.getChats(roomId: roomId);
        if (chats.isNotEmpty) {
          chat = chats.first;
        } else {
          // No chat exists, reinitialize
          await _initializeChat();
          return;
        }
      } catch (e) {
        // If getting chats fails, reinitialize
        await _initializeChat();
        return;
      }

      final chatId = chat['ID'] ?? chat['id'];
      if (chatId == null) {
        await _initializeChat();
        return;
      }

      final chatIdInt =
          chatId is int ? chatId : int.tryParse(chatId.toString());
      if (chatIdInt == null) {
        await _initializeChat();
        return;
      }

      // Reconnect to reload messages
      await ReceptionChat.instance.connectToRoom(
        widget.roomNumber,
        chatId: chatIdInt,
        roomId: roomId,
      );

      setState(() {
        _isConnecting = false;
      });
    } catch (e) {
      setState(() {
        _isConnecting = false;
        _connectionError = e.toString();
      });
    }
  }

  @override
  void dispose() {
    ReceptionChat.instance.setActiveRoom(null);
    ReceptionChat.instance.disconnectFromRoom(widget.roomNumber);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    try {
      await ReceptionChat.instance.sendToRoom(widget.roomNumber, text);
      _controller.clear();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send message: $e')),
        );
      }
    }
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDate = DateTime(dt.year, dt.month, dt.day);
    
    // Convert to local time if needed (handle UTC timestamps)
    final localDt = dt.isUtc ? dt.toLocal() : dt;
    final h = localDt.hour.toString().padLeft(2, '0');
    final m = localDt.minute.toString().padLeft(2, '0');
    
    // If message is from today, show only time
    if (messageDate == today) {
      return '$h:$m';
    }
    
    // If message is from yesterday
    final yesterday = today.subtract(const Duration(days: 1));
    if (messageDate == yesterday) {
      return 'Yesterday $h:$m';
    }
    
    // If message is from this week (within last 7 days)
    final weekAgo = today.subtract(const Duration(days: 7));
    if (messageDate.isAfter(weekAgo)) {
      final weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      final weekday = weekdays[localDt.weekday - 1];
      return '$weekday $h:$m';
    }
    
    // For older messages, show date and time
    final day = localDt.day.toString().padLeft(2, '0');
    final month = localDt.month.toString().padLeft(2, '0');
    final year = localDt.year;
    return '$day/$month/$year $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Room ${widget.roomNumber}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload Messages',
            onPressed: () {
              _reloadMessages();
            },
          ),
          AnimatedBuilder(
            animation: ReceptionChat.instance,
            builder: (context, _) {
              final connected = _isConnecting
                  ? false
                  : ReceptionChat.instance
                      .isConnectedForRoom(widget.roomNumber);
              final statusText = _isConnecting
                  ? 'Connecting...'
                  : (connected ? 'Online' : 'Offline');
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _isConnecting
                          ? const Color(0xFFFFB74D)
                          : (connected
                              ? const Color(0xFF06A77D)
                              : const Color(0xFF6B7280)),
                    ),
                  ),
                ),
              );
            },
          )
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: AnimatedBuilder(
              animation: ReceptionChat.instance,
              builder: (context, _) {
                if (_connectionError != null) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline,
                              color: Color(0xFFE63946), size: 48),
                          const SizedBox(height: 12),
                          Text(
                            'Connection Error',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: Color(0xFF1A1A2E)),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _connectionError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF6B7280)),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _initializeChat,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (_isConnecting) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final messages =
                    ReceptionChat.instance.messagesForRoom(widget.roomNumber);

                if (messages.isEmpty) {
                  return const Center(
                    child: Text(
                      'No messages yet',
                      style: TextStyle(color: Color(0xFF6B7280)),
                    ),
                  );
                }

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  // keeps view pinned during active chatting
                  if (_scrollController.hasClients) {
                    _scrollController.jumpTo(
                      _scrollController.position.maxScrollExtent,
                    );
                  }
                });

                return RefreshIndicator(
                  onRefresh: _reloadMessages,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final m = messages[index];
                      final isMe = m.isFromReception;

                      return Align(
                        alignment:
                            isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? const Color(0xFF0E3A6A)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.content,
                                style: TextStyle(
                                  color: isMe ? Colors.white : Colors.black87,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatTime(m.timestamp),
                                style: TextStyle(
                                  color: isMe
                                      ? Colors.white.withOpacity(0.75)
                                      : const Color(0xFF6B7280),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Reply to guest…',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _send,
                    child: const Icon(Icons.send),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
}
