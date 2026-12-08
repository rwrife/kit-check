import 'dart:math' as math;

class KitId {
  KitId(String value) : value = _normalized(value);

  final String value;

  static String _normalized(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'value', 'KitId cannot be empty');
    }

    return trimmed;
  }

  @override
  bool operator ==(Object other) => other is KitId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

class CategoryId {
  CategoryId(String value) : value = _normalized(value);

  final String value;

  static String _normalized(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'value', 'CategoryId cannot be empty');
    }
    return trimmed;
  }

  @override
  bool operator ==(Object other) => other is CategoryId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

class ItemId {
  ItemId(String value) : value = _normalized(value);

  final String value;

  static String _normalized(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'value', 'ItemId cannot be empty');
    }
    return trimmed;
  }

  @override
  bool operator ==(Object other) => other is ItemId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

class TripId {
  TripId(String value) : value = _normalized(value);

  final String value;

  static String _normalized(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'value', 'TripId cannot be empty');
    }
    return trimmed;
  }

  @override
  bool operator ==(Object other) => other is TripId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

class KitCategory {
  KitCategory({required this.id, required String name, required this.sortOrder})
    : name = _normalizedName(name);

  final CategoryId id;
  final String name;
  final int sortOrder;

  static String _normalizedName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'name', 'Category name cannot be empty');
    }
    return trimmed;
  }
}

class KitItemTemplate {
  KitItemTemplate({
    required this.id,
    required String name,
    this.quantity,
    this.note,
    this.categoryId,
    this.needsAcquire = false,
    required this.sortOrder,
  }) : name = _normalizedName(name);

  final ItemId id;
  final String name;
  final int? quantity;
  final String? note;
  final CategoryId? categoryId;
  final bool needsAcquire;
  final int sortOrder;

  static String _normalizedName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'name', 'Item name cannot be empty');
    }
    return trimmed;
  }
}

class KitTemplate {
  KitTemplate({
    required this.id,
    required String name,
    List<KitCategory> categories = const <KitCategory>[],
    List<KitItemTemplate> items = const <KitItemTemplate>[],
    this.isArchived = false,
  }) : name = _normalizedName(name),
       categories = List<KitCategory>.unmodifiable(categories),
       items = List<KitItemTemplate>.unmodifiable(items);

  final KitId id;
  final String name;
  final List<KitCategory> categories;
  final List<KitItemTemplate> items;
  final bool isArchived;

  static String _normalizedName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'name', 'Kit name cannot be empty');
    }
    return trimmed;
  }
}

enum ChecklistStatus { pending, packed, omitted, returned }

class ChecklistItemSnapshot {
  ChecklistItemSnapshot({
    required this.itemId,
    required String itemName,
    this.quantity,
    this.note,
    this.categoryName,
    this.needsAcquire = false,
    this.status = ChecklistStatus.pending,
    this.omissionNote,
  }) : itemName = _normalizedName(itemName);

  final ItemId itemId;
  final String itemName;
  final int? quantity;
  final String? note;
  final String? categoryName;
  final bool needsAcquire;
  final ChecklistStatus status;
  final String? omissionNote;

  bool get isUnresolved => status != ChecklistStatus.returned;

