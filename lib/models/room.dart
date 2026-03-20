class Room {
  final int id;
  final int hotelId;
  final String number;
  final String type;
  final double price;
  final int floorNo;
  final String status; // available, occupied, maintenance

  const Room({
    required this.id,
    required this.hotelId,
    required this.number,
    required this.type,
    required this.price,
    required this.floorNo,
    required this.status,
  });

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      hotelId: (json['hotel_id'] ?? 0) as int,
      number: (json['number'] ?? '') as String,
      type: (json['type'] ?? '') as String,
      price: ((json['price'] ?? 0) as num).toDouble(),
      floorNo: (json['floor_no'] ?? 0) as int,
      status: (json['status'] ?? 'available') as String,
    );
  }

  Room copyWith({
    int? id,
    int? hotelId,
    String? number,
    String? type,
    double? price,
    int? floorNo,
    String? status,
  }) {
    return Room(
      id: id ?? this.id,
      hotelId: hotelId ?? this.hotelId,
      number: number ?? this.number,
      type: type ?? this.type,
      price: price ?? this.price,
      floorNo: floorNo ?? this.floorNo,
      status: status ?? this.status,
    );
  }
}
