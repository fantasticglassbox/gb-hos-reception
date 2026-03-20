class Session {
  final String token;
  final String role;
  final int? hotelId;
  final String? name;

  const Session({
    required this.token,
    required this.role,
    required this.hotelId,
    required this.name,
  });

  factory Session.fromJson(Map<String, dynamic> json) {
    final hid = json['hotel_id'];
    int? hotelId;
    if (hid is int) hotelId = hid;
    if (hid is double) hotelId = hid.toInt();

    return Session(
      token: (json['token'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      hotelId: hotelId,
      name: json['name']?.toString(),
    );
  }
}
