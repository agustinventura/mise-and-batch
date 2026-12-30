import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';

/// Puerto DIP: declarado en weekly_menu/application/ports e implementado por
/// shopping_list/application para que Vista 3 invoque CU-06 y CU-09
/// y consulte si ya existen ítems de menú sin importar shopping_list (Regla G4).
abstract interface class WeeklyMenuCyclePort {
  Stream<bool> watchHasGeneratedMenuItems(HouseholdId householdId);
  Future<Result<Unit, InfrastructureFailure>> generateShoppingList(
    HouseholdId householdId,
  );
  Future<Result<Unit, InfrastructureFailure>> startNewWeeklyMenu(
    HouseholdId householdId,
  );
}
