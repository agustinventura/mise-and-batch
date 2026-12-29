import 'package:mise_and_batch/src/shared/domain/app_failure.dart';

String formatInfrastructureFailureMessage(InfrastructureFailure failure) {
  return switch (failure) {
    NetworkUnavailable _ =>
      'Sin conexión. Comprueba tu cobertura e inténtalo de nuevo.',
    OperationTimedOut _ =>
      'La operación tardó demasiado en responder. Inténtalo de nuevo.',
    SyncOperationFailed _ =>
      'No se pudo guardar el cambio en este momento. Inténtalo de nuevo.',
    LocalStorageFailure _ =>
      'No se pudo guardar el perfil en este dispositivo.',
  };
}
