// Dedicated screenshot entry point. Fictional data, in-memory only.
import 'package:flutter/widgets.dart';
import 'package:kit_check/app/app_configuration.dart';
import 'package:kit_check/domain/models.dart';
import 'package:kit_check/persistence/kit_check_repository.dart';
import 'package:kit_check/presentation/kit_check_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = InMemoryKitCheckRepository();
  final created = await repository.createKit('Weekend carry-on');
  await repository.saveKit(KitTemplate(
    id: created.id, name: created.name,
    items: [
      KitItemTemplate(id: ItemId('passport'), name: 'Passport', sortOrder: 0),
      KitItemTemplate(id: ItemId('charger'), name: 'Phone charger', sortOrder: 1),
      KitItemTemplate(id: ItemId('jacket'), name: 'Rain jacket', sortOrder: 2),
    ],
  ));
  await repository.createTrip(kitId: created.id, tripName: 'Seattle weekend');
  runApp(KitCheckApp(configuration: const AppConfiguration.localOnly(), repository: repository));
}
