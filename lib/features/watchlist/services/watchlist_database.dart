import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/watchlist_models.dart';

/// SQLite local persistence layer for Watchlist & Bird reference data,
/// replacing iOS SwiftData `ModelContainer` with offline-first relational tables.
class WatchlistDatabase {
  WatchlistDatabase._();
  static final WatchlistDatabase instance = WatchlistDatabase._();

  Database? _db;
  bool _seededBirds = false;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'skytrails_watchlist.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await createSchema(db);
      },
    );
    await _seedBirdsIfNeeded(_db!);
    return _db!;
  }

  /// Allows injecting an in-memory SQLite database in unit tests.
  void setTestDatabase(Database db) {
    _db = db;
    _seededBirds = true;
  }

  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS birds (
        bird_id TEXT PRIMARY KEY,
        common_name TEXT NOT NULL,
        scientific_name TEXT,
        static_image_name TEXT,
        image_url TEXT,
        family TEXT,
        order_name TEXT,
        description TEXT,
        conservation_status TEXT,
        migration_strategy TEXT,
        shape_id TEXT,
        size_category INTEGER,
        valid_months TEXT,
        ebird_species_code TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bird_shapes (
        bird_shape_id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        icon TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS watchlists (
        watchlist_id TEXT PRIMARY KEY,
        user_id TEXT,
        type TEXT NOT NULL,
        title TEXT,
        location TEXT,
        location_display_name TEXT,
        start_date TEXT,
        end_date TEXT,
        observed_count INTEGER DEFAULT 0,
        species_count INTEGER DEFAULT 0,
        cover_image_path TEXT,
        sync_status TEXT NOT NULL,
        last_synced_at TEXT,
        row_version INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS watchlist_entries (
        watchlist_entry_id TEXT PRIMARY KEY,
        watchlist_id TEXT NOT NULL,
        bird_id TEXT,
        nickname TEXT,
        status TEXT NOT NULL,
        notes TEXT,
        added_date TEXT NOT NULL,
        observation_date TEXT,
        to_observe_start_date TEXT,
        to_observe_end_date TEXT,
        observed_by TEXT,
        observed_by_user_id TEXT,
        lat REAL,
        lon REAL,
        location_display_name TEXT,
        priority INTEGER DEFAULT 0,
        notify_upcoming INTEGER DEFAULT 0,
        sync_status TEXT NOT NULL,
        last_synced_at TEXT,
        row_version INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS watchlist_rules (
        watchlist_rule_id TEXT PRIMARY KEY,
        watchlist_id TEXT NOT NULL,
        rule_type TEXT NOT NULL,
        lat REAL,
        lon REAL,
        radius_km REAL,
        start_date TEXT,
        end_date TEXT,
        shape_id TEXT,
        pattern_key TEXT,
        is_active INTEGER DEFAULT 1,
        priority INTEGER DEFAULT 0,
        sync_status TEXT NOT NULL,
        last_synced_at TEXT,
        row_version INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS watchlist_shares (
        watchlist_share_id TEXT PRIMARY KEY,
        watchlist_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        permission TEXT,
        shared_at TEXT,
        shared_by_user_id TEXT,
        sync_status TEXT NOT NULL,
        server_row_version INTEGER DEFAULT 0,
        last_synced_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS observed_bird_photos (
        observed_bird_photo_id TEXT PRIMARY KEY,
        watchlist_entry_id TEXT NOT NULL,
        image_path TEXT NOT NULL,
        storage_url TEXT,
        sync_status TEXT NOT NULL,
        last_synced_at TEXT,
        row_version INTEGER DEFAULT 0,
        captured_at TEXT,
        uploaded_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
  }

  Future<void> _seedBirdsIfNeeded(Database db) async {
    if (_seededBirds) return;
    _seededBirds = true;

    final existing = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM birds'),
        ) ??
        0;
    if (existing > 0) return;

    try {
      final raw = await rootBundle.loadString('assets/data/bird_database.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final batch = db.batch();

      final refData = decoded['reference_data'] as Map<String, dynamic>?;
      final shapes = (refData?['shapes'] ?? decoded['shapes']) as List<dynamic>? ?? [];
      for (final s in shapes.whereType<Map<String, dynamic>>()) {
        final shape = BirdShapeModel.fromMap({
          'bird_shape_id': s['id'] ?? s['bird_shape_id'],
          'name': s['name'],
          'icon': s['icon'],
        });
        if (shape.birdShapeId.isNotEmpty) {
          batch.insert(
            'bird_shapes',
            shape.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      final birds = decoded['birds'] as List<dynamic>? ?? [];
      for (final b in birds.whereType<Map<String, dynamic>>()) {
        final bird = BirdModel.fromMap({
          'bird_id': b['bird_id'] ?? b['id'],
          'common_name': b['commonName'] ?? b['common_name'],
          'scientific_name': b['scientificName'] ?? b['scientific_name'],
          'static_image_name': b['staticImageName'] ?? b['static_image_name'] ?? '',
          'image_url': b['imageUrl'] ?? b['image_url'],
          'family': b['family'],
          'order_name': b['order_name'],
          'description': b['descriptionText'] ?? b['description'],
          'conservation_status': b['conservation_status'] ?? b['rarityLevel'],
          'migration_strategy': b['migration_strategy'],
          'shape_id': b['shape_id'],
          'size_category': b['size_category'],
          'valid_months': b['validMonths'] ?? b['valid_months'],
          'ebird_species_code': b['ebird_species_code'] ?? b['species_code'],
        });
        if (bird.birdId.isNotEmpty) {
          batch.insert(
            'birds',
            bird.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      await batch.commit(noResult: true);
    } catch (_) {
      // If asset is unavailable in isolated unit tests, skip silently.
    }
  }
}
