import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_failure.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ingredient.dart';
import 'package:mise_and_batch/src/recipes/presentation/providers.dart';
import 'package:mise_and_batch/src/recipes/presentation/recipe_failure_formatter.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/canonical_unit.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';

const Object _sentinel = Object();

final class IngredientRowDraft {
  const IngredientRowDraft({
    required this.localRowId,
    this.existingId,
    this.name = '',
    this.unit = CanonicalUnit.units,
    this.quantityText = '',
    this.nameError,
    this.quantityError,
  });

  final String localRowId;
  final RecipeIngredientId? existingId;
  final String name;
  final CanonicalUnit unit;
  final String quantityText;
  final String? nameError;
  final String? quantityError;

  IngredientRowDraft copyWith({
    RecipeIngredientId? existingId,
    String? name,
    CanonicalUnit? unit,
    String? quantityText,
    Object? nameError = _sentinel,
    Object? quantityError = _sentinel,
  }) {
    return IngredientRowDraft(
      localRowId: localRowId,
      existingId: existingId ?? this.existingId,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      quantityText: quantityText ?? this.quantityText,
      nameError:
          identical(nameError, _sentinel)
              ? this.nameError
              : nameError as String?,
      quantityError:
          identical(quantityError, _sentinel)
              ? this.quantityError
              : quantityError as String?,
    );
  }
}

final class RecipeFormDraftState {
  RecipeFormDraftState({
    this.title = '',
    Set<MealSlotType> mealSlots = const {},
    this.instructions = '',
    required List<IngredientRowDraft> rows,
    this.titleError,
    this.mealSlotsError,
    this.ingredientsListError,
    this.isSubmitting = false,
    this.submitError,
    this.isRetryableError = false,
  }) : mealSlots = Set<MealSlotType>.unmodifiable(mealSlots),
       rows = List<IngredientRowDraft>.unmodifiable(rows);

  final String title;
  final Set<MealSlotType> mealSlots;
  final String instructions;
  final List<IngredientRowDraft> rows;
  final String? titleError;
  final String? mealSlotsError;
  final String? ingredientsListError;
  final bool isSubmitting;
  final String? submitError;
  final bool isRetryableError;

  RecipeFormDraftState copyWith({
    String? title,
    Set<MealSlotType>? mealSlots,
    String? instructions,
    List<IngredientRowDraft>? rows,
    Object? titleError = _sentinel,
    Object? mealSlotsError = _sentinel,
    Object? ingredientsListError = _sentinel,
    bool? isSubmitting,
    Object? submitError = _sentinel,
    bool? isRetryableError,
  }) {
    return RecipeFormDraftState(
      title: title ?? this.title,
      mealSlots: mealSlots ?? this.mealSlots,
      instructions: instructions ?? this.instructions,
      rows: rows ?? this.rows,
      titleError:
          identical(titleError, _sentinel)
              ? this.titleError
              : titleError as String?,
      mealSlotsError:
          identical(mealSlotsError, _sentinel)
              ? this.mealSlotsError
              : mealSlotsError as String?,
      ingredientsListError:
          identical(ingredientsListError, _sentinel)
              ? this.ingredientsListError
              : ingredientsListError as String?,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitError:
          identical(submitError, _sentinel)
              ? this.submitError
              : submitError as String?,
      isRetryableError: isRetryableError ?? this.isRetryableError,
    );
  }
}

