import 'package:flutter_test/flutter_test.dart';
import 'package:kit_check/app/app_configuration.dart';
import 'package:kit_check/domain/models.dart';
import 'package:kit_check/persistence/kit_check_repository.dart';
import 'package:kit_check/presentation/kit_check_app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester,
    InMemoryKitCheckRepository repository,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      KitCheckApp(
        configuration: const AppConfiguration.localOnly(),
        repository: repository,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('kit library edits items and tracks acquisition to-dos', (
    tester,
  ) async {
    final repository = InMemoryKitCheckRepository();
    final kit = await repository.createKit('Weekend Kit');
    await repository.saveKit(
      KitTemplate(
        id: kit.id,
        name: kit.name,
        items: <KitItemTemplate>[
          KitItemTemplate(
            id: ItemId('item-passport'),
            name: 'Passport',
            sortOrder: 0,
          ),
        ],
      ),
    );
    await pumpApp(tester, repository);

    await tester.tap(find.byKey(const ValueKey('nav-kits')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('kit-card-${kit.id.value}')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('kit-editor-name-field')),
      'Carry Kit',
    );
    await tester.enterText(
      find.byKey(const ValueKey('kit-item-name-0')),
      'Passport renewal',
    );
    await tester.tap(find.byKey(const ValueKey('kit-item-acquire-0')));
    await tester.tap(find.byKey(const ValueKey('save-kit-button')));
    await tester.pumpAndSettle();

    final updatedKit = (await repository.loadKits()).single;
    expect(updatedKit.name, 'Carry Kit');
    expect(updatedKit.items.single.name, 'Passport renewal');
    expect(updatedKit.items.single.needsAcquire, isTrue);

    await tester.tap(find.byKey(const ValueKey('nav-home')));
    await tester.pumpAndSettle();
    final acquisitionKey = ValueKey(
      'acquisition-${kit.id.value}-${updatedKit.items.single.id.value}',
    );
    expect(find.byKey(acquisitionKey), findsOneWidget);
    await tester.tap(find.byKey(acquisitionKey));
    await tester.pumpAndSettle();
    expect(find.byKey(acquisitionKey), findsNothing);
    expect(
      (await repository.loadKits()).single.items.single.needsAcquire,
      isFalse,
    );
  });

  testWidgets('trip manager creates multi-kit trips and adds another kit', (
    tester,
  ) async {
    final repository = InMemoryKitCheckRepository();
    final kits = <KitTemplate>[];
    for (var index = 1; index <= 3; index += 1) {
      final kit = await repository.createKit('Kit $index');
      final populated = KitTemplate(
        id: kit.id,
        name: kit.name,
        items: <KitItemTemplate>[
          KitItemTemplate(
            id: ItemId('item-$index'),
            name: 'Item $index',
            sortOrder: 0,
          ),
        ],
      );
      await repository.saveKit(populated);
      kits.add(populated);
    }
    await pumpApp(tester, repository);

    await tester.tap(find.byKey(const ValueKey('nav-trips')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('trip-name-field')),
      'Coastal weekend',
    );
    await tester.tap(
      find.byKey(ValueKey('select-trip-kit-${kits[0].id.value}')),
    );
    await tester.tap(
      find.byKey(ValueKey('select-trip-kit-${kits[1].id.value}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start-trip-button')));
    await tester.pumpAndSettle();

    var trip = (await repository.loadTrips()).single;
    expect(trip.sourceKits, hasLength(2));
    expect(trip.items.map((item) => item.itemName).toList(), <String>[
      'Item 1',
      'Item 2',
    ]);

    await tester.tap(find.byKey(ValueKey('add-trip-kit-${kits[2].id.value}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-kits-to-trip-button')));
    await tester.pumpAndSettle();

    trip = (await repository.loadTrips()).single;
    expect(trip.sourceKits, hasLength(3));
    expect(trip.items.map((item) => item.itemName).toList(), <String>[
      'Item 1',
      'Item 2',
      'Item 3',
    ]);
  });
}
