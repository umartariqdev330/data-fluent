class User {
  final String id;
  final String email;
  final String name;
  final String role;
  final String businessName;
  final String industry;
  final String staffSize;
  final String location;
  final bool twoFactorEnabled;

  /// Can open the admin panel.
  final bool isStaff;

  const User({
    required this.id,
    required this.email,
    required this.name,
    this.role = '',
    this.businessName = '',
    this.industry = '',
    this.staffSize = '',
    this.location = '',
    this.twoFactorEnabled = false,
    this.isStaff = false,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    twoFactorEnabled: (json['two_factor_enabled'] as bool?) ?? false,
    isStaff: (json['is_staff'] as bool?) ?? false,
    id: json['_id'] as String,
    email: json['email'] as String,
    name: (json['name'] as String?) ?? '',
    role: (json['role'] as String?) ?? '',
    businessName: (json['business_name'] as String?) ?? '',
    industry: (json['industry'] as String?) ?? '',
    staffSize: (json['staff_size'] as String?) ?? '',
    location: (json['location'] as String?) ?? '',
  );

  String get displayName => name.isNotEmpty ? name : email;

  String get firstName => displayName.split(RegExp(r'\s+')).first;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

/// Editable profile fields (email is fixed).
class ProfileInput {
  final String name;
  final String role;
  final String businessName;
  final String industry;
  final String staffSize;
  final String location;

  const ProfileInput({
    required this.name,
    required this.role,
    required this.businessName,
    required this.industry,
    required this.staffSize,
    required this.location,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'role': role,
    'business_name': businessName,
    'industry': industry,
    'staff_size': staffSize,
    'location': location,
  };
}
