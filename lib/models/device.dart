class Device {
  final int id;
  final int hotelId;
  final String roomNumber;
  final String name;
  final String status;
  final String uuid;

  const Device({
    required this.id,
    required this.hotelId,
    required this.roomNumber,
    required this.name,
    required this.status,
    required this.uuid,
  });

  factory Device.fromJson(Map<String, dynamic> json) {
    return Device(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      hotelId: (json['hotel_id'] ?? 0) as int,
      roomNumber: (json['room_number'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      status: (json['status'] ?? '') as String,
      uuid: (json['uuid'] ?? '') as String,
    );
  }

  Device copyWith({
    int? id,
    int? hotelId,
    String? roomNumber,
    String? name,
    String? status,
    String? uuid,
  }) {
    return Device(
      id: id ?? this.id,
      hotelId: hotelId ?? this.hotelId,
      roomNumber: roomNumber ?? this.roomNumber,
      name: name ?? this.name,
      status: status ?? this.status,
      uuid: uuid ?? this.uuid,
    );
  }
}
