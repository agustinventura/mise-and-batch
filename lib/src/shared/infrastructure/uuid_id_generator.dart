import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';
import 'package:uuid/uuid.dart';

final class UuidIdGenerator implements IdGeneratorPort {
  const UuidIdGenerator([Uuid uuid = const Uuid()]) : _uuid = uuid;

  final Uuid _uuid;

  @override
  String generateUuid() => _uuid.v4();
}