  static String _normalizedName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'itemName', 'Item name cannot be empty');
    }
    return trimmed;
  }

  ChecklistItemSnapshot copyWith({
    bool? needsAcquire,
    ChecklistStatus? status,
    String? omissionNote,
  }) {
    return ChecklistItemSnapshot(
      itemId: itemId,
      itemName: itemName,
      quantity: quantity,
      note: note,
      categoryName: categoryName,
      needsAcquire: needsAcquire ?? this.needsAcquire,
      status: status ?? this.status,
      omissionNote: omissionNote,
    );
  }

  ChecklistItemSnapshot markPacked() {
    switch (status) {
      case ChecklistStatus.pending:
      case ChecklistStatus.omitted:
        return copyWith(status: ChecklistStatus.packed, omissionNote: null);
      case ChecklistStatus.packed:
        return this;
      case ChecklistStatus.returned:
        throw StateError('Cannot mark a returned item as packed');
    }
  }

  ChecklistItemSnapshot omit(String reason) {
    final normalized = reason.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(reason, 'reason', 'Omission note is required');
    }
    if (status == ChecklistStatus.returned) {
      throw StateError('Cannot omit an item that was already returned');
    }
    return copyWith(status: ChecklistStatus.omitted, omissionNote: normalized);
  }

  ChecklistItemSnapshot markReturned() {
    if (status != ChecklistStatus.packed) {
      throw StateError('Only packed items can be marked returned');
    }
    return copyWith(status: ChecklistStatus.returned, omissionNote: null);
  }

  ChecklistItemSnapshot resetToPending() {
    if (status == ChecklistStatus.returned) {
      throw StateError('Returned items cannot return to pending');
    }
    return copyWith(status: ChecklistStatus.pending, omissionNote: null);
  }
}

class TripSourceKit {
  TripSourceKit({required this.id, required String name})
    : name = KitTemplate._normalizedName(name);

  final KitId id;
  final String name;
}

class TripChecklistSnapshot {
  TripChecklistSnapshot({
    required this.id,
    required this.kitId,
    required this.kitName,
    List<TripSourceKit>? sourceKits,
    required this.tripName,
    this.tripNote,
    required this.startedOn,
    required List<ChecklistItemSnapshot> items,
  }) : sourceKits = _normalizeSourceKits(sourceKits, kitId, kitName),
       items = List<ChecklistItemSnapshot>.unmodifiable(items);

  static List<TripSourceKit> _normalizeSourceKits(
    List<TripSourceKit>? sourceKits,
    KitId kitId,
    String kitName,
  ) {
    final normalized =
        sourceKits ?? <TripSourceKit>[TripSourceKit(id: kitId, name: kitName)];
    if (normalized.isEmpty || normalized.first.id != kitId) {
      throw ArgumentError.value(
        normalized,
        'sourceKits',
        'The primary kit must be the first source kit',
      );
    }
    if (normalized.map((kit) => kit.id).toSet().length != normalized.length) {
      throw ArgumentError.value(
        normalized,
        'sourceKits',
        'Source kits must be unique',
      );
    }
    return List<TripSourceKit>.unmodifiable(normalized);
  }

  factory TripChecklistSnapshot.fromKitTemplate({
    required TripId id,
    required KitTemplate kit,
    required String tripName,
    String? tripNote,
    required DateTime startedOn,
  }) {
    return TripChecklistSnapshot.fromKitTemplates(
      id: id,
      kits: <KitTemplate>[kit],
      tripName: tripName,
      tripNote: tripNote,
      startedOn: startedOn,
    );
  }

  factory TripChecklistSnapshot.fromKitTemplates({
    required TripId id,
    required List<KitTemplate> kits,
    required String tripName,
    String? tripNote,
    required DateTime startedOn,
  }) {
    if (kits.isEmpty) {
      throw ArgumentError.value(kits, 'kits', 'At least one kit is required');
    }
    final kitIds = kits.map((kit) => kit.id).toSet();
    if (kitIds.length != kits.length) {
      throw ArgumentError.value(kits, 'kits', 'Duplicate kits are not allowed');
    }

    final snapshotItems = <ChecklistItemSnapshot>[];
    for (final kit in kits) {
      final categoriesById = <CategoryId, KitCategory>{
        for (final category in kit.categories) category.id: category,
      };
      final uncategorizedOrder = kit.categories.isEmpty
          ? 0
          : kit.categories
                    .map((category) => category.sortOrder)
                    .reduce(math.max) +
                1;
      final ordered = List<KitItemTemplate>.from(kit.items)
        ..sort((left, right) {
          final leftCategoryOrder = _categoryOrder(
            left.categoryId,
            categoriesById,
            fallback: uncategorizedOrder,
          );
          final rightCategoryOrder = _categoryOrder(
            right.categoryId,
            categoriesById,
            fallback: uncategorizedOrder,
          );
          final byCategory = leftCategoryOrder.compareTo(rightCategoryOrder);
          if (byCategory != 0) {
            return byCategory;
          }
          final byOrder = left.sortOrder.compareTo(right.sortOrder);
          if (byOrder != 0) {
            return byOrder;
          }
          return left.name.toLowerCase().compareTo(right.name.toLowerCase());
        });

      for (final item in ordered) {
        snapshotItems.add(
          ChecklistItemSnapshot(
            itemId: kits.length == 1 ? item.id : _sourceItemId(kit.id, item.id),
            itemName: item.name,
            quantity: item.quantity,
            note: item.note,
            needsAcquire: item.needsAcquire,
            categoryName: item.categoryId == null
                ? null
                : categoriesById[item.categoryId!]?.name,
          ),
        );
      }
    }

    return TripChecklistSnapshot(
      id: id,
      kitId: kits.first.id,
      kitName: kits.map((kit) => kit.name).join(', '),
      sourceKits: kits
          .map((kit) => TripSourceKit(id: kit.id, name: kit.name))
          .toList(growable: false),
      tripName: _normalizedTripName(tripName),
      tripNote: tripNote?.trim().isEmpty ?? true ? null : tripNote!.trim(),
      startedOn: startedOn,
      items: snapshotItems,
    );
  }

