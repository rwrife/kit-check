import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kit_check/persistence/local_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  test('migrates schema v1 kits table to latest trip-enabled schema', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'kit-check-migration-',
    );
    final databasePath = p.join(tempDir.path, 'legacy.sqlite');

    final legacy = sqlite.sqlite3.open(databasePath);
    legacy.execute('PRAGMA foreign_keys = ON;');
    legacy.execute('''
      CREATE TABLE kits (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        created_at_ms INTEGER NOT NULL
      );
    ''');
    legacy.execute('''
      CREATE TABLE kit_categories (
        id TEXT NOT NULL PRIMARY KEY,
        kit_id TEXT NOT NULL REFERENCES kits(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL
      );
    ''');
    legacy.execute('''
      CREATE TABLE kit_items (
        id TEXT NOT NULL PRIMARY KEY,
        kit_id TEXT NOT NULL REFERENCES kits(id) ON DELETE CASCADE,
        category_id TEXT NULL REFERENCES kit_categories(id) ON DELETE SET NULL,
        name TEXT NOT NULL,
        quantity INTEGER NULL,
        note TEXT NULL,
        sort_order INTEGER NOT NULL
      );
    ''');
    legacy.execute(
      "INSERT INTO kits (id, name, created_at_ms) VALUES ('kit-1', 'Legacy Kit', 123456);",
    );
    legacy.execute('PRAGMA user_version = 1;');
    legacy.close();

    final database = LocalDatabase.file(databasePath);

    final kitsTableInfo = await database
        .customSelect('PRAGMA table_info(kits);')
        .get();
    final hasArchiveColumn = kitsTableInfo.any(
      (row) => row.data['name'] == 'is_archived',
    );

    final tripsTableInfo = await database
        .customSelect('PRAGMA table_info(trips);')
        .get();
    final tripChecklistTableInfo = await database
        .customSelect('PRAGMA table_info(trip_checklist_items);')
        .get();
    final kitAcquisitionTableInfo = await database
        .customSelect('PRAGMA table_info(kit_item_acquisition_flags);')
        .get();
    final tripAcquisitionTableInfo = await database
        .customSelect('PRAGMA table_info(trip_item_acquisition_flags);')
        .get();
    final tripSourceKitsTableInfo = await database
        .customSelect('PRAGMA table_info(trip_source_kits);')
        .get();

    expect(hasArchiveColumn, isTrue);
    expect(tripsTableInfo, isNotEmpty);
    expect(tripChecklistTableInfo, isNotEmpty);
    expect(kitAcquisitionTableInfo, isNotEmpty);
    expect(tripAcquisitionTableInfo, isNotEmpty);
    expect(tripSourceKitsTableInfo, isNotEmpty);

    final kits = await database.select(database.kits).get();
    expect(kits, hasLength(1));
    expect(kits.single.name, 'Legacy Kit');
    expect(kits.single.isArchived, isFalse);

    await database.close();
    await tempDir.delete(recursive: true);
  });

  test(
    'backfills legacy trip source-kit references during v3 migration',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'kit-check-migration-v3-',
      );
      final databasePath = p.join(tempDir.path, 'legacy.sqlite');
      final legacy = sqlite.sqlite3.open(databasePath);
      legacy.execute('PRAGMA foreign_keys = ON;');
      legacy.execute('''
      CREATE TABLE kits (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL
      );
    ''');
      legacy.execute('''
      CREATE TABLE kit_categories (
        id TEXT NOT NULL PRIMARY KEY,
        kit_id TEXT NOT NULL REFERENCES kits(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL
      );
    ''');
      legacy.execute('''
      CREATE TABLE kit_items (
        id TEXT NOT NULL PRIMARY KEY,
        kit_id TEXT NOT NULL REFERENCES kits(id) ON DELETE CASCADE,
        category_id TEXT NULL REFERENCES kit_categories(id) ON DELETE SET NULL,
        name TEXT NOT NULL,
        quantity INTEGER NULL,
        note TEXT NULL,
        sort_order INTEGER NOT NULL
      );
    ''');
      legacy.execute('''
      CREATE TABLE trips (
        id TEXT NOT NULL PRIMARY KEY,
        source_kit_id TEXT NOT NULL,
        source_kit_name TEXT NOT NULL,
        trip_name TEXT NOT NULL,
        trip_note TEXT NULL,
        started_on_ms INTEGER NOT NULL,
        created_at_ms INTEGER NOT NULL
      );
    ''');
      legacy.execute('''
      CREATE TABLE trip_checklist_items (
        trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
        item_id TEXT NOT NULL,
        item_name TEXT NOT NULL,
        quantity INTEGER NULL,
        note TEXT NULL,
        category_name TEXT NULL,
        status TEXT NOT NULL,
        omission_note TEXT NULL,
        sort_order INTEGER NOT NULL,
        PRIMARY KEY (trip_id, item_id)
      );
    ''');
      legacy.execute('''
      INSERT INTO trips (
        id, source_kit_id, source_kit_name, trip_name,
        trip_note, started_on_ms, created_at_ms
      ) VALUES ('trip-1', 'kit-1', 'Legacy Kit', 'Legacy Trip', NULL, 1, 2);
    ''');
      legacy.execute('PRAGMA user_version = 3;');
      legacy.close();

      final database = LocalDatabase.file(databasePath);
      final sourceKits = await database
          .customSelect('SELECT kit_id, kit_name FROM trip_source_kits')
          .get();

      expect(sourceKits, hasLength(1));
      expect(sourceKits.single.read<String>('kit_id'), 'kit-1');
      expect(sourceKits.single.read<String>('kit_name'), 'Legacy Kit');

      await database.close();
      await tempDir.delete(recursive: true);
    },
  );
}
