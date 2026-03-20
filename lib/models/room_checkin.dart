class RoomCheckIn {
  final int id;
  final int hotelId;
  final int roomId;
  final String guestName;
  final String guestPhone;
  final String guestEmail;
  final String notes;
  final String status; // checked_in, checked_out, cancelled
  final DateTime checkedInAt;
  final DateTime? checkedOutAt;

  const RoomCheckIn({
    required this.id,
    required this.hotelId,
    required this.roomId,
    required this.guestName,
    required this.guestPhone,
    required this.guestEmail,
    required this.notes,
    required this.status,
    required this.checkedInAt,
    this.checkedOutAt,
  });

  factory RoomCheckIn.fromJson(Map<String, dynamic> json) {
    return RoomCheckIn(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      hotelId: (json['hotel_id'] ?? 0) as int,
      roomId: (json['room_id'] ?? 0) as int,
      guestName: (json['guest_name'] ?? '') as String,
      guestPhone: (json['guest_phone'] ?? '') as String,
      guestEmail: (json['guest_email'] ?? '') as String,
      notes: (json['notes'] ?? '') as String,
      status: (json['status'] ?? '') as String,
      checkedInAt: json['checked_in_at'] != null
          ? DateTime.parse(json['checked_in_at'] as String)
          : DateTime.now(),
      checkedOutAt: json['checked_out_at'] != null
          ? DateTime.parse(json['checked_out_at'] as String)
          : null,
    );
  }
}