  final TripId id;
  final KitId kitId;
  final String kitName;
  final List<TripSourceKit> sourceKits;
  final String tripName;
  final String? tripNote;
  final DateTime startedOn;
  final List<ChecklistItemSnapshot> items;

  List<ChecklistItemSnapshot> get unresolvedItems =>
      items.where((item) => item.isUnresolved).toList(growable: false);

  TripChecklistSnapshot addKit(KitTemplate kit) {
    if (sourceKits.any((source) => source.id == kit.id)) {
      return this;
    }

    final addition = TripChecklistSnapshot.fromKitTemplate(
      id: id,
      kit: kit,
      tripName: tripName,
      tripNote: tripNote,
      startedOn: startedOn,
    );
    final addedItems = addition.items
        .map(
          (item) => ChecklistItemSnapshot(
            itemId: _sourceItemId(kit.id, item.itemId),
            itemName: item.itemName,
            quantity: item.quantity,
            note: item.note,
            categoryName: item.categoryName,
            needsAcquire: item.needsAcquire,
          ),
        )
        .toList(growable: false);

    return TripChecklistSnapshot(
      id: id,
      kitId: kitId,
      kitName: '${kitName}, ${kit.name}',
      sourceKits: <TripSourceKit>[
        ...sourceKits,
        TripSourceKit(id: kit.id, name: kit.name),
      ],
      tripName: tripName,
      tripNote: tripNote,
      startedOn: startedOn,
      items: <ChecklistItemSnapshot>[...items, ...addedItems],
    );
  }

  static int _categoryOrder(
    CategoryId? id,
    Map<CategoryId, KitCategory> categoriesById, {
    required int fallback,
  }) {
    if (id == null) {
      return fallback;
    }
    return categoriesById[id]?.sortOrder ?? fallback;
  }

  static ItemId _sourceItemId(KitId kitId, ItemId itemId) {
    return ItemId('${kitId.value.length}:${kitId.value}:${itemId.value}');
  }

  static String _normalizedTripName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'tripName', 'Trip name cannot be empty');
    }
    return trimmed;
  }

  TripChecklistSnapshot updateItem(
    ItemId itemId,
    ChecklistItemSnapshot Function(ChecklistItemSnapshot current) update,
  ) {
    final index = items.indexWhere((item) => item.itemId == itemId);
    if (index == -1) {
      throw ArgumentError.value(
        itemId,
        'itemId',
        'Item does not exist in trip',
      );
    }

    final updated = List<ChecklistItemSnapshot>.from(items);
    updated[index] = update(updated[index]);

    return TripChecklistSnapshot(
      id: id,
      kitId: kitId,
      kitName: kitName,
      sourceKits: sourceKits,
      tripName: tripName,
      tripNote: tripNote,
      startedOn: startedOn,
      items: updated,
    );
  }
}
