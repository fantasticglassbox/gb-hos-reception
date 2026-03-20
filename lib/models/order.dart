import 'room.dart';

class ModifierOption {
  final int id;
  final String name;
  final double priceDelta;

  const ModifierOption({
    required this.id,
    required this.name,
    required this.priceDelta,
  });

  factory ModifierOption.fromJson(Map<String, dynamic> json) {
    return ModifierOption(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      name: (json['name'] ?? '') as String,
      priceDelta: (json['price_delta'] is num)
          ? (json['price_delta'] as num).toDouble()
          : 0,
    );
  }
}

class MenuItem {
  final int id;
  final String name;
  final String? description;
  final double price;

  const MenuItem({
    required this.id,
    required this.name,
    this.description,
    required this.price,
  });

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    return MenuItem(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      name: (json['name'] ?? '') as String,
      description: json['description']?.toString(),
      price: (json['price'] is num) ? (json['price'] as num).toDouble() : 0,
    );
  }
}

class OrderItem {
  final int id;
  final int quantity;
  final double price;
  final String notes;
  final String? serviceName;
  final MenuItem? menuItem;
  final List<ModifierOption> modifierOptions;

  const OrderItem({
    required this.id,
    required this.quantity,
    required this.price,
    required this.notes,
    this.serviceName,
    this.menuItem,
    this.modifierOptions = const [],
  });

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final service = json['service'];
    String? serviceName;
    if (service is Map<String, dynamic>) {
      serviceName = service['name']?.toString();
    }

    MenuItem? menuItem;
    if (json['menu_item'] is Map<String, dynamic>) {
      menuItem = MenuItem.fromJson(json['menu_item'] as Map<String, dynamic>);
    }

    List<ModifierOption> modifierOptions = [];
    if (json['modifier_options'] is List) {
      modifierOptions = (json['modifier_options'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => ModifierOption.fromJson(e))
          .toList();
    }

    return OrderItem(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      quantity: (json['quantity'] ?? 0) as int,
      price: (json['price'] is num) ? (json['price'] as num).toDouble() : 0,
      notes: (json['notes'] ?? '') as String,
      serviceName: serviceName,
      menuItem: menuItem,
      modifierOptions: modifierOptions,
    );
  }
}

class Order {
  final int id;
  final int hotelId;
  final int roomId;
  final Room? room;
  final double totalAmount;
  final String status;
  final DateTime? createdAt;
  final List<OrderItem> items;

  const Order({
    required this.id,
    required this.hotelId,
    required this.roomId,
    this.room,
    required this.totalAmount,
    required this.status,
    required this.createdAt,
    required this.items,
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    final itemsJson = (json['items'] as List?) ?? const [];
    final createdAtRaw = json['CreatedAt'] ?? json['created_at'];

    DateTime? createdAt;
    if (createdAtRaw is String && createdAtRaw.isNotEmpty) {
      try {
        // Handle timezone format from server (e.g., "2025-12-30T02:53:10.611+07:00")
        // Normalize format if needed (replace space with T)
        String normalizedDate = createdAtRaw;
        if (normalizedDate.contains(' ') && !normalizedDate.contains('T')) {
          normalizedDate = normalizedDate.replaceFirst(' ', 'T');
        }
        // Parse the date - DateTime.parse handles ISO 8601 with timezone
        final parsed = DateTime.parse(normalizedDate);
        // Convert to local time if it's UTC, otherwise use as-is
        createdAt = parsed.isUtc ? parsed.toLocal() : parsed;
      } catch (e) {
        // Fallback: try parsing as-is
        createdAt = DateTime.tryParse(createdAtRaw);
      }
    }

    Room? room;
    if (json['room'] is Map<String, dynamic>) {
      room = Room.fromJson(json['room'] as Map<String, dynamic>);
    }

    return Order(
      id: (json['ID'] ?? json['id'] ?? 0) as int,
      hotelId: (json['hotel_id'] ?? 0) as int,
      roomId: (json['room_id'] ?? 0) as int,
      room: room,
      totalAmount: (json['total_amount'] is num)
          ? (json['total_amount'] as num).toDouble()
          : 0,
      status: (json['status'] ?? '') as String,
      createdAt: createdAt,
      items: itemsJson
          .whereType<Map<String, dynamic>>()
          .map(OrderItem.fromJson)
          .toList(),
    );
  }

  Order copyWith({
    String? status,
  }) {
    return Order(
      id: id,
      hotelId: hotelId,
      roomId: roomId,
      room: room,
      totalAmount: totalAmount,
      status: status ?? this.status,
      createdAt: createdAt,
      items: items,
    );
  }
}
