import 'package:mise_and_batch/src/household/domain/household_ids.dart';

final class Member {
  Member({
    required this.id,
    required this.householdId,
    required String displayName,
  }) : displayName = displayName.trim() {
    if (this.displayName.isEmpty) {
      throw ArgumentError.value(
        displayName,
        'displayName',
        'El nombre del miembro no puede estar vacío.',
      );
    }
  }

  final MemberId id;
  final HouseholdId householdId;
  final String displayName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Member &&
          other.id == id &&
          other.householdId == householdId &&
          other.displayName == displayName);

  @override
  int get hashCode => Object.hash(id, householdId, displayName);

  @override
  String toString() => 'Member($id, $householdId, "$displayName")';
}
