import 'package:mise_and_batch/src/household/application/ports/active_profile_store_port.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class SharedPreferencesActiveProfileStore
    implements ActiveProfileStorePort {
  SharedPreferencesActiveProfileStore({
    required SharedPreferences preferences,
    required DiagnosticLogger logger,
  }) : _preferences = preferences,
       _logger = logger;

  static const String activeMemberIdKey = 'mise_and_batch.active_member_id';
  static const String _module = 'household';

  final SharedPreferences _preferences;
  final DiagnosticLogger _logger;

  @override
  Future<Result<MemberId?, InfrastructureFailure>> readActiveMemberId() async {
    try {
      final raw = _preferences.getString(activeMemberIdKey);
      if (raw == null || raw.trim().isEmpty) {
        return const Success(null);
      }
      return Success(MemberId(raw.trim()));
    } catch (error, stackTrace) {
      _logger.log(
        level: DiagnosticLevel.warning,
        module: _module,
        operation: 'readActiveMemberId',
        code: 'LocalStorageFailure',
        message: error.toString(),
        error: error,
        stackTrace: stackTrace,
      );
      return const Failure(LocalStorageFailure());
    }
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> writeActiveMemberId(
    MemberId memberId,
  ) async {
    try {
      final saved = await _preferences.setString(
        activeMemberIdKey,
        memberId.value,
      );
      if (!saved) {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'writeActiveMemberId',
          code: 'LocalStorageFailure',
          message: 'SharedPreferences.setString devolvió false.',
        );
        return const Failure(LocalStorageFailure());
      }
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      _logger.log(
        level: DiagnosticLevel.warning,
        module: _module,
        operation: 'writeActiveMemberId',
        code: 'LocalStorageFailure',
        message: error.toString(),
        error: error,
        stackTrace: stackTrace,
      );
      return const Failure(LocalStorageFailure());
    }
  }

  @override
  Future<Result<Unit, InfrastructureFailure>> clearActiveMemberId() async {
    try {
      final removed = await _preferences.remove(activeMemberIdKey);
      if (!removed) {
        _logger.log(
          level: DiagnosticLevel.warning,
          module: _module,
          operation: 'clearActiveMemberId',
          code: 'LocalStorageFailure',
          message: 'SharedPreferences.remove devolvió false.',
        );
        return const Failure(LocalStorageFailure());
      }
      return const Success(Unit.value);
    } catch (error, stackTrace) {
      _logger.log(
        level: DiagnosticLevel.warning,
        module: _module,
        operation: 'clearActiveMemberId',
        code: 'LocalStorageFailure',
        message: error.toString(),
        error: error,
        stackTrace: stackTrace,
      );
      return const Failure(LocalStorageFailure());
    }
  }
}
