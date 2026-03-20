import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/app_config.dart';
import '../models/chat_message.dart';
import '../services/reception_api.dart';
import 'session_store.dart';

class ReceptionChat extends ChangeNotifier {
  ReceptionChat._();

  static final ReceptionChat instance = ReceptionChat._();

  final Map<String, WebSocketChannel?> _channelsByRoom = {};
  final Map<String, StreamSubscription?> _subscriptionsByRoom = {};
  final Map<String, bool> _connectedByRoom = {};
  final Map<String, String?> _errorByRoom = {};

  final Map<String, List<ChatMessage>> _messagesByRoom = {};
  final Map<String, int> _unreadByRoom = {};
  final Map<String, int> _chatIdByRoom = {}; // room_number -> chat_id
  final Map<String, int> _roomIdByRoom = {}; // room_number -> room_id
  final Set<String> _activeRooms =
      {}; // Track rooms that have been connected to

  String? _activeRoom;
  final SessionStore _sessionStore = SessionStore();
  final ReceptionApi _api = ReceptionApi();

  bool isConnectedForRoom(String roomNumber) =>
      _connectedByRoom[roomNumber] ?? false;
  String? errorForRoom(String roomNumber) => _errorByRoom[roomNumber];

  bool get isConnected {
    // Return true if any room is connected
    return _connectedByRoom.values.any((v) => v);
  }

  String? get error {
    // Return first error found
    for (var err in _errorByRoom.values) {
      if (err != null) return err;
    }
    return null;
  }

  List<String> get rooms {
    // Include all active rooms (those with chats), even if they have no messages yet
    final allRooms = <String>{..._activeRooms, ..._messagesByRoom.keys};
    final keys = allRooms.toList();
    keys.sort((a, b) {
      final aLast = _messagesByRoom[a]?.lastOrNull?.timestamp;
      final bLast = _messagesByRoom[b]?.lastOrNull?.timestamp;
      if (aLast == null && bLast == null) return a.compareTo(b);
      if (aLast == null) return 1;
      if (bLast == null) return -1;
      return bLast.compareTo(aLast);
    });
    return keys;
  }

  List<ChatMessage> messagesForRoom(String roomNumber) {
    return List.unmodifiable(_messagesByRoom[roomNumber] ?? const []);
  }

  ChatMessage? lastMessageForRoom(String roomNumber) {
    final msgs = _messagesByRoom[roomNumber];
    if (msgs == null || msgs.isEmpty) return null;
    return msgs.last;
  }

  int unreadCount(String roomNumber) => _unreadByRoom[roomNumber] ?? 0;

  int? getRoomIdForRoomNumber(String roomNumber) => _roomIdByRoom[roomNumber];

  void setActiveRoom(String? roomNumber) {
    _activeRoom = roomNumber;
    if (roomNumber != null) {
      _unreadByRoom[roomNumber] = 0;
    }
    notifyListeners();
  }

  Future<void> _loadExistingMessages(String roomNumber, int chatId) async {
    try {
      final chatData = await _api.getChat(chatId);
      final messages = chatData['messages'] as List<dynamic>? ?? [];

      final messageList =
          _messagesByRoom.putIfAbsent(roomNumber, () => <ChatMessage>[]);

      // Initialize unread count for this room
      int unreadCount = 0;

      for (final msgData in messages) {
        if (msgData is Map<String, dynamic>) {
          final content = msgData['content'] as String?;
          final sender = msgData['sender'] as String?;
          // Check both possible timestamp field names (GORM uses CreatedAt, API might use created_at)
          final timestampStr = msgData['CreatedAt'] ??
              msgData['created_at'] ??
              msgData['timestamp'] as String?;
          // Check is_read field (can be is_read or IsRead)
          final isRead = msgData['is_read'] ?? msgData['IsRead'] ?? true;

          if (content != null && content.trim().isNotEmpty) {
            DateTime? timestamp;
            if (timestampStr != null) {
              final parsed = DateTime.tryParse(timestampStr.toString());
              // Convert UTC to local time if needed
              if (parsed != null) {
                timestamp = parsed.isUtc ? parsed.toLocal() : parsed;
              }
            }

            // Convert server sender format to local format
            String localSender = 'guest';
            if (sender == 'receptionist') {
              localSender = 'reception';
            } else if (sender == 'user') {
              localSender = 'guest';
            }

            // Count unread messages from guests (sender is 'user' or 'guest' and is_read is false)
            if ((sender == 'user' || sender == 'guest') && !(isRead == true)) {
              unreadCount++;
            }

            final message = ChatMessage(
              roomNumber: roomNumber,
              sender: localSender,
              content: content,
              timestamp: timestamp ?? DateTime.now(),
            );

            // Check for duplicate messages before adding
            final isDuplicate = messageList.any((existing) =>
                existing.content == message.content &&
                existing.sender == message.sender &&
                (existing.timestamp
                        .difference(message.timestamp)
                        .abs()
                        .inSeconds <
                    5));

            if (!isDuplicate) {
              messageList.add(message);
            }
          }
        }
      }

      // Sort messages by timestamp
      messageList.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      // Set initial unread count (only if room is not currently active)
      if (_activeRoom != roomNumber) {
        _unreadByRoom[roomNumber] = unreadCount;
      } else {
        // If room is active, reset unread count (user is viewing the chat)
        _unreadByRoom[roomNumber] = 0;
      }
    } catch (e) {
      print('Failed to load existing messages: $e');
      // Don't fail the connection if loading existing messages fails
    }
  }

