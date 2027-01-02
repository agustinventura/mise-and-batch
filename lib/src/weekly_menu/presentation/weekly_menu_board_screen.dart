import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/dish_assignment_bottom_sheet.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/meal_slot_card.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/providers.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/weekly_menu_formatters.dart';

class WeeklyMenuBoardScreen extends ConsumerStatefulWidget {
  const WeeklyMenuBoardScreen({
    super.key,
    this.appBarActions = const [],
    this.onGoToRecipes,
    this.onShoppingListGenerated,
  });

  final List<Widget> appBarActions;
  final VoidCallback? onGoToRecipes;
  final VoidCallback? onShoppingListGenerated;

  @override
  ConsumerState<WeeklyMenuBoardScreen> createState() =>
      _WeeklyMenuBoardScreenState();
}

class _WeeklyMenuBoardScreenState extends ConsumerState<WeeklyMenuBoardScreen> {
  final Map<DayOfWeek, GlobalKey> _daySectionKeys = {
    for (final day in DayOfWeek.values) day: GlobalKey(),
  };
  final Set<AssignmentId> _removingAssignmentIds = {};
  DayOfWeek _selectedDay = DayOfWeek.monday;
  bool _isRunningCycleAction = false;

  void _scrollToDay(DayOfWeek day) {
    setState(() {
      _selectedDay = day;
    });
    final targetContext = _daySectionKeys[day]?.currentContext;
    if (targetContext == null) {
      return;
    }
    unawaited(
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        alignment: 0,
      ),
    );
  }

  Future<void> _openDishPicker(MealSlot slot) async {
    await showDishAssignmentBottomSheet(
      context: context,
      slot: slot,
      onGoToRecipes: widget.onGoToRecipes,
    );
  }

  Future<void> _removeAssignment(DishAssignment assignment) async {
    if (_removingAssignmentIds.contains(assignment.id)) {
      return;
    }

    setState(() {
      _removingAssignmentIds.add(assignment.id);
    });

    final householdId = ref.read(weeklyMenuHouseholdIdProvider);
    final result = await ref
        .read(removeDishAssignmentUseCaseProvider)
        .execute(householdId: householdId, assignmentId: assignment.id);

    if (!mounted) {
      return;
    }

    setState(() {
      _removingAssignmentIds.remove(assignment.id);
    });

    if (result case Failure<Unit, AppFailure<WeeklyMenuFailure>>(
      error: final appFailure,
    )) {
      final message = formatWeeklyMenuFailureMessage(appFailure);
      final isRetryable = appFailure is InfraFailure<WeeklyMenuFailure>;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          action:
              isRetryable
                  ? SnackBarAction(
                    label: 'Reintentar',
                    onPressed: () => unawaited(_removeAssignment(assignment)),
                  )
                  : null,
        ),
      );
    }
  }

  Future<void> _generateShoppingList() async {
    if (_isRunningCycleAction) {
      return;
    }

    setState(() {
      _isRunningCycleAction = true;
    });

    final householdId = ref.read(weeklyMenuHouseholdIdProvider);
    final result = await ref
        .read(weeklyMenuCyclePortProvider)
        .generateShoppingList(householdId);

    if (!mounted) {
      return;
    }

    setState(() {
      _isRunningCycleAction = false;
    });

    switch (result) {
      case Success<Unit, InfrastructureFailure>():
        widget.onShoppingListGenerated?.call();
      case Failure<Unit, InfrastructureFailure>(error: final failure):
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(formatInfrastructureFailureMessage(failure)),
            action: SnackBarAction(
              label: 'Reintentar',
              onPressed: () => unawaited(_generateShoppingList()),
            ),
          ),
        );
    }
  }

  Future<void> _confirmAndStartNewMenu() async {
    if (_isRunningCycleAction) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            key: const ValueKey('confirm_new_menu_dialog'),
            title: const Text('Nuevo menú semanal'),
            content: const Text(
              '¿Empezar un nuevo menú semanal? Se vaciarán todos los platos '
              'del tablero y se eliminarán de la lista solo los productos ya '
              'comprados. Los productos pendientes se conservarán.',
            ),
            actions: [
              TextButton(
                key: const ValueKey('cancel_new_menu_button'),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('confirm_new_menu_button'),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Confirmar'),
              ),
            ],
          ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    await _executeStartNewMenu();
  }

  Future<void> _executeStartNewMenu() async {
    if (_isRunningCycleAction) {
      return;
    }

    setState(() {
      _isRunningCycleAction = true;
    });

    final householdId = ref.read(weeklyMenuHouseholdIdProvider);
    final result = await ref
        .read(weeklyMenuCyclePortProvider)
        .startNewWeeklyMenu(householdId);

    if (!mounted) {
      return;
    }

    setState(() {
      _isRunningCycleAction = false;
    });

    if (result case Failure<Unit, InfrastructureFailure>(
      error: final failure,
    )) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(formatInfrastructureFailureMessage(failure)),
          action: SnackBarAction(
            label: 'Reintentar',
            onPressed: () => unawaited(_executeStartNewMenu()),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final menuAsync = ref.watch(activeWeeklyMenuStreamProvider);
    final householdAsync = ref.watch(weeklyMenuHouseholdStreamProvider);
    final recipesAsync = ref.watch(weeklyMenuRecipesStreamProvider);
    final hasGeneratedMenuItems =
        ref.watch(hasGeneratedMenuItemsStreamProvider).valueOrNull ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menú semanal'),
        actions: widget.appBarActions,
      ),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: _buildContent(
              context,
              menuAsync: menuAsync,
              householdAsync: householdAsync,
              recipesAsync: recipesAsync,
            ),
          ),
          _CycleActionsBar(
            hasGeneratedMenuItems: hasGeneratedMenuItems,
            isBusy: _isRunningCycleAction,
            onStartNewMenu: () => unawaited(_confirmAndStartNewMenu()),
            onGenerateList: () => unawaited(_generateShoppingList()),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context, {
    required AsyncValue<ActiveWeeklyMenu> menuAsync,
    required AsyncValue<Household> householdAsync,
    required AsyncValue<List<Recipe>> recipesAsync,
  }) {
    if (menuAsync.isLoading ||
        householdAsync.isLoading ||
        recipesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (menuAsync.hasError ||
        householdAsync.hasError ||
        recipesAsync.hasError) {
      return _BoardErrorView(
        onRetry: () {
          if (menuAsync.hasError) {
            ref.invalidate(activeWeeklyMenuStreamProvider);
          }
          if (householdAsync.hasError) {
            ref.invalidate(weeklyMenuHouseholdStreamProvider);
          }
          if (recipesAsync.hasError) {
            ref.invalidate(weeklyMenuRecipesStreamProvider);
          }
        },
      );
    }

    final menu = menuAsync.valueOrNull;
    final household = householdAsync.valueOrNull;
    final recipes = recipesAsync.valueOrNull;
    if (menu == null || household == null || recipes == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final recipesById = <RecipeId, Recipe>{
      for (final recipe in recipes) recipe.id: recipe,
    };

    return Column(
      children: [
        _DayNavigationBar(
          selectedDay: _selectedDay,
          onDaySelected: _scrollToDay,
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final day in DayOfWeek.values)
                  _DaySection(
                    key: _daySectionKeys[day],
                    day: day,
                    menu: menu,
                    household: household,
                    recipesById: recipesById,
                    removingAssignmentIds: _removingAssignmentIds,
                    onAddDish: (slot) => unawaited(_openDishPicker(slot)),
                    onRemoveAssignment:
                        (assignment) =>
                            unawaited(_removeAssignment(assignment)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DayNavigationBar extends StatelessWidget {
  const _DayNavigationBar({
    required this.selectedDay,
    required this.onDaySelected,
  });

  final DayOfWeek selectedDay;
  final ValueChanged<DayOfWeek> onDaySelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          for (var i = 0; i < DayOfWeek.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('day_chip_${DayOfWeek.values[i].isoNumber}'),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(dayOfWeekShortChipLabel(DayOfWeek.values[i])),
              tooltip: dayOfWeekLabel(DayOfWeek.values[i]),
              selected: selectedDay == DayOfWeek.values[i],
              onSelected: (_) => onDaySelected(DayOfWeek.values[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    super.key,
    required this.day,
    required this.menu,
    required this.household,
    required this.recipesById,
    required this.removingAssignmentIds,
    required this.onAddDish,
    required this.onRemoveAssignment,
  });

  final DayOfWeek day;
  final ActiveWeeklyMenu menu;
  final Household household;
  final Map<RecipeId, Recipe> recipesById;
  final Set<AssignmentId> removingAssignmentIds;
  final ValueChanged<MealSlot> onAddDish;
  final ValueChanged<DishAssignment> onRemoveAssignment;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              dayOfWeekLabel(day),
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.primary,
              ),
            ),
          ),
          for (final slotType in MealSlotType.values)
            MealSlotCard(
              slot: MealSlot(day, slotType),
              assignments: menu.assignmentsFor(MealSlot(day, slotType)),
              household: household,
              recipesById: recipesById,
              removingAssignmentIds: removingAssignmentIds,
              onAddDish: () => onAddDish(MealSlot(day, slotType)),
              onRemoveAssignment: onRemoveAssignment,
            ),
        ],
      ),
    );
  }
}

class _CycleActionsBar extends StatelessWidget {
  const _CycleActionsBar({
    required this.hasGeneratedMenuItems,
    required this.isBusy,
    required this.onStartNewMenu,
    required this.onGenerateList,
  });

  final bool hasGeneratedMenuItems;
  final bool isBusy;
  final VoidCallback onStartNewMenu;
  final VoidCallback onGenerateList;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surface,
      elevation: 2,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('start_new_menu_button'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: isBusy ? null : onStartNewMenu,
                icon: const Icon(Icons.restart_alt),
                label: const Text(
                  'Nuevo menú',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('generate_shopping_list_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: isBusy ? null : onGenerateList,
                icon:
                    isBusy
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.shopping_cart_checkout),
                label: Text(
                  hasGeneratedMenuItems ? 'Regenerar lista' : 'Generar lista',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoardErrorView extends StatelessWidget {
  const _BoardErrorView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No se pudo cargar el menú semanal.',
              style: textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
