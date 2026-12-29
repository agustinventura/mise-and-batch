sealed class InfrastructureFailure {
  const InfrastructureFailure();
}

final class NetworkUnavailable extends InfrastructureFailure {
  const NetworkUnavailable();
}

final class OperationTimedOut extends InfrastructureFailure {
  const OperationTimedOut();
}

final class SyncOperationFailed extends InfrastructureFailure {
  const SyncOperationFailed({this.code});
  final String? code;
}

final class LocalStorageFailure extends InfrastructureFailure {
  const LocalStorageFailure();
}

sealed class AppFailure<D> {
  const AppFailure();
}

final class BusinessFailure<D> extends AppFailure<D> {
  const BusinessFailure(this.failure);
  final D failure;
}

final class InfraFailure<D> extends AppFailure<D> {
  const InfraFailure(this.failure);
  final InfrastructureFailure failure;
}
