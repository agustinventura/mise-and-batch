import 'dart:async';

import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/recipes/application/ports/recipe_usage_query_port.dart';
import 'package:mise_and_batch/src/recipes/domain/recipe_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/meal_slot_type.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/weekly_menu/application/ports/weekly_menu_repository_port.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/active_weekly_menu.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/dish_assignment.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/meal_slot.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/multiplier.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_failure.dart';
import 'package:mise_and_batch/src/weekly_menu/domain/weekly_menu_ids.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseWeeklyMenuRepository
    implements WeeklyMenuRepositoryPort, RecipeUsageQueryPort {
  SupabaseWeeklyMenuRepository({
    required SupabaseClient client,
    required SupabaseSyncStatusController syncStatusController,
    required DiagnosticLogger logger,
    Duration timeout = const Duration(seconds: 6),
  }) : _client = client,
       _syncStatusController = syncStatusController,
       _logger = logger,
       _timeout = timeout;

  static const String _module = 'weekly_menu';
  static const Duration _realtimeDebounce = Duration(milliseconds: 75);
  static const String _selectWithMembers =
      'id, household_id, day_of_week, meal_slot, recipe_id, multiplier, '
      'created_at, dish_assignment_members(member_id)';
  static int _channelSequence = 0;

  final SupabaseClient _client;
  final SupabaseSyncStatusController _syncStatusController;
  final DiagnosticLogger _logger;
  final Duration _timeout;

  final Map<String, Set<void Function()>> _reconcilersByHousehold = {};
  final Map<String, Set<Future<void>>> _pendingInitialFetches = {};

  @override
  Future<Result<ActiveWeeklyMenu, InfrastructureFailure>> getActiveMenu(
    HouseholdId householdId,
  ) async {
    try {
      final rows = await _client
          .from('dish_assignments')
          .select(_selectWithMembers)
          .eq('household_id', householdId.value)
          .timeout(_timeout);

      final assignments =
          rows.map(_mapAssignment).toList()..sort(_compareAssignments);
      return Success(
        ActiveWeeklyMenu(householdId: householdId, assignments: assignments),
      );
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'getActiveMenu',
        ),
      );
    }
  }

  @override
  Future<Result<DishAssignment, AppFailure<WeeklyMenuFailure>>>
  addDishAssignment(DishAssignment assignment) async {
    await _awaitPendingInitialFetches(assignment.householdId);
    try {
      final params = <String, Object?>{
        'p_id': assignment.id.value,
        'p_household_id': assignment.householdId.value,
        'p_day_of_week': assignment.slot.dayOfWeek.isoNumber,
        'p_meal_slot': assignment.slot.slotType.dbCode,
        'p_recipe_id': assignment.recipeId.value,
        'p_multiplier': assignment.multiplier.dbValue,
        'p_member_ids': [
          for (final id in assignment.assignedMemberIds) id.value,
        ],
      };

      await _client
          .rpc<void>('add_dish_assignment_with_members', params: params)
          .timeout(_timeout);

      _notifyReconcilers(assignment.householdId);
      return Success(assignment);
    } on PostgrestException catch (error, stackTrace) {
      if (error.code == '22023') {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'addDishAssignment',
          code: 'EmptyAssignedMembers',
          message: 'No se puede asignar un plato sin integrantes.',
          error: error,
          stackTrace: stackTrace,
        );
        return const Failure(BusinessFailure(EmptyAssignedMembers()));
      }
      if (error.code == '23503') {
        final combined =
            '${error.message} ${error.details ?? ''}'.toLowerCase();
        if (combined.contains('member')) {
          final invalidMemberId = assignment.assignedMemberIds.first;
          _logger.log(
            level: DiagnosticLevel.warning,
            module: _module,
            operation: 'addDishAssignment',
            code: 'AssignedMemberNotInHousehold',
            message: 'Algún integrante asignado no pertenece al hogar.',
            error: error,
            stackTrace: stackTrace,
          );
          return Failure(
            BusinessFailure(AssignedMemberNotInHousehold(invalidMemberId)),
          );
        }
        if (combined.contains('recipe')) {
          _logger.log(
            level: DiagnosticLevel.warning,
            module: _module,
            operation: 'addDishAssignment',
            code: 'RecipeNotFoundForAssignment',
            message: 'La receta asignada no existe en el hogar.',
            error: error,
            stackTrace: stackTrace,
          );
          return Failure(
            BusinessFailure(RecipeNotFoundForAssignment(assignment.recipeId)),
          );
        }
      }
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'addDishAssignment',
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
            operation: 'addDishAssignment',
          ),
        ),
      );
    }
  }

  @override
  Future<Result<Unit, AppFailure<WeeklyMenuFailure>>> removeDishAssignment({
    required HouseholdId householdId,
    required AssignmentId assignmentId,
  }) async {
    await _awaitPendingInitialFetches(householdId);
    try {
      final deletedRows = await _client
          .from('dish_assignments')
          .delete()
          .eq('id', assignmentId.value)
          .eq('household_id', householdId.value)
          .select('id')
          .timeout(_timeout);

      if (deletedRows.isEmpty) {
        return Failure(BusinessFailure(AssignmentNotFound(assignmentId)));
      }

      _notifyReconcilers(householdId);
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      return Failure(
        InfraFailure(
          mapSupabaseError(
            error,
            stackTrace,
            logger: _logger,
            module: _module,
            operation: 'removeDishAssignment',
          ),
        ),
      );
    }
  }

  @override
  Stream<ActiveWeeklyMenu> watchActiveMenu(HouseholdId householdId) {
    late final StreamController<ActiveWeeklyMenu> controller;
    RealtimeChannel? channel;
    Timer? debounceTimer;
    var cancelled = false;
    var hasSubscribedOnce = false;
    var isRefreshing = false;
    var refreshPending = false;
    ActiveWeeklyMenu? lastEmitted;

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
          final result = await getActiveMenu(householdId);
          if (cancelled || controller.isClosed) {
            return;
          }
          if (result is Success<ActiveWeeklyMenu, InfrastructureFailure>) {
            final next = result.value;
            final previous = lastEmitted;
            if (previous == null || previous != next) {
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
            operation: 'watchActiveMenu.removeChannel',
            code: error.runtimeType.toString(),
            message: error.toString(),
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    }

    controller = StreamController<ActiveWeeklyMenu>(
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
            .channel('weekly_menu:$key:${_channelSequence++}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'dish_assignments',
              filter: filter,
              callback: (_) => scheduleDebouncedRefresh(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'dish_assignment_members',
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
                  operation: 'watchActiveMenu.realtimeStatus',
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

  @override
  Future<Result<bool, InfrastructureFailure>> isRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) async {
    try {
      final rows = await _client
          .from('dish_assignments')
          .select('id')
          .eq('household_id', householdId.value)
          .eq('recipe_id', recipeId.value)
          .limit(1)
          .timeout(_timeout);

      return Success(rows.isNotEmpty);
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'isRecipeInActiveMenu',
        ),
      );
    }
  }

  @override
  Stream<bool> watchIsRecipeInActiveMenu({
    required HouseholdId householdId,
    required RecipeId recipeId,
  }) {
    return watchActiveMenu(
      householdId,
    ).map((menu) => menu.isRecipeInUse(recipeId)).distinct();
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

  DishAssignment _mapAssignment(Map<String, Object?> row) {
    final assignmentId = AssignmentId(_readString(row, 'id'));
    final householdId = HouseholdId(_readString(row, 'household_id'));
    final dayIso = _readInt(row, 'day_of_week');
    final dayOfWeek = DayOfWeek.fromIsoNumber(dayIso);
    if (dayOfWeek == null) {
      throw FormatException('Día de semana desconocido: "$dayIso".');
    }

    final slotCode = _readString(row, 'meal_slot');
    final slotType = MealSlotType.fromDbCode(slotCode);
    if (slotType == null) {
      throw FormatException('Franja de comida desconocida: "$slotCode".');
    }

    final recipeId = RecipeId(_readString(row, 'recipe_id'));
    final rawMultiplier = row['multiplier'];
    if (rawMultiplier == null) {
      throw const FormatException('Campo "multiplier" ausente en asignación.');
    }
    final multiplier = Multiplier.fromDbValue(rawMultiplier.toString());
    if (multiplier == null) {
      throw FormatException('Multiplicador desconocido: "$rawMultiplier".');
    }

    final createdAt = DateTime.parse(_readString(row, 'created_at')).toUtc();

    final rawMembers = row['dish_assignment_members'];
    if (rawMembers is! List) {
      throw const FormatException('Lista de integrantes asignados inválida.');
    }

    final memberIds = <MemberId>{};
    for (final item in rawMembers) {
      if (item is! Map<Object?, Object?>) {
        throw const FormatException('Integrante asignado inválido en BD.');
      }
      final memberRow = item.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      memberIds.add(MemberId(_readString(memberRow, 'member_id')));
    }

    final result = DishAssignment.create(
      id: assignmentId,
      householdId: householdId,
      slot: MealSlot(dayOfWeek, slotType),
      recipeId: recipeId,
      multiplier: multiplier,
      assignedMemberIds: memberIds,
      createdAt: createdAt,
    );

    return switch (result) {
      Success<DishAssignment, WeeklyMenuFailure>(value: final assignment) =>
        assignment,
      Failure<DishAssignment, WeeklyMenuFailure>(error: final failure) =>
        throw FormatException(
          'Asignación inválida en BD ($assignmentId): $failure',
        ),
    };
  }

  int _compareAssignments(DishAssignment a, DishAssignment b) {
    final bySlot = a.slot.compareTo(b.slot);
    if (bySlot != 0) {
      return bySlot;
    }
    final byCreatedAt = a.createdAt.compareTo(b.createdAt);
    if (byCreatedAt != 0) {
      return byCreatedAt;
    }
    return a.id.value.compareTo(b.id.value);
  }

  String _readString(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is String) {
      return value;
    }
    throw FormatException(
      'Campo "$key" ausente o inválido en dish_assignments.',
    );
  }

  int _readInt(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    throw FormatException(
      'Campo "$key" numérico inválido en dish_assignments.',
    );
  }
}
