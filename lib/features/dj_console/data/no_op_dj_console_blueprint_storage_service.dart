import '../domain/dj_console_blueprint_entity.dart';
import '../domain/i_dj_console_blueprint_storage_service.dart';

/// Implementación No-Op en memoria para pruebas y ejecución desacoplada.
class NoOpDjConsoleBlueprintStorageService
    implements IDjConsoleBlueprintStorageService {
  const NoOpDjConsoleBlueprintStorageService();

  @override
  Future<void> saveBlueprint(DjConsoleBlueprintEntity blueprint) async {}

  @override
  Future<List<DjConsoleBlueprintEntity>> loadAllBlueprints() async => const [];

  @override
  Future<DjConsoleBlueprintEntity?> loadBlueprintById(String id) async => null;

  @override
  Future<void> deleteBlueprint(String id) async {}
}
