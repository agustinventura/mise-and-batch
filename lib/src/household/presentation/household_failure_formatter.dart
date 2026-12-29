import 'package:mise_and_batch/src/household/domain/household_failure.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';

String formatHouseholdFailureMessage(AppFailure<HouseholdFailure> failure) {
  return switch (failure) {
    BusinessFailure<HouseholdFailure>(failure: final domainFailure) =>
      switch (domainFailure) {
        MemberNotInHousehold _ =>
          'El perfil seleccionado no pertenece a este hogar.',
        HouseholdNotFound _ => 'No se encontró el hogar activo.',
      },
    InfraFailure<HouseholdFailure>(failure: final infraFailure) =>
      formatInfrastructureFailureMessage(infraFailure),
  };
}