final class RecipeFormNotifier
    extends AutoDisposeFamilyNotifier<RecipeFormDraftState, Recipe?> {
  int _nextRowCounter = 0;

  String _allocateRowId() {
    _nextRowCounter++;
    return 'ingredient_row_$_nextRowCounter';
  }

  @override
  RecipeFormDraftState build(Recipe? arg) {
    _nextRowCounter = 0;
    if (arg == null) {
      final activeFilter = ref.read(selectedRecipeMealSlotFilterProvider);
      return RecipeFormDraftState(
        mealSlots:
            activeFilter != null ? {activeFilter} : const <MealSlotType>{},
        rows: [IngredientRowDraft(localRowId: _allocateRowId())],
      );
    }

    final sortedIngredients = [...arg.ingredients]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final initialRows =
        sortedIngredients.map((ingredient) {
          return IngredientRowDraft(
            localRowId: _allocateRowId(),
            existingId: ingredient.id,
            name: ingredient.name,
            unit: ingredient.unit,
            quantityText: ingredient.quantity?.formatClean() ?? '',
          );
        }).toList();

    return RecipeFormDraftState(
      title: arg.title,
      mealSlots: arg.mealSlots,
      instructions: arg.instructions,
      rows: initialRows,
    );
  }

  void updateTitle(String value) {
    state = state.copyWith(
      title: value,
      titleError: null,
      submitError: null,
      isRetryableError: false,
    );
  }

  void toggleMealSlot(MealSlotType slot) {
    final nextSet = <MealSlotType>{...state.mealSlots};
    if (!nextSet.add(slot)) {
      nextSet.remove(slot);
    }
    final sorted =
        nextSet.toList()..sort((a, b) => a.sortIndex.compareTo(b.sortIndex));
    state = state.copyWith(
      mealSlots: Set<MealSlotType>.of(sorted),
      mealSlotsError: null,
      submitError: null,
      isRetryableError: false,
    );
  }

  void updateInstructions(String value) {
    state = state.copyWith(
      instructions: value,
      submitError: null,
      isRetryableError: false,
    );
  }

  void addIngredientRow() {
    final newRow = IngredientRowDraft(localRowId: _allocateRowId());
    state = state.copyWith(
      rows: [...state.rows, newRow],
      ingredientsListError: null,
      submitError: null,
      isRetryableError: false,
    );
  }

  void removeIngredientRow(String localRowId) {
    final nextRows =
        state.rows.where((row) => row.localRowId != localRowId).toList();
    state = state.copyWith(
      rows: nextRows,
      ingredientsListError: null,
      submitError: null,
      isRetryableError: false,
    );
  }

  void updateIngredientName(String localRowId, String value) {
    final nextRows =
        state.rows.map((row) {
          if (row.localRowId != localRowId) return row;
          return row.copyWith(name: value, nameError: null);
        }).toList();
    state = state.copyWith(
      rows: nextRows,
      ingredientsListError: null,
      submitError: null,
      isRetryableError: false,
    );
  }

  void updateIngredientQuantity(String localRowId, String value) {
    final nextRows =
        state.rows.map((row) {
          if (row.localRowId != localRowId) return row;
          return row.copyWith(quantityText: value, quantityError: null);
        }).toList();
    state = state.copyWith(
      rows: nextRows,
      submitError: null,
      isRetryableError: false,
    );
  }

  void updateIngredientUnit(String localRowId, CanonicalUnit unit) {
    final nextRows =
        state.rows.map((row) {
          if (row.localRowId != localRowId) return row;
          if (unit == CanonicalUnit.toTaste) {
            return row.copyWith(
              unit: unit,
              quantityText: '',
              quantityError: null,
            );
          }
          return row.copyWith(unit: unit, quantityError: null);
        }).toList();
    state = state.copyWith(
      rows: nextRows,
      submitError: null,
      isRetryableError: false,
    );
  }

  Future<Result<Recipe, AppFailure<RecipeFailure>>> submit() async {
    final clearedRows =
        state.rows
            .map((row) => row.copyWith(nameError: null, quantityError: null))
            .toList();

    state = state.copyWith(
      rows: clearedRows,
      titleError: null,
      mealSlotsError: null,
      ingredientsListError: null,
      isSubmitting: true,
      submitError: null,
      isRetryableError: false,
    );

    final householdId = ref.read(recipesHouseholdIdProvider);
    final ingredientInputs =
        state.rows.map((row) {
          return RecipeIngredientInput(
            id: row.existingId,
            name: row.name,
            unit: row.unit,
            rawQuantity:
                row.unit == CanonicalUnit.toTaste ? null : row.quantityText,
          );
        }).toList();

    final existingRecipe = arg;
    final Result<Recipe, AppFailure<RecipeFailure>> result;
    if (existingRecipe == null) {
      result = await ref
          .read(createRecipeUseCaseProvider)
          .execute(
            householdId: householdId,
            title: state.title,
            mealSlots: state.mealSlots,
            ingredients: ingredientInputs,
            instructions: state.instructions,
          );
    } else {
      result = await ref
          .read(updateRecipeUseCaseProvider)
          .execute(
            householdId: householdId,
            recipeId: existingRecipe.id,
            title: state.title,
            mealSlots: state.mealSlots,
            ingredients: ingredientInputs,
            instructions: state.instructions,
          );
    }

    switch (result) {
      case Success<Recipe, AppFailure<RecipeFailure>>():
        state = state.copyWith(isSubmitting: false);
      case Failure<Recipe, AppFailure<RecipeFailure>>(error: final appFailure):
        _applyFailure(appFailure);
    }

    return result;
  }

  void _applyFailure(AppFailure<RecipeFailure> appFailure) {
    switch (appFailure) {
      case InfraFailure<RecipeFailure>(failure: final infraFailure):
        state = state.copyWith(
          isSubmitting: false,
          submitError: formatInfrastructureFailureMessage(infraFailure),
          isRetryableError: true,
        );
      case BusinessFailure<RecipeFailure>(failure: final domainFailure):
        switch (domainFailure) {
          case EmptyRecipeTitle():
            state = state.copyWith(
              isSubmitting: false,
              titleError: formatRecipeDomainFailureMessage(domainFailure),
              isRetryableError: false,
            );
          case EmptyRecipeMealSlots():
            state = state.copyWith(
              isSubmitting: false,
              mealSlotsError: formatRecipeDomainFailureMessage(domainFailure),
              isRetryableError: false,
            );
          case EmptyRecipeIngredients():
            state = state.copyWith(
              isSubmitting: false,
              ingredientsListError: formatRecipeDomainFailureMessage(
                domainFailure,
              ),
              isRetryableError: false,
            );
          case EmptyIngredientName(ingredientIndex: final index):
            if (index >= 0 && index < state.rows.length) {
              final nextRows = [...state.rows];
              nextRows[index] = nextRows[index].copyWith(
                nameError: formatRecipeDomainFailureMessage(domainFailure),
              );
              state = state.copyWith(
                rows: nextRows,
                isSubmitting: false,
                isRetryableError: false,
              );
            } else {
              state = state.copyWith(
                isSubmitting: false,
                submitError: formatRecipeDomainFailureMessage(domainFailure),
                isRetryableError: false,
              );
            }
          case InvalidIngredientQuantity(
            ingredientIndex: final index,
            cause: final cause,
          ):
            if (index >= 0 && index < state.rows.length) {
              final nextRows = [...state.rows];
              nextRows[index] = nextRows[index].copyWith(
                quantityError: formatQuantityFailureMessage(cause),
              );
              state = state.copyWith(
                rows: nextRows,
                isSubmitting: false,
                isRetryableError: false,
              );
            } else {
              state = state.copyWith(
                isSubmitting: false,
                submitError: formatQuantityFailureMessage(cause),
                isRetryableError: false,
              );
            }
          case RecipeInUseInActiveMenu() || RecipeNotFound():
            state = state.copyWith(
              isSubmitting: false,
              submitError: formatRecipeDomainFailureMessage(domainFailure),
              isRetryableError: false,
            );
        }
    }
  }
}

final recipeFormNotifierProvider = AutoDisposeNotifierProviderFamily<
  RecipeFormNotifier,
  RecipeFormDraftState,
  Recipe?
>(RecipeFormNotifier.new);
