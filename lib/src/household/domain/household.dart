import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';

final class Household {
  Household({
    required this.id,
    required String name,
    required List<Member> members,
  }) : name = name.trim(),
       members = List<Member>.unmodifiable(members) {
    if (this.name.isEmpty) {
      throw ArgumentError.value(
        name,
        'name',
        'El nombre del hogar no puede estar vacío.',
      );
    }
    if (this.members.isEmpty) {
      throw ArgumentError.value(
        members,
        'members',
        'Un hogar debe tener al menos un miembro.',
      );
    }
    for (final member in this.members) {
      if (member.householdId != id) {
        throw ArgumentError(
          'El miembro ${member.id} no pertenece al hogar $id.',
        );
      }
    }
  }

  final HouseholdId id;
  final String name;
  final List<Member> members;

  bool containsMember(MemberId memberId) => findMember(memberId) != null;

  Member? findMember(MemberId memberId) {
    for (final member in members) {
      if (member.id == memberId) {
        return member;
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Household) return false;
    if (other.id != id ||
        other.name != name ||
        other.members.length != members.length) {
      return false;
    }
    for (var i = 0; i < members.length; i++) {
      if (other.members[i] != members[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(members));

  @override
  String toString() => 'Household($id, "$name", members: ${members.length})';
}
