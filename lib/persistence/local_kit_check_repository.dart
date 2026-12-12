import 'dart:math';

import 'package:drift/drift.dart';
import 'package:kit_check/domain/models.dart' as model;
import 'package:kit_check/persistence/kit_check_repository.dart';
import 'package:kit_check/persistence/local_database.dart';

class LocalDriftKitCheckRepository implements KitCheckRepository {
  LocalDriftKitCheckRepository(
    this._database, {
    String Function(String prefix)? idFactory,
    DateTime Function()? clock,
  }) : _idFactory = idFactory ?? _defaultIdFactory,
       _clock = clock ?? DateTime.now;

  final LocalDatabase _database;
  final String Function(String prefix) _idFactory;
  final DateTime Function() _clock;

  static final Random _random = Random.secure();

  static String _defaultIdFactory(String prefix) {
    final suffix = _random.nextInt(0x7fffffff).toRadixString(16);
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  Future<void> close() => _database.close();

  @override
  Future<void> clearAllData() async {
    await _database.transaction(() async {
      await _database.delete(_database.tripChecklistItems).go();
      await _database.delete(_database.trips).go();
      await _database.delete(_database.kitItems).go();
      await _database.delete(_database.kitCategories).go();
      await _database.delete(_database.kits).go();
    });
  }

  @override
  Future<model.KitTemplate> createKit(String name) async {
    final kit = model.KitTemplate(
      id: model.KitId(_idFactory('kit')),
      name: name,
    );
    await saveKit(kit);
    return kit;
  }

  @override
  Future<model.TripChecklistSnapshot> createTrip({
    required model.KitId kitId,
    required String tripName,
    String? tripNote,
    DateTime? startedOn,
  }) async {
    return createTripFromKits(
      kitIds: <model.KitId>[kitId],
      tripName: tripName,
      tripNote: tripNote,
      startedOn: startedOn,
    );
  }

  @override
  Future<model.TripChecklistSnapshot> createTripFromKits({
    required List<model.KitId> kitIds,
    required String tripName,
    String? tripNote,
    DateTime? startedOn,
  }) async {
    if (kitIds.isEmpty) {
      throw ArgumentError.value(
        kitIds,
        'kitIds',
        'At least one kit is required',
      );
    }
    if (kitIds.toSet().length != kitIds.length) {
      throw ArgumentError.value(
        kitIds,
        'kitIds',
        'Duplicate kits are not allowed',
      );
    }
    final kits = <model.KitTemplate>[];
    for (final id in kitIds) {
      final kit = await _loadKitById(id);
      if (kit == null) {
        throw StateError('Kit not found: ${id.value}');
      }
      kits.add(kit);
    }

    final trip = model.TripChecklistSnapshot.fromKitTemplates(
      id: model.TripId(_idFactory('trip')),
      kits: kits,
      tripName: tripName,
      tripNote: tripNote,
      startedOn: startedOn ?? _clock(),
    );
    await saveTrip(trip);
    return trip;
  }

  @override
  Future<void> deleteKit(model.KitId id) async {
    await (_database.delete(
      _database.kits,
    )..where((tbl) => tbl.id.equals(id.value))).go();
  }

  @override
  Future<void> deleteTrip(model.TripId id) async {
    await _database.transaction(() async {
      await (_database.delete(
        _database.tripChecklistItems,
      )..where((tbl) => tbl.tripId.equals(id.value))).go();
      await (_database.delete(
        _database.trips,
      )..where((tbl) => tbl.id.equals(id.value))).go();
    });
  }

  @override
  Future<model.KitTemplate> duplicateKit(model.KitId id, {String? name}) async {
    final source = await _loadKitById(id);
    if (source == null) {
      throw StateError('Kit not found: ${id.value}');
    }

    final newKitId = model.KitId(_idFactory('kit'));
    final categoryMap = <model.CategoryId, model.CategoryId>{};

    final duplicatedCategories = <model.KitCategory>[];
    for (final category in source.categories) {
      final newCategoryId = model.CategoryId(_idFactory('cat'));
      categoryMap[category.id] = newCategoryId;
      duplicatedCategories.add(
        model.KitCategory(
          id: newCategoryId,
          name: category.name,
          sortOrder: category.sortOrder,
        ),
      );
    }

    final duplicatedItems = source.items
        .map(
          (item) => model.KitItemTemplate(
            id: model.ItemId(_idFactory('item')),
            name: item.name,
            quantity: item.quantity,
            note: item.note,
            needsAcquire: item.needsAcquire,
            categoryId: item.categoryId == null
                ? null
                : categoryMap[item.categoryId!],
            sortOrder: item.sortOrder,
          ),
        )
        .toList(growable: false);

    final duplicated = model.KitTemplate(
      id: newKitId,
      name: name ?? '${source.name} Copy',
      categories: duplicatedCategories,
      items: duplicatedItems,
      isArchived: false,
    );

    await saveKit(duplicated);
    return duplicated;
  }

  @override
  Future<List<model.KitTemplate>> loadKits({
    bool includeArchived = true,
  }) async {
    final query = _database.select(_database.kits)
      ..orderBy(<OrderingTerm Function($KitsTable)>[
        (tbl) => OrderingTerm.asc(tbl.name.lower()),
        (tbl) => OrderingTerm.asc(tbl.id),
      ]);

    if (!includeArchived) {
      query.where((tbl) => tbl.isArchived.equals(false));
    }

    final kitRows = await query.get();
    return Future.wait(
      kitRows.map((row) => _loadKitGraph(row)),
      eagerError: true,
    );
  }

  @override
  Future<model.TripChecklistSnapshot?> loadTrip(model.TripId id) async {
    final row = await (_database.select(
      _database.trips,
    )..where((tbl) => tbl.id.equals(id.value))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return _loadTripGraph(row);
  }

  @override
  Future<List<model.TripChecklistSnapshot>> loadTrips() async {
    final rows =
        await (_database.select(_database.trips)
              ..orderBy(<OrderingTerm Function($TripsTable)>[
                (tbl) => OrderingTerm.desc(tbl.startedOnMs),
                (tbl) => OrderingTerm.asc(tbl.id),
              ]))
            .get();

    return Future.wait(rows.map(_loadTripGraph), eagerError: true);
  }

  @override
  Future<void> renameKit(model.KitId id, String name) async {
    final normalized = model.KitTemplate(id: id, name: name);
    final rows =
        await (_database.update(_database.kits)
              ..where((tbl) => tbl.id.equals(id.value)))
            .write(KitsCompanion(name: Value(normalized.name)));

    if (rows == 0) {
      throw StateError('Kit not found: ${id.value}');
    }
  }

  @override
  Future<void> saveKit(model.KitTemplate kit) async {
    final canonical = _canonicalizeKit(kit);

    await _database.transaction(() async {
      final existing = await (_database.select(
        _database.kits,
      )..where((tbl) => tbl.id.equals(canonical.id.value))).getSingleOrNull();

      await _database
          .into(_database.kits)
          .insertOnConflictUpdate(
            KitsCompanion.insert(
              id: canonical.id.value,
              name: canonical.name,
              isArchived: Value(canonical.isArchived),
              createdAtMs:
                  existing?.createdAtMs ?? _clock().millisecondsSinceEpoch,
            ),
          );

      await (_database.delete(
        _database.kitItems,
      )..where((tbl) => tbl.kitId.equals(canonical.id.value))).go();
      await (_database.delete(
        _database.kitCategories,
      )..where((tbl) => tbl.kitId.equals(canonical.id.value))).go();

      await _database.batch((batch) {
        batch.insertAll(
          _database.kitCategories,
          canonical.categories
              .map(
                (category) => KitCategoriesCompanion.insert(
                  id: category.id.value,
                  kitId: canonical.id.value,
                  name: category.name,
                  sortOrder: category.sortOrder,
                ),
              )
              .toList(growable: false),
        );

        batch.insertAll(
          _database.kitItems,
          canonical.items
              .map(
                (item) => KitItemsCompanion.insert(
                  id: item.id.value,
                  kitId: canonical.id.value,
                  name: item.name,
                  sortOrder: item.sortOrder,
                  quantity: Value(item.quantity),
                  note: Value(item.note),
                  categoryId: Value(item.categoryId?.value),
                ),
              )
              .toList(growable: false),
        );
      });

      for (final item in canonical.items.where((item) => item.needsAcquire)) {
        await _database.customUpdate(
          'INSERT INTO kit_item_acquisition_flags (kit_id, item_id) '
          'VALUES (?, ?)',
          variables: <Variable<Object>>[
            Variable.withString(canonical.id.value),
            Variable.withString(item.id.value),
          ],
        );
      }
    });
  }

  @override
  Future<void> saveTrip(model.TripChecklistSnapshot trip) async {
    _validateTrip(trip);

    await _database.transaction(() async {
      final existing = await (_database.select(
        _database.trips,
      )..where((tbl) => tbl.id.equals(trip.id.value))).getSingleOrNull();

      await _database
          .into(_database.trips)
          .insertOnConflictUpdate(
            TripsCompanion.insert(
              id: trip.id.value,
              sourceKitId: trip.kitId.value,
              sourceKitName: trip.kitName,
              tripName: trip.tripName,
              tripNote: Value(trip.tripNote),
              startedOnMs: trip.startedOn.toUtc().millisecondsSinceEpoch,
              createdAtMs:
                  existing?.createdAtMs ?? _clock().millisecondsSinceEpoch,
            ),
          );

      await _database.customUpdate(
        'DELETE FROM trip_source_kits WHERE trip_id = ?',
        variables: <Variable<Object>>[Variable.withString(trip.id.value)],
      );
      for (var index = 0; index < trip.sourceKits.length; index += 1) {
        final sourceKit = trip.sourceKits[index];
        await _database.customUpdate(
          'INSERT INTO trip_source_kits '
          '(trip_id, kit_id, kit_name, sort_order) VALUES (?, ?, ?, ?)',
          variables: <Variable<Object>>[
            Variable.withString(trip.id.value),
            Variable.withString(sourceKit.id.value),
            Variable.withString(sourceKit.name),
            Variable.withInt(index),
          ],
        );
      }

      await (_database.delete(
        _database.tripChecklistItems,
      )..where((tbl) => tbl.tripId.equals(trip.id.value))).go();

      await _database.batch((batch) {
        batch.insertAll(
          _database.tripChecklistItems,
          trip.items
              .asMap()
              .entries
              .map(
                (entry) => TripChecklistItemsCompanion.insert(
                  tripId: trip.id.value,
                  itemId: entry.value.itemId.value,
                  itemName: entry.value.itemName,
                  quantity: Value(entry.value.quantity),
                  note: Value(entry.value.note),
                  categoryName: Value(entry.value.categoryName),
                  status: _encodeStatus(entry.value.status),
                  omissionNote: Value(entry.value.omissionNote),
                  sortOrder: entry.key,
                ),
              )
              .toList(growable: false),
        );
      });

      for (final item in trip.items.where((item) => item.needsAcquire)) {
        await _database.customUpdate(
          'INSERT INTO trip_item_acquisition_flags (trip_id, item_id) '
          'VALUES (?, ?)',
          variables: <Variable<Object>>[
            Variable.withString(trip.id.value),
            Variable.withString(item.itemId.value),
          ],
        );
      }
    });
  }

  @override
  Future<void> setKitArchived(
    model.KitId id, {
    required bool isArchived,
  }) async {
    final rows =
        await (_database.update(_database.kits)
              ..where((tbl) => tbl.id.equals(id.value)))
            .write(KitsCompanion(isArchived: Value(isArchived)));

    if (rows == 0) {
      throw StateError('Kit not found: ${id.value}');
    }
  }

  Future<model.KitTemplate?> _loadKitById(model.KitId id) async {
    final row = await (_database.select(
      _database.kits,
    )..where((tbl) => tbl.id.equals(id.value))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    return _loadKitGraph(row);
  }

  Future<model.KitTemplate> _loadKitGraph(Kit kitRow) async {
    final acquisitionRows = await _database
        .customSelect(
          'SELECT item_id FROM kit_item_acquisition_flags WHERE kit_id = ?',
          variables: <Variable<Object>>[Variable.withString(kitRow.id)],
        )
        .get();
    final itemsToAcquire = acquisitionRows
        .map((row) => row.read<String>('item_id'))
        .toSet();

    final categoryRows =
        await (_database.select(_database.kitCategories)
              ..where((tbl) => tbl.kitId.equals(kitRow.id))
              ..orderBy(<OrderingTerm Function($KitCategoriesTable)>[
                (tbl) => OrderingTerm.asc(tbl.sortOrder),
                (tbl) => OrderingTerm.asc(tbl.name.lower()),
                (tbl) => OrderingTerm.asc(tbl.id),
              ]))
            .get();

    final categories = categoryRows
        .map(
          (row) => model.KitCategory(
            id: model.CategoryId(row.id),
            name: row.name,
            sortOrder: row.sortOrder,
          ),
        )
        .toList(growable: false);

    final categoryIds = categories.map((category) => category.id).toSet();

    final itemRows =
        await (_database.select(_database.kitItems)
              ..where((tbl) => tbl.kitId.equals(kitRow.id))
              ..orderBy(<OrderingTerm Function($KitItemsTable)>[
                (tbl) => OrderingTerm.asc(tbl.sortOrder),
                (tbl) => OrderingTerm.asc(tbl.name.lower()),
                (tbl) => OrderingTerm.asc(tbl.id),
              ]))
            .get();

    final items = itemRows
        .map(
          (row) => model.KitItemTemplate(
            id: model.ItemId(row.id),
            name: row.name,
            quantity: row.quantity,
            note: row.note,
            needsAcquire: itemsToAcquire.contains(row.id),
            categoryId: row.categoryId == null
                ? null
                : model.CategoryId(row.categoryId!),
            sortOrder: row.sortOrder,
          ),
        )
        .where(
          (item) =>
              item.categoryId == null || categoryIds.contains(item.categoryId!),
        )
        .toList(growable: false);

    return model.KitTemplate(
      id: model.KitId(kitRow.id),
      name: kitRow.name,
      categories: categories,
      items: items,
      isArchived: kitRow.isArchived,
    );
  }

  Future<model.TripChecklistSnapshot> _loadTripGraph(Trip row) async {
    final sourceKitRows = await _database
        .customSelect(
          'SELECT kit_id, kit_name FROM trip_source_kits '
          'WHERE trip_id = ? ORDER BY sort_order',
          variables: <Variable<Object>>[Variable.withString(row.id)],
        )
        .get();
    final sourceKits = sourceKitRows.isEmpty
        ? <model.TripSourceKit>[
            model.TripSourceKit(
              id: model.KitId(row.sourceKitId),
              name: row.sourceKitName,
            ),
          ]
        : sourceKitRows
              .map(
                (sourceKitRow) => model.TripSourceKit(
                  id: model.KitId(sourceKitRow.read<String>('kit_id')),
                  name: sourceKitRow.read<String>('kit_name'),
                ),
              )
              .toList(growable: false);

    final acquisitionRows = await _database
        .customSelect(
          'SELECT item_id FROM trip_item_acquisition_flags WHERE trip_id = ?',
          variables: <Variable<Object>>[Variable.withString(row.id)],
        )
        .get();
    final itemsToAcquire = acquisitionRows
        .map((row) => row.read<String>('item_id'))
        .toSet();

    final itemRows =
        await (_database.select(_database.tripChecklistItems)
              ..where((tbl) => tbl.tripId.equals(row.id))
              ..orderBy(<OrderingTerm Function($TripChecklistItemsTable)>[
                (tbl) => OrderingTerm.asc(tbl.sortOrder),
                (tbl) => OrderingTerm.asc(tbl.itemName.lower()),
                (tbl) => OrderingTerm.asc(tbl.itemId),
              ]))
            .get();

    final items = itemRows
        .map(
          (itemRow) => model.ChecklistItemSnapshot(
            itemId: model.ItemId(itemRow.itemId),
            itemName: itemRow.itemName,
            quantity: itemRow.quantity,
            note: itemRow.note,
            categoryName: itemRow.categoryName,
            needsAcquire: itemsToAcquire.contains(itemRow.itemId),
            status: _decodeStatus(itemRow.status),
            omissionNote: itemRow.omissionNote,
          ),
        )
        .toList(growable: false);

    final trip = model.TripChecklistSnapshot(
      id: model.TripId(row.id),
      kitId: model.KitId(row.sourceKitId),
      kitName: row.sourceKitName,
      sourceKits: sourceKits,
      tripName: row.tripName,
      tripNote: row.tripNote,
      startedOn: DateTime.fromMillisecondsSinceEpoch(
        row.startedOnMs,
        isUtc: true,
      ),
      items: items,
    );

    _validateTrip(trip);
    return trip;
  }

  static String _encodeStatus(model.ChecklistStatus status) {
    return switch (status) {
      model.ChecklistStatus.pending => 'pending',
      model.ChecklistStatus.packed => 'packed',
      model.ChecklistStatus.omitted => 'omitted',
      model.ChecklistStatus.returned => 'returned',
    };
  }

  static model.ChecklistStatus _decodeStatus(String value) {
    return switch (value) {
      'pending' => model.ChecklistStatus.pending,
      'packed' => model.ChecklistStatus.packed,
      'omitted' => model.ChecklistStatus.omitted,
      'returned' => model.ChecklistStatus.returned,
      _ => throw StateError('Unknown checklist status: $value'),
    };
  }

  static void _validateTrip(model.TripChecklistSnapshot trip) {
    for (final item in trip.items) {
      switch (item.status) {
        case model.ChecklistStatus.pending:
        case model.ChecklistStatus.packed:
        case model.ChecklistStatus.returned:
          if (item.omissionNote != null) {
            throw ArgumentError.value(
              item.omissionNote,
              'omissionNote',
              'Only omitted items can include an omission note',
            );
          }
          break;
        case model.ChecklistStatus.omitted:
          final note = item.omissionNote?.trim();
          if (note == null || note.isEmpty) {
            throw ArgumentError.value(
              item.omissionNote,
              'omissionNote',
              'Omitted items require an omission note',
            );
          }
          break;
      }
    }
  }

  static int _categoryComparator(
    model.KitCategory left,
    model.KitCategory right,
  ) {
    final byOrder = left.sortOrder.compareTo(right.sortOrder);
    if (byOrder != 0) {
      return byOrder;
    }

    final byName = left.name.toLowerCase().compareTo(right.name.toLowerCase());
    if (byName != 0) {
      return byName;
    }

    return left.id.value.compareTo(right.id.value);
  }

  static int _itemComparator(
    model.KitItemTemplate left,
    model.KitItemTemplate right,
  ) {
    final byOrder = left.sortOrder.compareTo(right.sortOrder);
    if (byOrder != 0) {
      return byOrder;
    }

    final byName = left.name.toLowerCase().compareTo(right.name.toLowerCase());
    if (byName != 0) {
      return byName;
    }

    return left.id.value.compareTo(right.id.value);
  }

  static model.KitTemplate _canonicalizeKit(model.KitTemplate kit) {
    final sortedCategories = List<model.KitCategory>.from(kit.categories)
      ..sort(_categoryComparator);

    final normalizedCategories = <model.KitCategory>[];
    final knownCategoryIds = <model.CategoryId>{};

    for (var index = 0; index < sortedCategories.length; index += 1) {
      final category = sortedCategories[index];
      normalizedCategories.add(
        model.KitCategory(
          id: category.id,
          name: category.name,
          sortOrder: index,
        ),
      );
      knownCategoryIds.add(category.id);
    }

    final sortedItems = List<model.KitItemTemplate>.from(kit.items)
      ..sort(_itemComparator);
    final normalizedItems = <model.KitItemTemplate>[];

    for (var index = 0; index < sortedItems.length; index += 1) {
      final item = sortedItems[index];
      normalizedItems.add(
        model.KitItemTemplate(
          id: item.id,
          name: item.name,
          quantity: item.quantity,
          note: item.note,
          needsAcquire: item.needsAcquire,
          categoryId:
              item.categoryId != null &&
                  knownCategoryIds.contains(item.categoryId!)
              ? item.categoryId
              : null,
          sortOrder: index,
        ),
      );
    }

    return model.KitTemplate(
      id: kit.id,
      name: kit.name,
      categories: normalizedCategories,
      items: normalizedItems,
      isArchived: kit.isArchived,
    );
  }
}
