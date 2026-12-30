import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';

void main() {
  group('MealSlotType', () {
    test('define las 4 franjas canónicas con códigos y orden de jornada', () {
      expect(MealSlotType.values, [
        MealSlotType.breakfast,
        MealSlotType.lunch,
        MealSlotType.snack,
        MealSlotType.dinner,
      ]);
      expect(MealSlotType.values.map((s) => s.dbCode).toList(), [
        'desayuno',
        'almuerzo',
        'merienda',
        'cena',
      ]);
      expect(MealSlotType.values.map((s) => s.sortIndex).toList(), [
        0,
        1,
        2,
        3,
      ]);
    });

    test(
      'fromDbCode resuelve códigos válidos y devuelve null en inválidos',
      () {
        expect(MealSlotType.fromDbCode('desayuno'), MealSlotType.breakfast);
        expect(MealSlotType.fromDbCode('almuerzo'), MealSlotType.lunch);
        expect(MealSlotType.fromDbCode('merienda'), MealSlotType.snack);
        expect(MealSlotType.fromDbCode('cena'), MealSlotType.dinner);
        expect(MealSlotType.fromDbCode('brunch'), isNull);
        expect(MealSlotType.fromDbCode(''), isNull);
      },
    );
  });
}
