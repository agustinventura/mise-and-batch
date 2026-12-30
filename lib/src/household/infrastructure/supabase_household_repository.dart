import 'dart:async';

import 'package:mise_and_batch/src/household/application/ports/household_repository_port.dart';
import 'package:mise_and_batch/src/household/domain/household.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_error_mapper.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final class SupabaseHouseholdRepository implements HouseholdRepositoryPort {
  SupabaseHouseholdRepository({
    required SupabaseClient client,
    required SupabaseSyncStatusController syncStatusController,
    required DiagnosticLogger logger,
    Duration timeout = const Duration(seconds: 6),
  }) : _client = client,
       _syncStatusController = syncStatusController,
       _logger = logger,
       _timeout = timeout;

  static const String _module = 'household';
  static int _channelSequence = 0;

  final SupabaseClient _client;
  final SupabaseSyncStatusController _syncStatusController;
  final DiagnosticLogger _logger;
  final Duration _timeout;

  @override
  Future<Result<Household, InfrastructureFailure>> getHousehold(
    HouseholdId householdId,
  ) async {
    try {
      final householdRow = await _client
          .from('households')
          .select('id, name')
          .eq('id', householdId.value)
          .maybeSingle()
          .timeout(_timeout);

      if (householdRow == null) {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'getHousehold',
          code: 'household_not_found',
          message: 'No se encontró el hogar solicitado.',
        );
        return const Failure(SyncOperationFailed(code: 'household_not_found'));
      }

      final memberRows = await _client
          .from('members')
          .select('id, household_id, display_name')
          .eq('household_id', householdId.value)
          .order('id', ascending: true)
          .timeout(_timeout);

      final household = _mapHousehold(
        householdId: householdId,
        householdRow: householdRow,
        memberRows: memberRows,
      );
      return Success(household);
    } catch (error, stackTrace) {
      return Failure(
        mapSupabaseError(
          error,
          stackTrace,
          logger: _logger,
          module: _module,
          operation: 'getHousehold',
        ),
      );
    }
  }

  @override
  Stream<Household> watchHousehold(HouseholdId householdId) {
    late final StreamController<Household> controller;
    RealtimeChannel? channel;
    var cancelled = false;
    var hasSubscribedOnce = false;
    var isRefreshing = false;
    var refreshPending = false;
    String? householdName;
    final membersById = <String, Member>{};
    Household? lastEmitted;

    void emitIfValid() {
      if (cancelled || controller.isClosed) {
        return;
      }
      final name = householdName;
      if (name == null || membersById.isEmpty) {
        return;
      }
      final sortedMembers =
          membersById.values.toList()
            ..sort((a, b) => a.id.value.compareTo(b.id.value));
      final snapshot = Household(
        id: householdId,
        name: name,
        members: sortedMembers,
      );
      if (snapshot == lastEmitted) {
        return;
      }
      lastEmitted = snapshot;
      controller.add(snapshot);
    }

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
          final result = await getHousehold(householdId);
          if (cancelled || controller.isClosed) {
            return;
          }
          if (result is Success<Household, InfrastructureFailure>) {
            final fetched = result.value;
            householdName = fetched.name;
            membersById
              ..clear()
              ..addEntries(
                fetched.members.map(
                  (member) => MapEntry(member.id.value, member),
                ),
              );
            emitIfValid();
          }
        } while (refreshPending && !cancelled && !controller.isClosed);
      } finally {
        isRefreshing = false;
      }
    }

    void handleMemberChange(PostgresChangePayload payload) {
      if (cancelled || controller.isClosed) {
        return;
      }
      try {
        switch (payload.eventType) {
          case PostgresChangeEvent.insert:
          case PostgresChangeEvent.update:
            final member = _parseMember(payload.newRecord);
            if (member.householdId != householdId) {
              return;
            }
            membersById[member.id.value] = member;
            if (householdName == null) {
              unawaited(refreshSnapshot());
            } else {
              emitIfValid();
            }
          case PostgresChangeEvent.delete:
            final deletedId = _readString(payload.oldRecord, 'id');
            if (membersById.remove(deletedId) != null) {
              emitIfValid();
            }
          case PostgresChangeEvent.all:
            unawaited(refreshSnapshot());
        }
      } catch (error, stackTrace) {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'watchHousehold.realtimePayload',
          code: error.runtimeType.toString(),
          message: error.toString(),
          error: error,
          stackTrace: stackTrace,
        );
        unawaited(refreshSnapshot());
      }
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
            operation: 'watchHousehold.removeChannel',
            code: error.runtimeType.toString(),
            message: error.toString(),
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    }

    controller = StreamController<Household>(
      onListen: () {
        unawaited(refreshSnapshot());
        channel = _client
            .channel('household:${householdId.value}:${_channelSequence++}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'members',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'household_id',
                value: householdId.value,
              ),
              callback: handleMemberChange,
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
                  operation: 'watchHousehold.realtimeStatus',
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
        await detachChannel();
        if (!controller.isClosed) {
          unawaited(controller.close());
        }
      },
    );

    return controller.stream;
  }

  Household _mapHousehold({
    required HouseholdId householdId,
    required Map<String, Object?> householdRow,
    required List<Map<String, Object?>> memberRows,
  }) {
    final parsedHouseholdId = HouseholdId(_readString(householdRow, 'id'));
    if (parsedHouseholdId != householdId) {
      throw const FormatException(
        'El hogar recibido no coincide con el solicitado.',
      );
    }
    final name = _readString(householdRow, 'name');
    final members =
        memberRows.map(_parseMember).toList()
          ..sort((a, b) => a.id.value.compareTo(b.id.value));
    if (members.isEmpty) {
      throw const FormatException('El hogar no contiene miembros.');
    }
    return Household(id: parsedHouseholdId, name: name, members: members);
  }

  Member _parseMember(Map<String, Object?> row) {
    return Member(
      id: MemberId(_readString(row, 'id')),
      householdId: HouseholdId(_readString(row, 'household_id')),
      displayName: _readString(row, 'display_name'),
    );
  }

  String _readString(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is String) {
      return value;
    }
    throw FormatException('Campo "$key" ausente o inválido en household.');
  }
}
