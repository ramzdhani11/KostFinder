class UserModel {
  int? id;
  String name;
  String email;
  String password;
  String role; // 'user' atau 'admin'
  String? createdAt;

  UserModel({
    this.id,
    required this.name,
    required this.email,
    required this.password,
    this.role = 'user',
    this.createdAt,
  });

  /// Konversi dari Map (hasil query SQLite) ke UserModel
  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      email: map['email'] as String,
      password: map['password'] as String,
      role: map['role'] as String? ?? 'user',
      createdAt: map['created_at'] as String?,
    );
  }

  /// Konversi ke Map untuk disimpan ke SQLite
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'email': email,
      'password': password,
      'role': role,
      'created_at': createdAt ?? DateTime.now().toIso8601String(),
    };
  }

  bool get isAdmin => role == 'admin';

  @override
  String toString() =>
      'UserModel(id: $id, name: $name, email: $email, role: $role)';
}
