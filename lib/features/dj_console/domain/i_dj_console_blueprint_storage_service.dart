import 'dj_console_blueprint_entity.dart';

/// Puerto abstracto de dominio para la persistencia de planos de consolas DJ.
abstract class IDjConsoleBlueprintStorageService {
  Future<void> saveBlueprint(DjConsoleBlueprintEntity blueprint);
  Future<List<DjConsoleBlueprintEntity>> loadAllBlueprints();
  Future<DjConsoleBlueprintEntity?> loadBlueprintById(String id);
  Future<void> deleteBlueprint(String id);
}