  Future<void> connectToRoom(String roomNumber,
      {required int chatId, required int roomId}) async {
    // Disconnect if already connected
    if (_channelsByRoom[roomNumber] != null) {
      disconnectFromRoom(roomNumber);
    }

    _chatIdByRoom[roomNumber] = chatId;
    _roomIdByRoom[roomNumber] = roomId;

    try {
      _errorByRoom[roomNumber] = null;
      _connectedByRoom[roomNumber] = false;
      notifyListeners();

      final session = await _sessionStore.read();
      if (session == null || session.token.isEmpty) {
        _errorByRoom[roomNumber] = 'Not authenticated';
        notifyListeners();
        return;
      }

      // Mark room as active before loading messages
      _activeRooms.add(roomNumber);

      // Load existing messages before setting up WebSocket
      await _loadExistingMessages(roomNumber, chatId);

      // Notify listeners after loading messages so UI updates
      notifyListeners();

      // Use the configured WebSocket URL and append qfvmuery parameters
      final baseWsUrl = AppConfig.instance.wsUrl.trim();

      // Build query parameters
      final queryParams = {
        'chat_id': chatId.toString(),
        'room_id': roomId.toString(),
        'token': session.token,
      };

      // Parse the base URL and add query parameters
      final uri = Uri.parse(baseWsUrl);
      final wsUrl = uri.replace(queryParameters: {
        ...uri.queryParameters,
        ...queryParams,
      });

      // Debug: print the constructed URL
      print('Connecting to WebSocket: ${wsUrl.toString()}');

      final channel = WebSocketChannel.connect(wsUrl);
      _channelsByRoom[roomNumber] = channel;

      // Mark room as active and optimistically set connection status
      _activeRooms.add(roomNumber);
      _connectedByRoom[roomNumber] = true;
      _errorByRoom[roomNumber] = null;
      notifyListeners();

      final sub = channel.stream.listen(
        (raw) {
          _connectedByRoom[roomNumber] = true;
          _errorByRoom[roomNumber] = null;

          // Debug: log raw message
          print('Reception received raw message for room $roomNumber: $raw');

          final msg = _parseIncoming(raw, roomNumber);
          if (msg == null) {
            print('Reception: parsed message is null, skipping');
            // Still notify listeners to update connection status
            notifyListeners();
            return;
          }

          print(
              'Reception: parsed message - sender: ${msg.sender}, content: ${msg.content}');

          final list =
              _messagesByRoom.putIfAbsent(roomNumber, () => <ChatMessage>[]);

          // Check for duplicate messages before adding
          // This prevents duplicates when we receive our own messages back via WebSocket
          final isDuplicate = list.any((existing) =>
              existing.content == msg.content &&
              existing.sender == msg.sender &&
              (existing.timestamp.difference(msg.timestamp).abs().inSeconds <
                  5));

          if (!isDuplicate) {
            list.add(msg);
            
            // Ensure room is tracked in active rooms when message arrives
            _activeRooms.add(roomNumber);
            
            // Increment unread count only for messages from guests (not from reception)
            if (_activeRoom != roomNumber && msg.sender == 'guest') {
              _unreadByRoom[roomNumber] = (_unreadByRoom[roomNumber] ?? 0) + 1;
            }
          } else {
            print(
                'Reception: skipping duplicate message - sender: ${msg.sender}, content: ${msg.content}');
          }

          // Notify listeners after state is updated
          notifyListeners();
        },
        onError: (e) {
          _connectedByRoom[roomNumber] = false;
          _errorByRoom[roomNumber] = e.toString();
          notifyListeners();
        },
        onDone: () {
          _connectedByRoom[roomNumber] = false;
          notifyListeners();
        },
        cancelOnError: false,
      );

      _subscriptionsByRoom[roomNumber] = sub;
    } catch (e) {
      _connectedByRoom[roomNumber] = false;
      _errorByRoom[roomNumber] = e.toString();
      notifyListeners();
    }
  }

