import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/src/household/domain/household_failure.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/domain/member.dart';
import 'package:mise_and_batch/src/household/presentation/household_failure_formatter.dart';
import 'package:mise_and_batch/src/household/presentation/providers.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';

String _memberInitial(String displayName) {
  final trimmed = displayName.trim();
  if (trimmed.isEmpty) {
    return '?';
  }
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

class ActiveProfileChip extends ConsumerWidget {
  const ActiveProfileChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeProfile = ref.watch(activeProfileProvider).valueOrNull;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final label = activeProfile?.displayName ?? 'Perfil';

    return Semantics(
      button: true,
      label: 'Perfil activo: $label. Toca para cambiar',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () {
            unawaited(showSwitchProfileBottomSheet(context));
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
              maxWidth: 160,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: colorScheme.primary,
                        foregroundColor: colorScheme.onPrimary,
                        child:
                            activeProfile == null
                                ? const Icon(Icons.person, size: 14)
                                : Text(
                                  _memberInitial(activeProfile.displayName),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showSwitchProfileBottomSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => const SwitchProfileBottomSheet(),
  );
}

class SwitchProfileBottomSheet extends ConsumerStatefulWidget {
  const SwitchProfileBottomSheet({super.key});

  @override
  ConsumerState<SwitchProfileBottomSheet> createState() =>
      _SwitchProfileBottomSheetState();
}

class _SwitchProfileBottomSheetState
    extends ConsumerState<SwitchProfileBottomSheet> {
  MemberId? _savingMemberId;
  MemberId? _failedMemberId;
  String? _errorMessage;

  Future<void> _selectMember(
    MemberId memberId,
    MemberId? activeMemberId,
  ) async {
    if (_savingMemberId != null) {
      return;
    }
    if (activeMemberId == memberId) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _savingMemberId = memberId;
      _errorMessage = null;
      _failedMemberId = null;
    });

    final result = await ref
        .read(activeProfileProvider.notifier)
        .selectProfile(memberId);

    if (!mounted) {
      return;
    }

    switch (result) {
      case Success<Member, AppFailure<HouseholdFailure>>():
        Navigator.of(context).pop();
      case Failure<Member, AppFailure<HouseholdFailure>>(error: final failure):
        setState(() {
          _savingMemberId = null;
          _failedMemberId = memberId;
          _errorMessage = formatHouseholdFailureMessage(failure);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final householdAsync = ref.watch(householdStreamProvider);
    final activeMember = ref.watch(activeProfileProvider).valueOrNull;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: householdAsync.when(
          loading:
              () => const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              ),
          error: (error, _) {
            final message =
                error is InfrastructureFailure
                    ? formatInfrastructureFailureMessage(error)
                    : 'No se pudieron cargar los perfiles del hogar.';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 32, color: colorScheme.error),
                  const SizedBox(height: 12),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      ref.invalidate(householdStreamProvider);
                    },
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          },
          data: (household) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'Cambiar perfil activo',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: household.members.length,
                    itemBuilder: (context, index) {
                      final member = household.members[index];
                      final isActive = activeMember?.id == member.id;
                      final isSaving = _savingMemberId == member.id;
                      return ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: ListTile(
                          key: ValueKey(
                            'switch-profile-item-${member.id.value}',
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: isActive,
                          leading: CircleAvatar(
                            backgroundColor:
                                isActive
                                    ? colorScheme.primary
                                    : colorScheme.primaryContainer,
                            foregroundColor:
                                isActive
                                    ? colorScheme.onPrimary
                                    : colorScheme.onPrimaryContainer,
                            child: Text(_memberInitial(member.displayName)),
                          ),
                          title: Text(member.displayName),
                          trailing:
                              isSaving
                                  ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : (isActive
                                      ? Icon(
                                        Icons.check_circle,
                                        color: colorScheme.primary,
                                      )
                                      : null),
                          onTap:
                              _savingMemberId == null
                                  ? () {
                                    unawaited(
                                      _selectMember(
                                        member.id,
                                        activeMember?.id,
                                      ),
                                    );
                                  }
                                  : null,
                        ),
                      );
                    },
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 20,
                            color: colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed:
                                _savingMemberId == null &&
                                        _failedMemberId != null
                                    ? () {
                                      unawaited(
                                        _selectMember(
                                          _failedMemberId!,
                                          activeMember?.id,
                                        ),
                                      );
                                    }
                                    : null,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
