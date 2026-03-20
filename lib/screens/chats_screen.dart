import 'package:flutter/material.dart';

import '../services/reception_chat.dart';
import '../services/reception_api.dart';
import 'chat_room_screen.dart';

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _activeChats = [];
  List<Map<String, dynamic>> _checkedOutChats = [];

  @override
  void initState() {
    super.initState();
    _loadChats();
  }

  Future<void> _loadChats() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final api = ReceptionApi();

      // Fetch all chats (including checked-out) and rooms
      final allChats = await api.getAllChats();
      final rooms = await api.getRooms();

      // Create a mapping from room_id to room number
      final roomIdToNumber = <int, String>{};
      for (final room in rooms) {
        roomIdToNumber[room.id] = room.number;
      }

      // Separate active and checked-out chats
      final activeChats = <Map<String, dynamic>>[];
      final checkedOutChats = <Map<String, dynamic>>[];

      // Get currently connected rooms to avoid disconnecting unnecessarily
      final currentlyConnectedRooms = ReceptionChat.instance.rooms.toSet();

      // Filter to only active chats and connect to each chat room
      final newRooms = <String>{};
      
      for (final chat in allChats) {
        final status = chat['status'] ?? chat['Status'];
        // Only process active chats
        if (status != null && status.toString().toLowerCase() != 'active') {
          continue;
        }

        final isCheckedOut = chat['is_guest_checked_out'] == true;
        final chatId = chat['ID'] ?? chat['id'];
        final roomId = chat['room_id'] ?? chat['RoomID'];

        if (chatId != null && roomId != null) {
          final chatIdInt =
              chatId is int ? chatId : int.tryParse(chatId.toString());
          final roomIdInt =
              roomId is int ? roomId : int.tryParse(roomId.toString());

          if (chatIdInt != null && roomIdInt != null) {
            // Get the actual room number from the mapping, fallback to room_id if not found
            final roomNumber =
                roomIdToNumber[roomIdInt] ?? roomIdInt.toString();
            
            // Add room number to chat data for display
            final chatWithRoom = Map<String, dynamic>.from(chat);
            chatWithRoom['room_number'] = roomNumber;

            if (isCheckedOut) {
              checkedOutChats.add(chatWithRoom);
            } else {
              activeChats.add(chatWithRoom);
              newRooms.add(roomNumber);

              // Reconnect to ensure we're getting all messages
              // This will reload existing messages and reconnect WebSocket
              await ReceptionChat.instance.connectToRoom(
                roomNumber,
                chatId: chatIdInt,
                roomId: roomIdInt,
              );
            }
          }
        }
      }

      // Disconnect from rooms that no longer have active chats
      for (final room in currentlyConnectedRooms) {
        if (!newRooms.contains(room)) {
          ReceptionChat.instance.disconnectFromRoom(room);
        }
      }

      setState(() {
        _activeChats = activeChats;
        _checkedOutChats = checkedOutChats;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  int _getTotalUnreadCount() {
    final rooms = ReceptionChat.instance.rooms;
    int totalUnread = 0;
    for (final room in rooms) {
      totalUnread += ReceptionChat.instance.unreadCount(room);
    }
    return totalUnread;
  }

  Widget _buildTitleWithBadge(String title, int count) {
    if (count <= 0) {
      return Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w800),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFE63946),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count > 99 ? '99+' : count.toString(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: AnimatedBuilder(
          animation: ReceptionChat.instance,
          builder: (context, _) {
            return _buildTitleWithBadge('Chats', _getTotalUnreadCount());
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload Chats',
            onPressed: () {
              _loadChats();
            },
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: ReceptionChat.instance,
        builder: (context, _) {
          if (_isLoading) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (_error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline,
                        color: Color(0xFFE63946), size: 48),
                    const SizedBox(height: 12),
                    const Text(
                      'Error Loading Chats',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: Color(0xFF1A1A2E)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF6B7280)),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _loadChats,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (_activeChats.isEmpty && _checkedOutChats.isEmpty) {
            final err = ReceptionChat.instance.error;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.chat_bubble_outline,
                        color: Color(0xFF6B7280), size: 32),
                    const SizedBox(height: 10),
                    Text(
                      err == null
                          ? 'No messages yet. Waiting for guests…'
                          : 'Chat error: $err',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF6B7280)),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _loadChats,
                      child: const Text('Reconnect'),
                    ),
                  ],
                ),
              ),
            );
          }

          // Build list items
          final items = <Widget>[];
          
          // Active chats section
          if (_activeChats.isNotEmpty) {
            for (final chat in _activeChats) {
              final roomNumber = chat['room_number']?.toString() ?? '--';
              final last = ReceptionChat.instance.lastMessageForRoom(roomNumber);
              final unread = ReceptionChat.instance.unreadCount(roomNumber);
              final hasUnread = unread > 0;

              items.add(
                Card(
                  color: hasUnread ? const Color(0xFFE3F2FD) : null,
                  elevation: hasUnread ? 2 : 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: hasUnread
                        ? const BorderSide(
                            color: Color(0xFF2196F3),
                            width: 2,
                          )
                        : BorderSide.none,
                  ),
                  child: ListTile(
                    onTap: () {
                      final roomId = chat['room_id'] ?? chat['RoomID'];
                      final roomIdInt = roomId is int
                          ? roomId
                          : int.tryParse(roomId.toString());
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatRoomScreen(
                            roomNumber: roomNumber,
                            roomId: roomIdInt,
                          ),
                        ),
                      );
                    },
                    leading: CircleAvatar(
                      backgroundColor: hasUnread
                          ? const Color(0xFF2196F3).withOpacity(0.2)
                          : const Color(0xFF0E3A6A).withOpacity(0.12),
                      foregroundColor: hasUnread
                          ? const Color(0xFF2196F3)
                          : const Color(0xFF0E3A6A),
                      child: const Icon(Icons.hotel),
                    ),
                    title: Text(
                      roomNumber == '--' ? 'Lobby' : 'Room $roomNumber',
                      style: TextStyle(
                        fontWeight:
                            hasUnread ? FontWeight.w900 : FontWeight.w800,
                        color: const Color(0xFF1A1A2E),
                      ),
                    ),
                    subtitle: Text(
                      last?.content ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasUnread
                            ? const Color(0xFF424242)
                            : const Color(0xFF6B7280),
                        fontWeight:
                            hasUnread ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    trailing: hasUnread
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE63946),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              unread.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          )
                        : const Icon(Icons.chevron_right,
                            color: Color(0xFF6B7280)),
                  ),
                ),
              );
            }
          }

          // Separator for checked-out chats
          if (_activeChats.isNotEmpty && _checkedOutChats.isNotEmpty) {
            items.add(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Divider(
                        thickness: 1,
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Checked Out',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Divider(
                        thickness: 1,
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          // Checked-out chats section
          if (_checkedOutChats.isNotEmpty) {
            for (final chat in _checkedOutChats) {
              final roomNumber = chat['room_number']?.toString() ?? '--';
              final guestName = chat['guest_name']?.toString();
              final checkedOutAt = chat['checked_out_at']?.toString();
              
              // Get last message from chat messages if available
              // Messages are ordered DESC, so first one is the latest
              String? lastMessage;
              final messages = chat['messages'] ?? chat['Messages'];
              if (messages is List && messages.isNotEmpty) {
                final lastMsg = messages.first; // First is latest due to DESC order
                if (lastMsg is Map) {
                  lastMessage = lastMsg['content']?.toString() ?? 
                               lastMsg['Content']?.toString();
                }
              }

              items.add(
                Card(
                  color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.5),
                      width: 1,
                    ),
                  ),
                  child: ListTile(
                    onTap: () {
                      final roomId = chat['room_id'] ?? chat['RoomID'];
                      final roomIdInt = roomId is int
                          ? roomId
                          : int.tryParse(roomId.toString());
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatRoomScreen(
                            roomNumber: roomNumber,
                            roomId: roomIdInt,
                          ),
                        ),
                      );
                    },
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withOpacity(0.12),
                      foregroundColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                      child: const Icon(Icons.hotel_outlined),
                    ),
                    title: Text(
                      roomNumber == '--' ? 'Lobby' : 'Room $roomNumber',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (guestName != null && guestName.isNotEmpty)
                          Text(
                            guestName,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (lastMessage != null && lastMessage.isNotEmpty)
                          Text(
                            lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.7),
                              fontSize: 13,
                            ),
                          ),
                        if (checkedOutAt != null)
                          Text(
                            'Checked out',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.6),
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                      ],
                    ),
                    trailing: Icon(
                      Icons.chevron_right,
                      color: Theme.of(context).colorScheme.onSurfaceVariant.withOpacity(0.5),
                    ),
                  ),
                ),
              );
            }
          }

          return RefreshIndicator(
            onRefresh: _loadChats,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) => items[index],
            ),
          );
        },
      ),
    );
  }
}
