class ChatMessage {
  final String roomNumber;
  final String sender;
  final String content;
  final DateTime timestamp;

  const ChatMessage({
    required this.roomNumber,
    required this.sender,
    required this.content,
    required this.timestamp,
  });

  bool get isFromReception => sender.toLowerCase() == 'reception';

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final tsRaw = json['timestamp'];
    final ts = tsRaw is String ? DateTime.tryParse(tsRaw) : null;

    return ChatMessage(
      roomNumber:
          (json['room_number'] ?? json['roomNumber'] ?? '--').toString(),
      sender: (json['sender'] ?? 'guest').toString(),
      content: (json['content'] ?? '').toString(),
      timestamp: ts ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'room_number': roomNumber,
      'sender': sender,
      'content': content,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
