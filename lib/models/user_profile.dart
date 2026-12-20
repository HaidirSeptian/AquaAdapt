import '../core/utils/json_parsers.dart';

/// Model untuk tabel `public.profiles` (Profil Pembudidaya).
class UserProfile {
  final String id;
  final String fullName;
  final String farmName;
  final String phone;
  final String location;
  final DateTime createdAt;
  final DateTime updatedAt;

  const UserProfile({
    required this.id,
    required this.fullName,
    required this.farmName,
    this.phone = '',
    this.location = '',
    required this.createdAt,
    required this.updatedAt,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: PgJsonParsers.parseString(json['id']),
      fullName: PgJsonParsers.parseString(json['full_name']),
      farmName: PgJsonParsers.parseString(json['farm_name']),
      phone: PgJsonParsers.parseString(json['phone']),
      location: PgJsonParsers.parseString(json['location']),
      createdAt: PgJsonParsers.parseDateTime(json['created_at']),
      updatedAt: PgJsonParsers.parseDateTime(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'full_name': fullName,
      'farm_name': farmName,
      'phone': phone,
      'location': location,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  UserProfile copyWith({
    String? id,
    String? fullName,
    String? farmName,
    String? phone,
    String? location,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      farmName: farmName ?? this.farmName,
      phone: phone ?? this.phone,
      location: location ?? this.location,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserProfile &&
        other.id == id &&
        other.fullName == fullName &&
        other.farmName == farmName &&
        other.phone == phone &&
        other.location == location &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        fullName,
        farmName,
        phone,
        location,
        createdAt,
        updatedAt,
      );
}
