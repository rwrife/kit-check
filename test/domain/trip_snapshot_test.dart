import 'package:flutter_test/flutter_test.dart';
import 'package:kit_check/domain/models.dart';

void main() {
  KitTemplate makeKit() {
    return KitTemplate(
      id: KitId('kit-weekend'),
      name: 'Weekend Kit',
      categories: <KitCategory>[
        KitCategory(
          id: CategoryId('cat-clothes'),
          name: 'Clothes',
          sortOrder: 2,
        ),
        KitCategory(
          id: CategoryId('cat-toiletries'),
          name: 'Toiletries',
          sortOrder: 1,
        ),
      ],
      items: <KitItemTemplate>[
        KitItemTemplate(
          id: ItemId('item-shirt'),
          name: 'Shirt',
          categoryId: CategoryId('cat-clothes'),
          sortOrder: 2,
        ),
        KitItemTemplate(
          id: ItemId('item-toothbrush'),
          name: 'Toothbrush',
          categoryId: CategoryId('cat-toiletries'),
          sortOrder: 1,
        ),
        KitItemTemplate(
          id: ItemId('item-passport'),
          name: 'Passport',
          needsAcquire: true,
          sortOrder: 0,
        ),
      ],
    );
  }

  test('snapshot order is deterministic by category then item order', () {
    final snapshot = TripChecklistSnapshot.fromKitTemplate(
      id: TripId('trip-1'),
      kit: makeKit(),
      tripName: 'Seattle weekend',
      startedOn: DateTime.utc(2026, 9, 1),
    );

    expect(snapshot.items.map((item) => item.itemId.value).toList(), <String>[
      'item-toothbrush',
      'item-shirt',
      'item-passport',
    ]);
  });

  test(
    'multi-kit snapshots preserve source kits and disambiguate item ids',
    () {
      final secondKit = KitTemplate(
        id: KitId('kit-camping'),
        name: 'Camping Kit',
        items: <KitItemTemplate>[
          KitItemTemplate(
            id: ItemId('item-passport'),
            name: 'Water filter',
            sortOrder: 0,
          ),
        ],
      );

      final snapshot = TripChecklistSnapshot.fromKitTemplates(
        id: TripId('trip-multi'),
        kits: <KitTemplate>[makeKit(), secondKit],
        tripName: 'Camping weekend',
        startedOn: DateTime.utc(2026, 9, 5),
      );

      expect(snapshot.kitName, 'Weekend Kit, Camping Kit');
      expect(snapshot.sourceKits.map((kit) => kit.id.value), <String>[
        'kit-weekend',
        'kit-camping',
      ]);
      expect(
        snapshot.items.map((item) => item.itemId.value).toSet(),
        hasLength(snapshot.items.length),
      );
      expect(
        snapshot.items
            .firstWhere((item) => item.itemName == 'Passport')
            .needsAcquire,
        isTrue,
      );
    },
  );

  test('adding a kit to a trip appends an isolated source snapshot once', () {
    final original = TripChecklistSnapshot.fromKitTemplate(
      id: TripId('trip-add-kit'),
      kit: makeKit(),
      tripName: 'Road trip',
      startedOn: DateTime.utc(2026, 9, 6),
    );
    final extraKit = KitTemplate(
      id: KitId('kit-extra'),
      name: 'Camera Kit',
      items: <KitItemTemplate>[
        KitItemTemplate(
          id: ItemId('item-passport'),
          name: 'Camera',
          sortOrder: 0,
        ),
      ],
    );

    final updated = original.addKit(extraKit);

    expect(updated.sourceKits, hasLength(2));
    expect(updated.items, hasLength(original.items.length + 1));
    expect(updated.items.last.itemId.value, '9:kit-extra:item-passport');
    expect(updated.addKit(extraKit), same(updated));
    expect(original.sourceKits, hasLength(1));
  });

  test('snapshot remains independent from later template edits', () {
    final kit = makeKit();
    final snapshot = TripChecklistSnapshot.fromKitTemplate(
      id: TripId('trip-2'),
      kit: kit,
      tripName: 'Labor day',
      startedOn: DateTime.utc(2026, 9, 2),
    );

    final changedTemplate = KitTemplate(
      id: kit.id,
      name: kit.name,
      categories: kit.categories,
      items: <KitItemTemplate>[
        KitItemTemplate(
          id: ItemId('item-toothbrush'),
          name: 'Electric toothbrush',
          categoryId: CategoryId('cat-toiletries'),
          sortOrder: 1,
        ),
      ],
    );

    expect(snapshot.items.first.itemName, 'Toothbrush');
    expect(changedTemplate.items.first.name, 'Electric toothbrush');
  });

  test('updateItem creates a new immutable snapshot instance', () {
    final original = TripChecklistSnapshot.fromKitTemplate(
      id: TripId('trip-3'),
      kit: makeKit(),
      tripName: 'Road trip',
      startedOn: DateTime.utc(2026, 9, 3),
    );

    final updated = original.updateItem(
      ItemId('item-toothbrush'),
      (item) => item.markPacked(),
    );

    final originalItem = original.items.firstWhere(
      (item) => item.itemId == ItemId('item-toothbrush'),
    );
    final updatedItem = updated.items.firstWhere(
      (item) => item.itemId == ItemId('item-toothbrush'),
    );

    expect(originalItem.status, ChecklistStatus.pending);
    expect(updatedItem.status, ChecklistStatus.packed);
    expect(original.unresolvedItems.length, 3);
    expect(updated.unresolvedItems.length, 3);
  });

  test('completed trip has no unresolved items', () {
    final original = TripChecklistSnapshot.fromKitTemplate(
      id: TripId('trip-4'),
      kit: makeKit(),
      tripName: 'All packed and returned',
      startedOn: DateTime.utc(2026, 9, 4),
    );

    final completed = original.items.fold<TripChecklistSnapshot>(
      original,
      (snapshot, item) => snapshot.updateItem(
        item.itemId,
        (current) => current.markPacked().markReturned(),
      ),
    );

    expect(completed.unresolvedItems, isEmpty);
  });
}
