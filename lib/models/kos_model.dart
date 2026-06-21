import 'dart:convert';

class KosModel {
  int? id;
  String name;
  String price;
  String address;
  String? description;
  List<String> facilities;
  double? latitude;
  double? longitude;
  String type; // 'Putra', 'Putri', 'Campur'
  double rating;
  String? createdAt;
  bool isActive;
  String? imageUrl;
  String? ownerPhone;

  KosModel({
    this.id,
    required this.name,
    required this.price,
    required this.address,
    this.description,
    this.facilities = const [],
    this.latitude,
    this.longitude,
    this.type = 'Campur',
    this.rating = 0.0,
    this.createdAt,
    this.isActive = true,
    this.imageUrl,
    this.ownerPhone,
  });

  /// Konversi dari Map (hasil query SQLite) ke KosModel
  factory KosModel.fromMap(Map<String, dynamic> map) {
    List<String> fac = [];
    if (map['facilities'] != null && (map['facilities'] as String).isNotEmpty) {
      try {
        fac = List<String>.from(json.decode(map['facilities']));
      } catch (_) {
        fac = [];
      }
    }
    return KosModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      price: map['price'] as String,
      address: map['address'] as String,
      description: map['description'] as String?,
      facilities: fac,
      latitude: map['latitude'] as double?,
      longitude: map['longitude'] as double?,
      type: map['type'] as String? ?? 'Campur',
      rating: (map['rating'] as num?)?.toDouble() ?? 0.0,
      createdAt: map['created_at'] as String?,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      imageUrl: map['image_url'] as String?,
      ownerPhone: map['owner_phone'] as String?,
    );
  }

  /// Konversi ke Map untuk disimpan ke SQLite
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'price': price,
      'address': address,
      'description': description ?? '',
      'facilities': json.encode(facilities),
      'latitude': latitude,
      'longitude': longitude,
      'type': type,
      'rating': rating,
      'created_at': createdAt ?? DateTime.now().toIso8601String(),
      'is_active': isActive ? 1 : 0,
      'image_url': imageUrl,
      'owner_phone': ownerPhone,
    };
  }

  @override
  String toString() =>
      'KosModel(id: $id, name: $name, price: $price, type: $type)';
}
