import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/meal_slot_formatter.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/weekly_menu_formatters.dart';

Future<DishAssignment?> showDishAssignmentBottomSheet({
  required BuildContext context,
  required MealSlot slot,
  VoidCallback? onGoToRecipes,
}) {
  return showModalBottomSheet<DishAssignment>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder:
        (sheetContext) =>
            DishAssignmentBottomSheet(slot: slot, onGoToRecipes: onGoToRecipes),
  );
}

class DishAssignmentBottomSheet extends ConsumerStatefulWidget {
  const DishAssignmentBottomSheet({
    super.key,
    required this.slot,
    this.onGoToRecipes,
  });

  final MealSlot slot;
  final VoidCallback? onGoToRecipes;

  @override
  ConsumerState<DishAssignmentBottomSheet> createState() =>
      _DishAssignmentBottomSheetState();
}

class _DishAssignmentBottomSheetState
    extends ConsumerState<DishAssignmentBottomSheet> {
  late MealSlotType? _selectedFilter;
  RecipeId? _selectedRecipeId;
  Multiplier _selectedMultiplier = Multiplier.single;
  final Set<MemberId> _selectedMemberIds = {};
  bool _didInitMembers = false;
  bool _isSubmitting = false;
  String? _submitError;
  bool _isRetryableError = false;

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.slot.slotType;
  }

  List<Recipe> _sortAlphabetically(List<Recipe> recipes) {
    return [...recipes]..sort((a, b) {
      final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (byTitle != 0) return byTitle;
      return a.id.value.compareTo(b.id.value);
    });
  }

  Future<void> _handleSubmit() async {
    final recipeId = _selectedRecipeId;
    if (_isSubmitting || recipeId == null || _selectedMemberIds.isEmpty) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
      _isRetryableError = false;
    });

    final householdId = ref.read(weeklyMenuHouseholdIdProvider);
    final result = await ref
        .read(assignDishToSlotUseCaseProvider)
        .execute(
          householdId: householdId,
          slot: widget.slot,
          recipeId: recipeId,
          multiplier: _selectedMultiplier,
          assignedMemberIds: Set<MemberId>.of(_selectedMemberIds),
        );

    if (!mounted) {
      return;
    }

    switch (result) {
      case Success<DishAssignment, AppFailure<WeeklyMenuFailure>>(
        value: final assignment,
      ):
        Navigator.of(context).pop(assignment);
      case Failure<DishAssignment, AppFailure<WeeklyMenuFailure>>(
        error: final appFailure,
      ):
        setState(() {
          _isSubmitting = false;
          _submitError = formatWeeklyMenuFailureMessage(appFailure);
          _isRetryableError = appFailure is InfraFailure<WeeklyMenuFailure>;
        });
    }
  }

  void _handleGoToRecipes() {
    final callback = widget.onGoToRecipes;
    Navigator.of(context).pop();
    callback?.call();
  }

  @override
  Widget build(BuildContext context) {
    final householdAsync = ref.watch(weeklyMenuHouseholdStreamProvider);
    final recipesAsync = ref.watch(weeklyMenuRecipesStreamProvider);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Añadir plato', style: textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        '${dayOfWeekLabel(widget.slot.dayOfWeek)} · ${mealSlotLabel(widget.slot.slotType)}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  tooltip: 'Cerrar',
                  icon: const Icon(Icons.close),
                  onPressed:
                      _isSubmitting ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: _buildBody(
              context,
              householdAsync: householdAsync,
              recipesAsync: recipesAsync,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AsyncValue<Household> householdAsync,
    required AsyncValue<List<Recipe>> recipesAsync,
  }) {
    if (householdAsync.isLoading || recipesAsync.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (householdAsync.hasError || recipesAsync.hasError) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'No se pudieron cargar los datos para asignar un plato.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (householdAsync.hasError) {
                  ref.invalidate(weeklyMenuHouseholdStreamProvider);
                }
                if (recipesAsync.hasError) {
                  ref.invalidate(weeklyMenuRecipesStreamProvider);
                }
              },
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    final household = householdAsync.valueOrNull;
    final recipes = recipesAsync.valueOrNull;
    if (household == null || recipes == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_didInitMembers) {
      _didInitMembers = true;
      _selectedMemberIds.addAll(household.members.map((member) => member.id));
    }

    if (recipes.isEmpty) {
      return _EmptyCatalogView(
        onGoToRecipes: widget.onGoToRecipes == null ? null : _handleGoToRecipes,
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final countsBySlot = <MealSlotType, int>{
      for (final slot in MealSlotType.values)
        slot: recipes.where((recipe) => recipe.mealSlots.contains(slot)).length,
    };
    final selectedFilter = _selectedFilter;
    final filteredRecipes = _sortAlphabetically(
      selectedFilter == null
          ? recipes
          : recipes
              .where((recipe) => recipe.mealSlots.contains(selectedFilter))
              .toList(),
    );
    final hasEmptyMembers = _selectedMemberIds.isEmpty;
    final canSubmit =
        !_isSubmitting && _selectedRecipeId != null && !hasEmptyMembers;

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PickerFilterBar(
          totalCount: recipes.length,
          countsBySlot: countsBySlot,
          selectedFilter: selectedFilter,
          enabled: !_isSubmitting,
          onFilterSelected: (slot) {
            setState(() {
              _selectedFilter = slot;
              _submitError = null;
              _isRetryableError = false;
            });
          },
        ),
        const Divider(height: 1),
        Flexible(
          child:
              filteredRecipes.isEmpty
                  ? SingleChildScrollView(
                    child: _FilteredEmptyView(
                      slot: selectedFilter!,
                      enabled: !_isSubmitting,
                      onShowAll: () {
                        setState(() {
                          _selectedFilter = null;
                        });
                      },
                    ),
                  )
                  : ListView.separated(
                    shrinkWrap: true,
                    itemCount: filteredRecipes.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder:
                        (context, index) => _PickerRecipeTile(
                          recipe: filteredRecipes[index],
                          selected:
                              _selectedRecipeId == filteredRecipes[index].id,
                          enabled: !_isSubmitting,
                          onTap: () {
                            setState(() {
                              _selectedRecipeId = filteredRecipes[index].id;
                              _submitError = null;
                              _isRetryableError = false;
                            });
                          },
                        ),
                  ),
        ),
        const Divider(height: 1),
        Material(
          color: colorScheme.surface,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight * 0.52),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Raciones', style: textTheme.titleSmall),
                    const SizedBox(height: 8),
                    SegmentedButton<Multiplier>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment<Multiplier>(
                          value: Multiplier.half,
                          label: Text('0,5x'),
                        ),
                        ButtonSegment<Multiplier>(
                          value: Multiplier.single,
                          label: Text('1x'),
                        ),
                        ButtonSegment<Multiplier>(
                          value: Multiplier.doubleBatch,
                          label: Text('2x'),
                        ),
                      ],
                      selected: {_selectedMultiplier},
                      onSelectionChanged:
                          _isSubmitting
                              ? null
                              : (selection) {
                                if (selection.isNotEmpty) {
                                  setState(() {
                                    _selectedMultiplier = selection.first;
                                    _submitError = null;
                                    _isRetryableError = false;
                                  });
                                }
                              },
                    ),
                    const SizedBox(height: 16),
                    Text('Para quién', style: textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final member in household.members)
                          FilterChip(
                            key: ValueKey('picker_member_${member.id.value}'),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            label: Text(member.displayName),
                            selected: _selectedMemberIds.contains(member.id),
                            onSelected:
                                _isSubmitting
                                    ? null
                                    : (selected) {
                                      setState(() {
                                        if (selected) {
                                          _selectedMemberIds.add(member.id);
                                        } else {
                                          _selectedMemberIds.remove(member.id);
                                        }
                                        _submitError = null;
                                        _isRetryableError = false;
                                      });
                                    },
                          ),
                      ],
                    ),
                    if (hasEmptyMembers) ...[
                      const SizedBox(height: 8),
                      Text(
                        formatWeeklyMenuDomainFailureMessage(
                          const EmptyAssignedMembers(),
                        ),
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.error,
                        ),
                      ),
                    ],
                    if (_submitError != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _submitError!,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onErrorContainer,
                              ),
                            ),
                            if (_isRetryableError) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed:
                                      _isSubmitting
                                          ? null
                                          : () => unawaited(_handleSubmit()),
                                  child: const Text('Reintentar'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed:
                          canSubmit ? () => unawaited(_handleSubmit()) : null,
                      child:
                          _isSubmitting
                              ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                              : const Text('Añadir al hueco'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PickerFilterBar extends StatelessWidget {
  const _PickerFilterBar({
    required this.totalCount,
    required this.countsBySlot,
    required this.selectedFilter,
    required this.enabled,
    required this.onFilterSelected,
  });

  final int totalCount;
  final Map<MealSlotType, int> countsBySlot;
  final MealSlotType? selectedFilter;
  final bool enabled;
  final ValueChanged<MealSlotType?> onFilterSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ChoiceChip(
            key: const ValueKey('picker_filter_all'),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            label: Text('Todas ($totalCount)'),
            selected: selectedFilter == null,
            onSelected: enabled ? (_) => onFilterSelected(null) : null,
          ),
          for (final slot in MealSlotType.values) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('picker_filter_${slot.dbCode}'),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(
                '${mealSlotLabel(slot)} (${countsBySlot[slot] ?? 0})',
              ),
              selected: selectedFilter == slot,
              onSelected: enabled ? (_) => onFilterSelected(slot) : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _PickerRecipeTile extends StatelessWidget {
  const _PickerRecipeTile({
    required this.recipe,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final Recipe recipe;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListTile(
      key: ValueKey('picker_recipe_${recipe.id.value}'),
      selected: selected,
      enabled: enabled,
      title: Text(recipe.title),
      subtitle: Text(formatMealSlotsSummary(recipe.mealSlots)),
      trailing:
          selected
              ? Icon(Icons.check_circle, color: colorScheme.primary)
              : const Icon(Icons.radio_button_unchecked),
      onTap: enabled ? onTap : null,
    );
  }
}

class _EmptyCatalogView extends StatelessWidget {
  const _EmptyCatalogView({this.onGoToRecipes});

  final VoidCallback? onGoToRecipes;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'Aún no hay recetas en el catálogo',
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Crea tu primera receta para poder añadirla al menú semanal.',
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (onGoToRecipes != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onGoToRecipes,
              child: const Text('Ir a Recetas'),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilteredEmptyView extends StatelessWidget {
  const _FilteredEmptyView({
    required this.slot,
    required this.enabled,
    required this.onShowAll,
  });

  final MealSlotType slot;
  final bool enabled;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.filter_list_off,
            size: 40,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No hay recetas para ${mealSlotLabel(slot)}',
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: enabled ? onShowAll : null,
            child: const Text('Ver todas'),
          ),
        ],
      ),
    );
  }
}
