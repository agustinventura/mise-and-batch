import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_repository_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseRecipeRepository implements RecipeRepositoryPort {
  SupabaseRecipeRepository({
    required SupabaseClient client,
    required SupabaseSyncStatusController syncStatusController,
    required DiagnosticLogger logger,
    Duration timeout = const Duration(seconds: 6),
  }) : _client = client,
       _syncStatusController = syncStatusController,
       _logger = logger,
       _timeout = timeout;

  static const String _module = 'recipes';
  static const Duration _realtimeDebounce = Duration(milliseconds: 75);
  static const String _selectWithIngredients =
      'id, household_id, title, instructions, meal_slots, created_at, '
      'recipe_ingredients(id, name, canonical_unit, quantity, sort_order)';
  static int _channelSequence = 0;

  final SupabaseClient _client;
  final SupabaseSyncStatusController _syncStatusController;
  final DiagnosticLogger _logger;
  final Duration _timeout;

  final Map<String, Set<void Function()>> _reconcilersByHousehold = {};
  final Map<String, Set<Future<void>>> _pendingInitialFetches = {};

  @override
  Future<Result<List<Recipe>, InfrastructureFailure>> getRecipes(
    HouseholdId householdId,
  ) async {
    try {
      final rows = await _client
          .from('recipes')
          .select(_selectWithIngredients)
          .eq('household_id', householdId.value)
          .timeout(_timeout);

      final recipes = rows.map(_mapRecipe).toList()..sort(_compareRecipes);
      return Success(List<Recipe>.unmodifiable(recipes));
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'getRecipes',
        ),
      );
    }
  }

  @override
  Future<Result<Recipe, AppFailure<RecipeFailure>>> saveRecipe(
    Recipe recipe,
  ) async {
    await _awaitPendingInitialFetches(recipe.householdId);
    try {
      final params = <String, Object?>{
        'p_id': recipe.id.value,
        'p_household_id': recipe.householdId.value,
        'p_title': recipe.title,
        'p_instructions': recipe.instructions,
        'p_meal_slots': [for (final slot in recipe.mealSlots) slot.dbCode],
        'p_ingredients': [
          for (final ingredient in recipe.ingredients)
            <String, Object?>{
              'id': ingredient.id.value,
              'name': ingredient.name,
              'canonical_unit': ingredient.unit.dbCode,
              'quantity': ingredient.quantity?.toSqlDecimalString(),
            },
        ],
      };

      await _client
          .rpc<void>('save_recipe_with_ingredients', params: params)
          .timeout(_timeout);

      _notifyReconcilers(recipe.householdId);
      return Success(recipe);
    } on PostgrestException catch (error, stackTrace) {
      if (error.code == '23503') {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'saveRecipe',
          code: 'RecipeInUseInActiveMenu',
          message: 'No se puede editar una receta en uso en el menú activo.',
          error: error,
          stackTrace: stackTrace,
        );
        return Failure(BusinessFailure(RecipeInUseInActiveMenu(recipe.id)));
      }
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'saveRecipe',
          ),
        ),
      );
    } catch (error, stackTrace) {
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'saveRecipe',
          ),
        ),
      );
    }
  }

  @override
  Future<Result<Unit, AppFailure<RecipeFailure>>> deleteRecipe({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    await _awaitPendingInitialFetches(householdId);
    try {
      final deletedRows = await _client
          .from('recipes')
          .delete()
          .eq('id', recipeId.value)
          .eq('household_id', householdId.value)
          .select('id')
          .timeout(_timeout);

      if (deletedRows.isEmpty) {
        return Failure(BusinessFailure(RecipeNotFound(recipeId)));
      }

      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } on PostgrestException catch (error, stackTrace) {
      if (error.code == '23503') {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'deleteRecipe',
          code: 'RecipeInUseInActiveMenu',
          message: 'No se puede eliminar una receta en uso en el menú activo.',
          error: error,
          stackTrace: stackTrace,
        );
        return Failure(BusinessFailure(RecipeInUseInActiveMenu(recipeId)));
      }
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'deleteRecipe',
          ),
        ),
      );
    } catch (error, stackTrace) {
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'deleteRecipe',
          ),
        ),
      );
    }
  }

  @override
  Stream<List<Recipe>> watchRecipes(HouseholdId householdId) {
    late final StreamController<List<Recipe>> controller;
    RealtimeChannel? channel;
    Timer? debounceTimer;
    var cancelled = false;
    var hasSubscribedOnce = false;
    var isRefreshing = false;
    var refreshPending = false;
    List<Recipe>? lastEmitted;

    Future<void> refreshSnapshot() async {
      if (cancelled) {
        return;
      }
      if (isRefreshing) {
        refreshPending = true;
        return;
      }
      isRefreshing = true;
      try {
        do {
          refreshPending = false;
          final result = await getRecipes(householdId);
          if (cancelled || controller.isClosed) {
            return;
          }
          if (result is Success<List<Recipe>, InfrastructureFailure>) {
            final next = result.value;
            final previous = lastEmitted;
            if (previous == null || !_recipeListsEqual(previous, next)) {
              lastEmitted = next;
              controller.add(next);
            }
          }
        } while (refreshPending && !cancelled && !controller.isClosed);
      } finally {
        isRefreshing = false;
      }
    }

    void triggerImmediateReconcile() {
      if (cancelled || controller.isClosed) {
        return;
      }
      debounceTimer?.cancel();
      debounceTimer = null;
      unawaited(refreshSnapshot());
    }

    void scheduleDebouncedRefresh() {
      if (cancelled || controller.isClosed) {
        return;
      }
      debounceTimer?.cancel();
      debounceTimer = Timer(_realtimeDebounce, () {
        debounceTimer = null;
        unawaited(refreshSnapshot());
      });
    }

    Future<void> detachChannel() async {
      final activeChannel = channel;
      channel = null;
      if (activeChannel != null) {
        try {
          await _client.removeChannel(activeChannel);
        } catch (error, stackTrace) {
          _logger.log(
            level: DiagnosticLevel.warning,
            module: _module,
            operation: 'watchRecipes.removeChannel',
            code: error.runtimeType.toString(),
            message: error.toString(),
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    }

    controller = StreamController<List<Recipe>>(
      onListen: () {
        final key = householdId.value;
        final initialFetch = refreshSnapshot();
        _pendingInitialFetches.putIfAbsent(key, () => {}).add(initialFetch);
        unawaited(
          initialFetch.whenComplete(() {
            final set = _pendingInitialFetches[key];
            set?.remove(initialFetch);
            if (set != null && set.isEmpty) {
              _pendingInitialFetches.remove(key);
            }
          }),
        );

        _reconcilersByHousehold
            .putIfAbsent(key, () => {})
            .add(triggerImmediateReconcile);

        final filter = PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'household_id',
          value: key,
        );

        channel = _client
            .channel('recipes:$key:${_channelSequence++}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'recipes',
              filter: filter,
              callback: (_) => scheduleDebouncedRefresh(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'recipe_ingredients',
              filter: filter,
              callback: (_) => scheduleDebouncedRefresh(),
            )
            .subscribe((status, error) {
              if (cancelled) {
                return;
              }
              _syncStatusController.updateFromRealtimeStatus(status);
              if (error != null) {
                _logger.log(
                  level: DiagnosticLevel.warning,
                  module: _module,
                  operation: 'watchRecipes.realtimeStatus',
                  code: status.name,
                  message: error.toString(),
                  error: error,
                );
              }
              if (status == RealtimeSubscribeStatus.subscribed) {
                if (hasSubscribedOnce ||
                    (lastEmitted == null && !isRefreshing)) {
                  unawaited(refreshSnapshot());
                }
                hasSubscribedOnce = true;
              }
            });
      },
      onCancel: () async {
        cancelled = true;
        debounceTimer?.cancel();
        debounceTimer = null;
        final key = householdId.value;
        final reconcilers = _reconcilersByHousehold[key];
        reconcilers?.remove(triggerImmediateReconcile);
        if (reconcilers != null && reconcilers.isEmpty) {
          _reconcilersByHousehold.remove(key);
        }
        await detachChannel();
        if (!controller.isClosed) {
          unawaited(controller.close());
        }
      },
    );

    return controller.stream;
  }

  Future<void> _awaitPendingInitialFetches(HouseholdId householdId) async {
    final pending = _pendingInitialFetches[householdId.value];
    if (pending == null || pending.isEmpty) {
      return;
    }
    await Future.wait(List<Future<void>>.of(pending));
  }

  void _notifyReconcilers(HouseholdId householdId) {
    final reconcilers = _reconcilersByHousehold[householdId.value];
    if (reconcilers == null || reconcilers.isEmpty) {
      return;
    }
    for (final reconcile in List<void Function()>.of(reconcilers)) {
      reconcile();
    }
  }

  Recipe _mapRecipe(Map<String, Object?> row) {
    final recipeId = RecipeId(_readString(row, 'id'));
    final householdId = HouseholdId(_readString(row, 'household_id'));
    final title = _readString(row, 'title');
    final instructions = _readStringOrEmpty(row, 'instructions');
    final mealSlots = _readMealSlots(row);
    final createdAt = DateTime.parse(_readString(row, 'created_at')).toUtc();

    final rawIngredients = row['recipe_ingredients'];
    if (rawIngredients is! List) {
      throw const FormatException('Lista de ingredientes inválida.');
    }

    final ingredientRows = <Map<String, Object?>>[];
    for (final item in rawIngredients) {
      if (item is! Map<Object?, Object?>) {
        throw const FormatException('Ingrediente inválido en respuesta.');
      }
      ingredientRows.add(
        item.map((key, value) => MapEntry(key.toString(), value)),
      );
    }

    ingredientRows.sort((a, b) {
      final orderA = _readInt(a, 'sort_order');
      final orderB = _readInt(b, 'sort_order');
      return orderA.compareTo(orderB);
    });

    final ingredientInputs = <RecipeIngredientInput>[];
    for (final ingredientRow in ingredientRows) {
      final unitCode = _readString(ingredientRow, 'canonical_unit');
      final unit = CanonicalUnit.fromDbCode(unitCode);
      if (unit == null) {
        throw FormatException('Unidad canónica desconocida: "$unitCode".');
      }
      final rawQuantity =
          unit == CanonicalUnit.toTaste
              ? null
              : _formatQuantityForParse(ingredientRow['quantity']);

      ingredientInputs.add(
        RecipeIngredientInput(
          id: RecipeIngredientId(_readString(ingredientRow, 'id')),
          name: _readString(ingredientRow, 'name'),
          unit: unit,
          rawQuantity: rawQuantity,
        ),
      );
    }

    final recipeResult = Recipe.create(
      id: recipeId,
      householdId: householdId,
      title: title,
      mealSlots: mealSlots,
      instructions: instructions,
      ingredients: ingredientInputs,
      ingredientIdBuilder:
          (index) => throw StateError('Ingrediente sin id en BD: $index.'),
      createdAt: createdAt,
    );

    return switch (recipeResult) {
      Success<Recipe, RecipeFailure>(value: final recipe) => recipe,
      Failure<Recipe, RecipeFailure>(error: final failure) =>
        throw FormatException('Receta inválida en BD ($recipeId): $failure'),
    };
  }

  String _formatQuantityForParse(Object? raw) {
    if (raw == null) {
      throw const FormatException('Cantidad nula para ingrediente numérico.');
    }
    if (raw is num) {
      return raw.toStringAsFixed(4);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.contains('e') || trimmed.contains('E')) {
        final parsed = num.parse(trimmed);
        return parsed.toStringAsFixed(4);
      }
      return trimmed;
    }
    throw FormatException('Tipo de cantidad inesperado: ${raw.runtimeType}.');
  }

  int _compareRecipes(Recipe a, Recipe b) {
    final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    if (byTitle != 0) {
      return byTitle;
    }
    return a.id.value.compareTo(b.id.value);
  }

  bool _recipeListsEqual(List<Recipe> a, List<Recipe> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  Set<MealSlotType> _readMealSlots(Map<String, Object?> row) {
    final rawSlots = row['meal_slots'];
    if (rawSlots is! List || rawSlots.isEmpty) {
      throw const FormatException('Campo "meal_slots" ausente o vacío.');
    }

    final parsed = <MealSlotType>{};
    for (final item in rawSlots) {
      if (item is! String) {
        throw const FormatException('Franja de comida inválida en BD.');
      }
      final slot = MealSlotType.fromDbCode(item);
      if (slot == null) {
        throw FormatException('Franja de comida desconocida: "$item".');
      }
      parsed.add(slot);
    }

    return parsed;
  }

  String _readString(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is String) {
      return value;
    }
    throw FormatException('Campo "$key" ausente o inválido en recipes.');
  }

  String _readStringOrEmpty(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    throw FormatException('Campo "$key" inválido en recipes.');
  }

  int _readInt(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    throw FormatException('Campo "$key" numérico inválido en recipes.');
  }
}
