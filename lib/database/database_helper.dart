import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:path/path.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

import '../models/user_model.dart';
import '../models/kos_model.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    if (kIsWeb) {
      // Inisialisasi khusus untuk Web
      var factory = databaseFactoryFfiWeb;
      return await factory.openDatabase(
        'kosfinder.db',
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
    } else {
      // Inisialisasi untuk Mobile/Desktop
      final dbPath = await getDatabasesPath();
      final path = join(dbPath, 'kosfinder.db');

      return await openDatabase(
        path,
        version: 3,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE kos ADD COLUMN image_url TEXT');
      } catch (_) {}
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE kos ADD COLUMN owner_phone TEXT');
      } catch (_) {}
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    // Tabel users
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT UNIQUE NOT NULL,
        password TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'user',
        created_at TEXT NOT NULL
      )
    ''');

    // Tabel kos
    await db.execute('''
      CREATE TABLE kos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        price TEXT NOT NULL,
        address TEXT NOT NULL,
        description TEXT,
        facilities TEXT,
        latitude REAL,
        longitude REAL,
        type TEXT NOT NULL DEFAULT 'Campur',
        rating REAL DEFAULT 0.0,
        created_at TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        image_url TEXT,
        owner_phone TEXT
      )
    ''');

    // Seed data awal
    await _seedData(db);
  }

  Future<void> _seedData(Database db) async {
    final now = DateTime.now().toIso8601String();

    // Akun admin default
    await db.insert('users', {
      'name': 'Admin KosFinder',
      'email': 'admin@kosfinder.com',
      'password': hashPassword('admin123'),
      'role': 'admin',
      'created_at': now,
    });

    // Akun user demo
    await db.insert('users', {
      'name': 'Andi Pratama',
      'email': 'user@kosfinder.com',
      'password': hashPassword('user123'),
      'role': 'user',
      'created_at': now,
    });
  }

  // ===================== UTILS =====================

  /// Hash password menggunakan SHA-256
  static String hashPassword(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  // ===================== USER CRUD =====================

  Future<int> insertUser(UserModel user) async {
    final db = await database;
    return await db.insert(
      'users',
      user.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<UserModel?> getUserByEmail(String email) async {
    final db = await database;
    final result = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [email],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return UserModel.fromMap(result.first);
  }

  Future<UserModel?> getUserById(int id) async {
    final db = await database;
    final result = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return UserModel.fromMap(result.first);
  }

  Future<int> updateUser(UserModel user) async {
    final db = await database;
    return await db.update(
      'users',
      user.toMap(),
      where: 'id = ?',
      whereArgs: [user.id],
    );
  }

  Future<List<UserModel>> getAllUsers() async {
    final db = await database;
    final result = await db.query('users', orderBy: 'created_at DESC');
    return result.map((map) => UserModel.fromMap(map)).toList();
  }

  Future<int> deleteUser(int id) async {
    final db = await database;
    return await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> getUserCount() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM users');
    return result.first['count'] as int? ?? 0;
  }

  Future<bool> isEmailExists(String email) async {
    final user = await getUserByEmail(email);
    return user != null;
  }

  // ===================== KOS CRUD =====================

  Future<int> insertKos(KosModel kos) async {
    final db = await database;
    return await db.insert(
      'kos',
      kos.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<KosModel>> getAllKos({String? searchQuery}) async {
    final db = await database;
    List<Map<String, dynamic>> result;

    if (searchQuery != null && searchQuery.isNotEmpty) {
      result = await db.query(
        'kos',
        where: 'name LIKE ?',
        whereArgs: ['%$searchQuery%'],
        orderBy: 'created_at DESC',
      );
    } else {
      result = await db.query('kos', orderBy: 'created_at DESC');
    }

    return result.map((map) => KosModel.fromMap(map)).toList();
  }

  Future<List<KosModel>> getActiveKos() async {
    final db = await database;
    final result = await db.query(
      'kos',
      where: 'is_active = ?',
      whereArgs: [1],
      orderBy: 'rating DESC',
    );
    return result.map((map) => KosModel.fromMap(map)).toList();
  }

  Future<KosModel?> getKosById(int id) async {
    final db = await database;
    final result = await db.query(
      'kos',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (result.isEmpty) return null;
    return KosModel.fromMap(result.first);
  }

  Future<int> updateKos(KosModel kos) async {
    final db = await database;
    return await db.update(
      'kos',
      kos.toMap(),
      where: 'id = ?',
      whereArgs: [kos.id],
    );
  }

  Future<int> deleteKos(int id) async {
    final db = await database;
    return await db.delete('kos', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> getKosCount() async {
    final db = await database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM kos');
    return result.first['count'] as int? ?? 0;
  }

  Future<int> getActiveKosCount() async {
    final db = await database;
    final result = await db.rawQuery(
        'SELECT COUNT(*) as count FROM kos WHERE is_active = 1');
    return result.first['count'] as int? ?? 0;
  }
}
