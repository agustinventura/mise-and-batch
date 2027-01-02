import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/presentation/meal_slot_formatter.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';
import 'package:mise_and_batch/src/weekly_menu/presentation/weekly_menu_formatters.dart';

class MealSlotCard extends StatelessWidget {
  const MealSlotCard({
    super.key,
    required this.slot,
    required this.assignments,
    required this.household,
    required this.recipesById,
    required this.removingAssignmentIds,
    required this.onAddDish,
    required this.onRemoveAssignment,
  });

  final MealSlot slot;
  final List<DishAssignment> assignments;
  final Household household;
  final Map<RecipeId, Recipe> recipesById;
  final Set<AssignmentId> removingAssignmentIds;
  final VoidCallback onAddDish;
  final ValueChanged<DishAssignment> onRemoveAssignment;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final slotLabel = mealSlotLabel(slot.slotType);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    slotLabel,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  key: ValueKey(
                    'add_dish_${slot.dayOfWeek.isoNumber}_${slot.slotType.dbCode}',
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  tooltip: 'Añadir plato a $slotLabel',
                  icon: const Icon(Icons.add),
                  onPressed: onAddDish,
                ),
              ],
            ),
            if (assignments.isEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 4),
                child: Text(
                  'Sin platos asignados',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var i = 0; i < assignments.length; i++) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: Divider(height: 1),
                  ),
                _DishAssignmentRow(
                  assignment: assignments[i],
                  recipeTitle:
                      recipesById[assignments[i].recipeId]?.title ??
                      'Receta no disponible',
                  membersLabel: formatAssignedMembersLabel(
                    assignments[i],
                    household,
                  ),
                  isRemoving: removingAssignmentIds.contains(assignments[i].id),
                  onRemove: () => onRemoveAssignment(assignments[i]),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _DishAssignmentRow extends StatelessWidget {
  const _DishAssignmentRow({
    required this.assignment,
    required this.recipeTitle,
    required this.membersLabel,
    required this.isRemoving,
    required this.onRemove,
  });

  final DishAssignment assignment;
  final String recipeTitle;
  final String membersLabel;
  final bool isRemoving;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(recipeTitle, style: textTheme.bodyLarge),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        multiplierLabel(assignment.multiplier),
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      membersLabel,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('remove_dish_${assignment.id.value}'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: 'Retirar $recipeTitle',
            onPressed: isRemoving ? null : onRemove,
            icon:
                isRemoving
                    ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}
