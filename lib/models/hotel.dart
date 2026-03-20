class Hotel {
  final int id;
  final String name;
  final String imageUrl;

  const Hotel({
    required this.id,
    required this.name,
    required this.imageUrl,
  });

  factory Hotel.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id'];
    int id = 0;
    if (idRaw is int) id = idRaw;
    if (idRaw is double) id = idRaw.toInt();
    if (idRaw is String) id = int.tryParse(idRaw) ?? 0;

    return Hotel(
      id: id,
      name: (json['name'] ?? '').toString(),
      imageUrl: (json['image_url'] ?? '').toString(),
    );
  }
}
