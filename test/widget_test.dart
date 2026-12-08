import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kit_check/app/app_configuration.dart';
import 'package:kit_check/persistence/kit_check_repository.dart';
import 'package:kit_check/presentation/kit_check_app.dart';

void main() {
  testWidgets('app starts in local-only configuration', (tester) async {
    await tester.pumpWidget(
      KitCheckApp(
        configuration: const AppConfiguration.localOnly(),
        repository: InMemoryKitCheckRepository(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kit Check'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-backup-button')), findsNothing);
    expect(find.textContaining('Local-only mode: enabled'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('advanced-screen-button')));
    await tester.pumpAndSettle();

    expect(find.text('Advanced'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-backup-button')), findsOneWidget);
    expect(find.textContaining('Local-only mode: enabled'), findsOneWidget);
    expect(
      find.textContaining('Network requests allowed: false'),
      findsOneWidget,
    );
    expect(find.textContaining('Account required: false'), findsOneWidget);
  });

  testWidgets('history controls fit a 6.5-inch iPhone viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1242, 2688);
    tester.view.devicePixelRatio = 3;

    try {
      await tester.pumpWidget(
        KitCheckApp(
          configuration: const AppConfiguration.localOnly(),
          repository: InMemoryKitCheckRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    } finally {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  });

  testWidgets('accessible pack and return flow stays in one screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;

    final semantics = tester.ensureSemantics();
    final repository = InMemoryKitCheckRepository();

    try {
      await tester.pumpWidget(
        KitCheckApp(
          configuration: const AppConfiguration.localOnly(),
          repository: repository,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('nav-kits')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('new-kit-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('kit-editor-name-field')),
        'Weekend Kit',
      );

      await tester.enterText(
        find.byKey(const ValueKey('new-kit-item-field')),
        'Passport',
      );
      await tester.tap(find.byKey(const ValueKey('add-kit-item-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kit-item-acquire-0')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('new-kit-item-field')),
        'Socks',
      );
      await tester.tap(find.byKey(const ValueKey('add-kit-item-button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('save-kit-button')));
      await tester.pumpAndSettle();

      final kit = (await repository.loadKits()).single;
      expect(find.text('Weekend Kit'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('nav-home')));
      await tester.pumpAndSettle();
      final acquisitionKey = ValueKey(
        'acquisition-${kit.id.value}-${kit.items.first.id.value}',
      );
      expect(find.byKey(acquisitionKey), findsOneWidget);
      await tester.tap(find.byKey(acquisitionKey));
      await tester.pumpAndSettle();
      expect(find.byKey(acquisitionKey), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-trips')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('trip-name-field')));
      await tester.enterText(
        find.byKey(const ValueKey('trip-name-field')),
        'Seattle Weekend',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(ValueKey('select-trip-kit-${kit.id.value}')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('start-trip-button')),
      );
      await tester.tap(find.byKey(const ValueKey('start-trip-button')));
      await tester.pumpAndSettle();

      final trip = (await repository.loadTrips()).single;
      final passportId = trip.items.first.itemId.value;
      final socksId = trip.items.last.itemId.value;
      expect(find.text('Trip: Seattle Weekend'), findsOneWidget);
      expect(find.text('Status: Pending'), findsNWidgets(2));

      await tester.ensureVisible(find.byKey(ValueKey('pack-$passportId')));
      await tester.tap(find.byKey(ValueKey('pack-$passportId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(ValueKey('return-$passportId')));
      await tester.tap(find.byKey(ValueKey('return-$passportId')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(ValueKey('omit-$socksId')));
      await tester.tap(find.byKey(ValueKey('omit-$socksId')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('omission-note-field')),
        'Laundry not finished',
      );
      await tester.tap(find.byKey(const ValueKey('confirm-omit-button')));
      await tester.pumpAndSettle();

      expect(find.text('Unresolved items (1)'), findsOneWidget);
      expect(find.text('Socks — Omitted'), findsOneWidget);

      await tester.ensureVisible(find.byKey(ValueKey('pack-$socksId')));
      await tester.tap(find.byKey(ValueKey('pack-$socksId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(ValueKey('return-$socksId')));
      await tester.tap(find.byKey(ValueKey('return-$socksId')));
      await tester.pumpAndSettle();

      expect(find.text('Return progress: 2 / 2 returned'), findsOneWidget);
      expect(find.text('Unresolved items (0)'), findsOneWidget);
      expect(find.text('All items returned.'), findsOneWidget);
    } finally {
      semantics.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  });
}
