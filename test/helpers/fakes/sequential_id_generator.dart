import 'package:mise_and_batch/src/shared/application/ports/id_generator_port.dart';

final class SequentialIdGenerator implements IdGeneratorPort {
  SequentialIdGenerator({int startAt = 1}) : _next = startAt;

  int _next;

  @override
  String generateUuid() {
    final suffix = _next.toString().padLeft(12, '0');
    _next++;
    return '00000000-0000-4000-8000-$suffix';
  }
}
