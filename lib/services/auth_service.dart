import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../models/user_model.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  static const String _keyUserId = 'logged_user_id';
  static const String _keyUserRole = 'logged_user_role';

  final DatabaseHelper _db = DatabaseHelper();

  // ===================== AUTH =====================

  /// Login: validasi email + password hash ke DB.
  /// Return UserModel jika berhasil, null jika gagal.
  Future<UserModel?> login(String email, String password) async {
    final hashedPassword = DatabaseHelper.hashPassword(password);
    final user = await _db.getUserByEmail(email.trim().toLowerCase());

    if (user == null) return null;
    if (user.password != hashedPassword) return null;

    // Simpan sesi ke SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyUserId, user.id!);
    await prefs.setString(_keyUserRole, user.role);

    return user;
  }

  /// Register: simpan user baru dengan role 'user' dan auto-login.
  /// Return UserModel jika berhasil, null jika email sudah terdaftar.
  Future<UserModel?> register(String name, String email, String password) async {
    final emailNormalized = email.trim().toLowerCase();

    final exists = await _db.isEmailExists(emailNormalized);
    if (exists) return null;

    final newUser = UserModel(
      name: name.trim(),
      email: emailNormalized,
      password: DatabaseHelper.hashPassword(password),
      role: 'user',
      createdAt: DateTime.now().toIso8601String(),
    );

    final id = await _db.insertUser(newUser);
    newUser.id = id;

    // Auto-login: simpan sesi langsung setelah register
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyUserId, id);
    await prefs.setString(_keyUserRole, 'user');

    return newUser;
  }

  /// Reset password untuk email tertentu jika ada di DB.
  /// Return true jika berhasil, false jika email tidak ditemukan.
  Future<bool> resetPassword(String email, String newPassword) async {
    final emailNormalized = email.trim().toLowerCase();
    final user = await _db.getUserByEmail(emailNormalized);
    if (user == null) return false;

    user.password = DatabaseHelper.hashPassword(newPassword);
    await _db.updateUser(user);
    return true;
  }

  /// Logout: hapus sesi dari SharedPreferences
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyUserRole);
  }

  // ===================== SESSION =====================

  /// Cek apakah ada sesi login aktif
  Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_keyUserId);
  }

  /// Dapatkan role user yang sedang login ('user' / 'admin' / null)
  Future<String?> getLoggedRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyUserRole);
  }

  /// Dapatkan ID user yang sedang login
  Future<int?> getLoggedUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyUserId);
  }

  /// Dapatkan data lengkap user yang sedang login
  Future<UserModel?> getCurrentUser() async {
    final id = await getLoggedUserId();
    if (id == null) return null;
    return await _db.getUserById(id);
  }

  /// Cek apakah user yang login adalah admin
  Future<bool> isAdmin() async {
    final role = await getLoggedRole();
    return role == 'admin';
  }
}
