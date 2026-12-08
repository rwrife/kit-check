import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'local_database.g.dart';

class Kits extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  IntColumn get createdAtMs => integer()();

  @override
  Set<Column<Object>>? get primaryKey => {id};
}

class KitCategories extends Table {
  TextColumn get id => text()();

  TextColumn get kitId =>
      text().references(Kits, #id, onDelete: KeyAction.cascade)();

  TextColumn get name => text()();

  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>>? get primaryKey => {id};
}

class KitItems extends Table {
  TextColumn get id => text()();

  TextColumn get kitId =>
      text().references(Kits, #id, onDelete: KeyAction.cascade)();

  TextColumn get categoryId => text().nullable().references(
    KitCategories,
    #id,
    onDelete: KeyAction.setNull,
  )();

  TextColumn get name => text()();

  IntColumn get quantity => integer().nullable()();

  TextColumn get note => text().nullable()();

  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>>? get primaryKey => {id};
}

class Trips extends Table {
  TextColumn get id => text()();

  TextColumn get sourceKitId => text()();

  TextColumn get sourceKitName => text()();

  TextColumn get tripName => text()();

  TextColumn get tripNote => text().nullable()();

  IntColumn get startedOnMs => integer()();

  IntColumn get createdAtMs => integer()();

  @override
  Set<Column<Object>>? get primaryKey => {id};
}

class TripChecklistItems extends Table {
  TextColumn get tripId =>
      text().references(Trips, #id, onDelete: KeyAction.cascade)();

  TextColumn get itemId => text()();

  TextColumn get itemName => text()();

  IntColumn get quantity => integer().nullable()();

  TextColumn get note => text().nullable()();

  TextColumn get categoryName => text().nullable()();

  TextColumn get status => text()();

  TextColumn get omissionNote => text().nullable()();

  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>>? get primaryKey => {tripId, itemId};
}

LazyDatabase openLocalDatabaseFile(String path) {
  return LazyDatabase(() async {
    final file = File(path);
    await file.parent.create(recursive: true);
    return NativeDatabase.createInBackground(file);
  });
}

@DriftDatabase(
  tables: <Type>[Kits, KitCategories, KitItems, Trips, TripChecklistItems],
)
class LocalDatabase extends _$LocalDatabase {
  LocalDatabase(super.e);

  factory LocalDatabase.file(String path) {
    return LocalDatabase(openLocalDatabaseFile(path));
  }

  factory LocalDatabase.inMemory() {
    return LocalDatabase(NativeDatabase.memory());
  }

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createAcquisitionFlagTables();
      await _createTripSourceKitsTable();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(kits, kits.isArchived);
      }
      if (from < 3) {
        await m.createTable(trips);
        await m.createTable(tripChecklistItems);
      }
      if (from < 4) {
        await _createAcquisitionFlagTables();
        await _createTripSourceKitsTable();
        await customStatement('''
          INSERT INTO trip_source_kits (trip_id, kit_id, kit_name, sort_order)
          SELECT id, source_kit_id, source_kit_name, 0 FROM trips;
        ''');
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
      if ((details.versionBefore ?? 0) < 2) {
        await customStatement(
          'UPDATE kits SET is_archived = 0 WHERE is_archived IS NULL;',
        );

        Future<void> _createAcquisitionFlagTables() async {
          await customStatement('''
            CREATE TABLE kit_item_acquisition_flags (
              kit_id TEXT NOT NULL REFERENCES kits(id) ON DELETE CASCADE,
              item_id TEXT NOT NULL REFERENCES kit_items(id) ON DELETE CASCADE,
              PRIMARY KEY (kit_id, item_id)
            );
          ''');
          await customStatement('''
            CREATE TABLE trip_item_acquisition_flags (
              trip_id TEXT NOT NULL,
              item_id TEXT NOT NULL,
              PRIMARY KEY (trip_id, item_id),
              FOREIGN KEY (trip_id, item_id)
                REFERENCES trip_checklist_items(trip_id, item_id) ON DELETE CASCADE
            );
          ''');
        }

        Future<void> _createTripSourceKitsTable() async {
          await customStatement('''
            CREATE TABLE trip_source_kits (
              trip_id TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
              kit_id TEXT NOT NULL,
              kit_name TEXT NOT NULL,
              sort_order INTEGER NOT NULL,
              PRIMARY KEY (trip_id, kit_id),
              UNIQUE (trip_id, sort_order)
            );
          ''');
        }
      }
    },
  );
}
