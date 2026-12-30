@Tags(['integration'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/infrastructure/supabase_recipe_repository.dart';
import 'package:mise_and_batch/src/shared/application/ports/sync_status_port.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/quantity.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/contracts/recipe_repository_contract.dart';
import '../../helpers/fakes/fake_diagnostic_logger.dart';

Recipe _buildRecipe({
  required HouseholdId householdId,
  required RecipeId id,
  required String title,
  Set<MealSlotType> mealSlots = const {MealSlotType.lunch},
  String instructions = '',
  required List<RecipeIngredientInput> ingredients,
}) {
  final result = Recipe.create(
    id: id,
    householdId: householdId,
    title: title,
    mealSlots: mealSlots,
    instructions: instructions,
    ingredients: ingredients,
    ingredientIdBuilder:
        (index) => RecipeIngredientId(
          '00000000-0000-4000-8000-${(500 + index).toString().padLeft(12, '0')}',
        ),
    createdAt: DateTime.utc(2026, 12, 29, 12),
  );
  return (result as Success<Recipe, RecipeFailure>).value;
}

Future<void> _cleanLocalRecipes(
  SupabaseClient client,
  HouseholdId householdId,
) async {
  await client
      .from('dish_assignments')
      .delete()
      .eq('household_id', householdId.value);
  await client.from('recipes').delete().eq('household_id', householdId.value);
}

void main() {
  const localHouseholdId = HouseholdId('11111111-1111-4111-8111-111111111111');
  const otherHouseholdId = HouseholdId('99999999-9999-4999-8999-999999999999');
  const otherEmail = 'rls-other@miseandbatch.local';
  const otherPassword = 'local-rls-other-pass-2026';

  late AppConfig config;

  setUpAll(() {
    final configResult = AppConfig.fromEnvironment();
    expect(
      configResult,
      isA<Success<AppConfig, String>>(),
      reason:
          'Ejecuta con --dart-define-from-file=config/supabase-credentials.local.json '
          'y --dart-define-from-file=config/bootstrap.local.json',
    );
    config = (configResult as Success<AppConfig, String>).value;
  });

  Future<
    ({
      SupabaseClient client,
      SupabaseSyncStatusController syncController,
      FakeDiagnosticLogger logger,
      SupabaseRecipeRepository repository,
      Future<void> Function() dispose,
    })
  >
  createAuthenticatedHarness({
    required String email,
    required String password,
    SyncConnectionState initialSyncState = SyncConnectionState.offline,
  }) async {
    final client = SupabaseClient(
      config.supabaseUrl,
      config.supabaseAnonKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.signInWithPassword(email: email, password: password);
    final syncController = SupabaseSyncStatusController(
      initialState: initialSyncState,
    );
    final logger = FakeDiagnosticLogger();
    final repository = SupabaseRecipeRepository(
      client: client,
      syncStatusController: syncController,
      logger: logger,
    );

    return (
      client: client,
      syncController: syncController,
      logger: logger,
      repository: repository,
      dispose: () async {
        await syncController.dispose();
        await client.dispose();
      },
    );
  }

  runRecipeRepositoryContractTests(
    description: 'SupabaseRecipeRepository',
    setUpHarness: () async {
      final h = await createAuthenticatedHarness(
        email: config.bootstrapTechEmail,
        password: config.bootstrapTechPassword,
      );
      await _cleanLocalRecipes(h.client, localHouseholdId);
      return (
        repository: h.repository,
        householdId: localHouseholdId,
        dispose: () async {
          await _cleanLocalRecipes(h.client, localHouseholdId);
          await h.dispose();
        },
      );
    },
  );

  group('SupabaseRecipeRepository integración BD, Realtime y RLS (Nivel 3)', () {
    test(
      'persiste y reconstruye NUMERIC(12, 4) exacto sin notación científica',
      () async {
        final h = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        await _cleanLocalRecipes(h.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalRecipes(h.client, localHouseholdId);
          await h.dispose();
        });

        final recipe = _buildRecipe(
          householdId: localHouseholdId,
          id: const RecipeId('00000000-0000-4000-8000-000000000201'),
          title: 'Receta precisión decimal',
          ingredients: const [
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000211'),
              name: 'Azafrán',
              unit: CanonicalUnit.grams,
              rawQuantity: '0.0001',
            ),
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000212'),
              name: 'Harina',
              unit: CanonicalUnit.kilograms,
              rawQuantity: '0.125',
            ),
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000213'),
              name: 'Caldo',
              unit: CanonicalUnit.liters,
              rawQuantity: '1.5',
            ),
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000214'),
              name: 'Sal',
              unit: CanonicalUnit.toTaste,
            ),
          ],
        );

        final saveResult = await h.repository.saveRecipe(recipe);
        expect(saveResult, isA<Success<Recipe, AppFailure<RecipeFailure>>>());

        final getResult = await h.repository.getRecipes(localHouseholdId);
        final fetched =
            (getResult as Success<List<Recipe>, InfrastructureFailure>)
                .value
                .single;
        expect(
          fetched.ingredients.map((i) => i.quantity?.scaledTenThousandths),
          [1, 1250, 15000, null],
        );
        expect(fetched.ingredients[0].quantity?.toSqlDecimalString(), '0.0001');
        expect(
          fetched.ingredients[1].quantity,
          (Quantity.parse('0.125') as Success<Quantity, Object>).value,
        );
      },
    );

    test(
      'sincroniza recetas vía Realtime entre 2 clientes autenticados',
      () async {
        final clientA = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
          initialSyncState: SyncConnectionState.reconnecting,
        );
        final clientB = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        await _cleanLocalRecipes(clientA.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalRecipes(clientA.client, localHouseholdId);
          await clientB.dispose();
          await clientA.dispose();
        });

        final events = <List<Recipe>>[];
        final initialArrived = Completer<void>();
        final insertArrived = Completer<void>();
        final updateArrived = Completer<void>();
        final deleteArrived = Completer<void>();

        final connectedFuture = clientA.syncController
            .watchConnectionState()
            .firstWhere((s) => s == SyncConnectionState.connected)
            .timeout(const Duration(seconds: 6));

        final sub = clientA.repository.watchRecipes(localHouseholdId).listen((
          recipes,
        ) {
          events.add(recipes);
          if (!initialArrived.isCompleted) {
            initialArrived.complete();
          } else if (!insertArrived.isCompleted &&
              recipes.any((r) => r.title == 'Gazpacho Realtime')) {
            insertArrived.complete();
          } else if (!updateArrived.isCompleted &&
              recipes.any(
                (r) =>
                    r.title == 'Gazpacho Fresco' &&
                    r.ingredients.any((i) => i.name == 'Pepino'),
              )) {
            updateArrived.complete();
          } else if (!deleteArrived.isCompleted &&
              updateArrived.isCompleted &&
              recipes.isEmpty) {
            deleteArrived.complete();
          }
        });
        addTearDown(sub.cancel);

        await Future.wait([
          connectedFuture,
          initialArrived.future.timeout(const Duration(seconds: 6)),
        ]);
        expect(events.first, isEmpty);

        const recipeId = RecipeId('00000000-0000-4000-8000-000000000301');
        await clientB.repository.saveRecipe(
          _buildRecipe(
            householdId: localHouseholdId,
            id: recipeId,
            title: 'Gazpacho Realtime',
            ingredients: const [
              RecipeIngredientInput(
                id: RecipeIngredientId('00000000-0000-4000-8000-000000000311'),
                name: 'Tomate',
                unit: CanonicalUnit.grams,
                rawQuantity: '600',
              ),
            ],
          ),
        );
        await insertArrived.future.timeout(const Duration(seconds: 6));

        await clientB.repository.saveRecipe(
          _buildRecipe(
            householdId: localHouseholdId,
            id: recipeId,
            title: 'Gazpacho Fresco',
            ingredients: const [
              RecipeIngredientInput(
                id: RecipeIngredientId('00000000-0000-4000-8000-000000000311'),
                name: 'Tomate',
                unit: CanonicalUnit.grams,
                rawQuantity: '600',
              ),
              RecipeIngredientInput(
                id: RecipeIngredientId('00000000-0000-4000-8000-000000000312'),
                name: 'Pepino',
                unit: CanonicalUnit.units,
                rawQuantity: '1',
              ),
            ],
          ),
        );
        await updateArrived.future.timeout(const Duration(seconds: 6));

        await clientB.repository.deleteRecipe(
          householdId: localHouseholdId,
          recipeId: recipeId,
        );
        await deleteArrived.future.timeout(const Duration(seconds: 6));
      },
    );

    test(
      'restricciones CHECK y RPC rechazan datos inválidos en PostgreSQL',
      () async {
        final h = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        await _cleanLocalRecipes(h.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalRecipes(h.client, localHouseholdId);
          await h.dispose();
        });

        const recipeId = '00000000-0000-4000-8000-000000000401';

        // RPC con ingredientes vacíos -> SQLSTATE 22023.
        await expectLater(
          h.client.rpc<void>(
            'save_recipe_with_ingredients',
            params: {
              'p_id': recipeId,
              'p_household_id': localHouseholdId.value,
              'p_title': 'Sin ingredientes',
              'p_instructions': '',
              'p_meal_slots': const ['almuerzo'],
              'p_ingredients': const <Object?>[],
            },
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '22023'),
          ),
        );

        // RPC con meal_slots vacío -> SQLSTATE 22023.
        await expectLater(
          h.client.rpc<void>(
            'save_recipe_with_ingredients',
            params: {
              'p_id': recipeId,
              'p_household_id': localHouseholdId.value,
              'p_title': 'Sin franjas',
              'p_instructions': '',
              'p_meal_slots': const <String>[],
              'p_ingredients': const [
                {
                  'id': '00000000-0000-4000-8000-000000000410',
                  'name': 'Pan',
                  'canonical_unit': 'unidades',
                  'quantity': '1.0000',
                },
              ],
            },
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '22023'),
          ),
        );

        // RPC con meal_slots inválido -> SQLSTATE 22023.
        await expectLater(
          h.client.rpc<void>(
            'save_recipe_with_ingredients',
            params: {
              'p_id': recipeId,
              'p_household_id': localHouseholdId.value,
              'p_title': 'Franja inválida',
              'p_instructions': '',
              'p_meal_slots': const ['brunch'],
              'p_ingredients': const [
                {
                  'id': '00000000-0000-4000-8000-000000000410',
                  'name': 'Pan',
                  'canonical_unit': 'unidades',
                  'quantity': '1.0000',
                },
              ],
            },
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '22023'),
          ),
        );

        // RPC con NULL dentro de meal_slots -> SQLSTATE 22023.
        await expectLater(
          h.client.rpc<void>(
            'save_recipe_with_ingredients',
            params: {
              'p_id': recipeId,
              'p_household_id': localHouseholdId.value,
              'p_title': 'Franja nula',
              'p_instructions': '',
              'p_meal_slots': const [null],
              'p_ingredients': const [
                {
                  'id': '00000000-0000-4000-8000-000000000410',
                  'name': 'Pan',
                  'canonical_unit': 'unidades',
                  'quantity': '1.0000',
                },
              ],
            },
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '22023'),
          ),
        );

        // CHECK directo en recipes rechaza meal_slots vacío -> SQLSTATE 23514.
        await expectLater(
          h.client.from('recipes').insert({
            'id': recipeId,
            'household_id': localHouseholdId.value,
            'title': 'Check franjas vacías',
            'instructions': '',
            'meal_slots': const <String>[],
          }),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
          ),
        );

        // RPC deduplica y ordena meal_slots en orden canónico de la jornada.
        await h.client.rpc<void>(
          'save_recipe_with_ingredients',
          params: {
            'p_id': recipeId,
            'p_household_id': localHouseholdId.value,
            'p_title': 'Orden franjas',
            'p_instructions': '',
            'p_meal_slots': const ['cena', 'desayuno', 'cena', 'almuerzo'],
            'p_ingredients': const [
              {
                'id': '00000000-0000-4000-8000-000000000410',
                'name': 'Pan',
                'canonical_unit': 'unidades',
                'quantity': '1.0000',
              },
            ],
          },
        );
        final normalizedList = await h.repository.getRecipes(localHouseholdId);
        final normalizedRecipe = (normalizedList
                as Success<List<Recipe>, InfrastructureFailure>)
            .value
            .firstWhere((r) => r.id.value == recipeId);
        expect(normalizedRecipe.mealSlots.toList(), [
          MealSlotType.breakfast,
          MealSlotType.lunch,
          MealSlotType.dinner,
        ]);
        await h.repository.deleteRecipe(
          householdId: localHouseholdId,
          recipeId: const RecipeId(recipeId),
        );

        // al_gusto con cantidad no nula -> SQLSTATE 23514.
        await expectLater(
          h.client.rpc<void>(
            'save_recipe_with_ingredients',
            params: {
              'p_id': recipeId,
              'p_household_id': localHouseholdId.value,
              'p_title': 'Sal inválida',
              'p_instructions': '',
              'p_meal_slots': const ['almuerzo'],
              'p_ingredients': const [
                {
                  'id': '00000000-0000-4000-8000-000000000411',
                  'name': 'Sal',
                  'canonical_unit': 'al_gusto',
                  'quantity': '1.0000',
                },
              ],
            },
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
          ),
        );

        // Unidad numérica con cantidad <= 0 -> SQLSTATE 23514.
        await expectLater(
          h.client.rpc<void>(
            'save_recipe_with_ingredients',
            params: {
              'p_id': recipeId,
              'p_household_id': localHouseholdId.value,
              'p_title': 'Cantidad cero',
              'p_instructions': '',
              'p_meal_slots': const ['almuerzo'],
              'p_ingredients': const [
                {
                  'id': '00000000-0000-4000-8000-000000000412',
                  'name': 'Arroz',
                  'canonical_unit': 'gramos',
                  'quantity': '0.0000',
                },
              ],
            },
          ),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '23514'),
          ),
        );
      },
    );

    test(
      'bloquea saveRecipe y deleteRecipe con SQLSTATE 23503 si está en uso',
      () async {
        final h = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        await _cleanLocalRecipes(h.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalRecipes(h.client, localHouseholdId);
          await h.dispose();
        });

        const recipeId = RecipeId('00000000-0000-4000-8000-000000000501');
        const assignmentId = '00000000-0000-4000-8000-000000000599';
        final recipe = _buildRecipe(
          householdId: localHouseholdId,
          id: recipeId,
          title: 'Lentejas',
          ingredients: const [
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000511'),
              name: 'Lentejas',
              unit: CanonicalUnit.grams,
              rawQuantity: '300',
            ),
          ],
        );

        expect(
          await h.repository.saveRecipe(recipe),
          isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
        );

        await h.client.from('dish_assignments').insert({
          'id': assignmentId,
          'household_id': localHouseholdId.value,
          'day_of_week': 1,
          'meal_slot': 'almuerzo',
          'recipe_id': recipeId.value,
          'multiplier': 1.0,
        });

        final edited = _buildRecipe(
          householdId: localHouseholdId,
          id: recipeId,
          title: 'Lentejas editadas',
          ingredients: const [
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000511'),
              name: 'Lentejas',
              unit: CanonicalUnit.grams,
              rawQuantity: '400',
            ),
          ],
        );

        final saveBlocked = await h.repository.saveRecipe(edited);
        expect(saveBlocked, isA<Failure<Recipe, AppFailure<RecipeFailure>>>());
        final saveError =
            (saveBlocked as Failure<Recipe, AppFailure<RecipeFailure>>).error;
        expect(saveError, isA<BusinessFailure<RecipeFailure>>());
        expect(
          (saveError as BusinessFailure<RecipeFailure>).failure,
          isA<RecipeInUseInActiveMenu>().having(
            (f) => f.recipeId,
            'recipeId',
            recipeId,
          ),
        );

        final deleteBlocked = await h.repository.deleteRecipe(
          householdId: localHouseholdId,
          recipeId: recipeId,
        );
        expect(deleteBlocked, isA<Failure<Unit, AppFailure<RecipeFailure>>>());
        final deleteError =
            (deleteBlocked as Failure<Unit, AppFailure<RecipeFailure>>).error;
        expect(deleteError, isA<BusinessFailure<RecipeFailure>>());
        expect(
          (deleteError as BusinessFailure<RecipeFailure>).failure,
          isA<RecipeInUseInActiveMenu>().having(
            (f) => f.recipeId,
            'recipeId',
            recipeId,
          ),
        );

        // Al retirar la asignación temporal ya permite eliminar la receta.
        await h.client
            .from('dish_assignments')
            .delete()
            .eq('id', assignmentId)
            .eq('household_id', localHouseholdId.value);
        expect(
          await h.repository.deleteRecipe(
            householdId: localHouseholdId,
            recipeId: recipeId,
          ),
          isA<Success<Unit, AppFailure<RecipeFailure>>>(),
        );
      },
    );

    test(
      'aislamiento RLS bloquea lectura, escritura y borrado cruzados',
      () async {
        final primary = await createAuthenticatedHarness(
          email: config.bootstrapTechEmail,
          password: config.bootstrapTechPassword,
        );
        final secondary = await createAuthenticatedHarness(
          email: otherEmail,
          password: otherPassword,
        );
        await _cleanLocalRecipes(primary.client, localHouseholdId);
        addTearDown(() async {
          await _cleanLocalRecipes(primary.client, localHouseholdId);
          await secondary.dispose();
          await primary.dispose();
        });

        const recipeId = RecipeId('00000000-0000-4000-8000-000000000601');
        final recipe = _buildRecipe(
          householdId: localHouseholdId,
          id: recipeId,
          title: 'Receta privada',
          ingredients: const [
            RecipeIngredientInput(
              id: RecipeIngredientId('00000000-0000-4000-8000-000000000611'),
              name: 'Huevos',
              unit: CanonicalUnit.units,
              rawQuantity: '2',
            ),
          ],
        );
        expect(
          await primary.repository.saveRecipe(recipe),
          isA<Success<Recipe, AppFailure<RecipeFailure>>>(),
        );

        final secondaryList = await secondary.repository.getRecipes(
          localHouseholdId,
        );
        expect(
          (secondaryList as Success<List<Recipe>, InfrastructureFailure>).value,
          isEmpty,
        );

        final primaryReadsOther = await primary.repository.getRecipes(
          otherHouseholdId,
        );
        expect(
          (primaryReadsOther as Success<List<Recipe>, InfrastructureFailure>)
              .value,
          isEmpty,
        );

        final secondarySave = await secondary.repository.saveRecipe(recipe);
        expect(
          secondarySave,
          isA<Failure<Recipe, AppFailure<RecipeFailure>>>(),
        );
        final saveErr =
            (secondarySave as Failure<Recipe, AppFailure<RecipeFailure>>).error;
        expect(saveErr, isA<InfraFailure<RecipeFailure>>());
        expect(
          (saveErr as InfraFailure<RecipeFailure>).failure,
          isA<SyncOperationFailed>().having((f) => f.code, 'code', '42501'),
        );

        final secondaryDelete = await secondary.repository.deleteRecipe(
          householdId: localHouseholdId,
          recipeId: recipeId,
        );
        expect(
          secondaryDelete,
          isA<Failure<Unit, AppFailure<RecipeFailure>>>(),
        );
        final deleteErr =
            (secondaryDelete as Failure<Unit, AppFailure<RecipeFailure>>).error;
        expect(deleteErr, isA<BusinessFailure<RecipeFailure>>());
        expect(
          (deleteErr as BusinessFailure<RecipeFailure>).failure,
          isA<RecipeNotFound>(),
        );

        final stillThere = await primary.repository.getRecipes(
          localHouseholdId,
        );
        expect(
          (stillThere as Success<List<Recipe>, InfrastructureFailure>).value
              .map((r) => r.id)
              .toList(),
          [recipeId],
        );
      },
    );
  });
}