  void disconnectFromRoom(String roomNumber) {
    _subscriptionsByRoom[roomNumber]?.cancel();
    _subscriptionsByRoom[roomNumber] = null;
    _channelsByRoom[roomNumber]?.sink.close();
    _channelsByRoom[roomNumber] = null;
    _connectedByRoom[roomNumber] = false;
    _activeRooms.remove(roomNumber);
    notifyListeners();
  }

  void disconnect() {
    // Disconnect all rooms
    for (var room in _channelsByRoom.keys.toList()) {
      disconnectFromRoom(room);
    }
  }

  // Legacy method for backward compatibility - now does nothing
  void connect() {
    // No-op - use connectToRoom instead
  }

  Future<void> sendToRoom(String roomNumber, String content) async {
    final text = content.trim();
    if (text.isEmpty) return;

    final channel = _channelsByRoom[roomNumber];
    if (channel == null || !(_connectedByRoom[roomNumber] ?? false)) {
      throw Exception('Not connected to room $roomNumber');
    }

    final chatId = _chatIdByRoom[roomNumber];
    final roomId = _roomIdByRoom[roomNumber];
    final session = await _sessionStore.read();

    if (chatId == null || roomId == null || session == null) {
      throw Exception('Missing chat_id, room_id, or session');
    }

    // Use server's expected message format (minimal - server will fill in the rest)
    final message = {
      'type': 'message',
      'content': text,
    };

    final payload = jsonEncode(message);
    channel.sink.add(payload);

    // Optimistic append with local message format
    final localMsg = ChatMessage(
      roomNumber: roomNumber,
      sender: 'reception',
      content: text,
      timestamp: DateTime.now(),
    );
    final list = _messagesByRoom.putIfAbsent(roomNumber, () => <ChatMessage>[]);
    list.add(localMsg);
    notifyListeners();
  }

  ChatMessage? _parseIncoming(dynamic raw, String roomNumber) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is Map<String, dynamic>) {
        // Handle server message format
        final type = decoded['type'] as String?;
        final content = decoded['content'] as String?;
        final sender = decoded['sender'] as String?;
        final timestampStr = decoded['timestamp'] as String?;

        print(
            'Reception parsing: type=$type, sender=$sender, content=$content');

        // Skip join/leave messages
        if (type == 'join' || type == 'leave' || type == 'error') {
          print('Reception: skipping message type=$type');
          return null;
        }

        if (content != null && content.trim().isNotEmpty) {
          DateTime? timestamp;
          if (timestampStr != null) {
            final parsed = DateTime.tryParse(timestampStr);
            // Convert UTC to local time if needed
            if (parsed != null) {
              timestamp = parsed.isUtc ? parsed.toLocal() : parsed;
            }
          }

          // Convert server sender format to local format
          String localSender = 'guest';
          if (sender == 'receptionist') {
            localSender = 'reception';
          } else if (sender == 'user') {
            localSender = 'guest';
          }

          print('Reception: creating message with localSender=$localSender');

          return ChatMessage(
            roomNumber: roomNumber,
            sender: localSender,
            content: content,
            timestamp: timestamp ?? DateTime.now(),
          );
        } else {
          print('Reception: content is null or empty');
        }
      }
    } catch (e) {
      print('Reception: error parsing message: $e');
      // ignore and fall back
    }

    final text = raw.toString().trim();
    if (text.isEmpty) return null;

    return ChatMessage(
      roomNumber: roomNumber,
      sender: 'guest',
      content: text,
      timestamp: DateTime.now(),
    );
  }
}

extension<T> on List<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
