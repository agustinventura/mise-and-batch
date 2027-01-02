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
import 'package:mise_and_batch/src/shared/presentation/sync_status_banner.dart';

String _memberInitial(String displayName) {
  final trimmed = displayName.trim();
  if (trimmed.isEmpty) {
    return '?';
  }
  return String.fromCharCode(trimmed.runes.first).toUpperCase();
}

class ProfileSelectScreen extends ConsumerStatefulWidget {
  const ProfileSelectScreen({super.key, this.onProfileSelected});

  final VoidCallback? onProfileSelected;

  @override
  ConsumerState<ProfileSelectScreen> createState() =>
      _ProfileSelectScreenState();
}

class _ProfileSelectScreenState extends ConsumerState<ProfileSelectScreen> {
  MemberId? _savingMemberId;

  Future<void> _handleSelectMember(MemberId memberId) async {
    if (_savingMemberId != null) {
      return;
    }
    setState(() => _savingMemberId = memberId);

    final result = await ref
        .read(activeProfileProvider.notifier)
        .selectProfile(memberId);

    if (!mounted) {
      return;
    }

    setState(() => _savingMemberId = null);

    switch (result) {
      case Success<Member, AppFailure<HouseholdFailure>>():
        widget.onProfileSelected?.call();
      case Failure<Member, AppFailure<HouseholdFailure>>(error: final failure):
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(formatHouseholdFailureMessage(failure)),
            action: SnackBarAction(
              label: 'Reintentar',
              onPressed: () {
                unawaited(_handleSelectMember(memberId));
              },
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final householdAsync = ref.watch(householdStreamProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mise and Batch')),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: householdAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) {
                final message =
                    error is InfrastructureFailure
                        ? formatInfrastructureFailureMessage(error)
                        : 'No se pudieron cargar los perfiles del hogar.';
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 40,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () {
                            ref.invalidate(householdStreamProvider);
                          },
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              data: (household) {
                return SafeArea(
                  top: false,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                    children: [
                      Text(
                        '¿Quién está usando este teléfono?',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Elige tu perfil del hogar para empezar.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      for (var i = 0; i < household.members.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _ProfileCard(
                          key: ValueKey(
                            'profile-card-${household.members[i].id.value}',
                          ),
                          member: household.members[i],
                          isSaving: _savingMemberId == household.members[i].id,
                          enabled: _savingMemberId == null,
                          onTap: () {
                            unawaited(
                              _handleSelectMember(household.members[i].id),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    super.key,
    required this.member,
    required this.isSaving,
    required this.enabled,
    required this.onTap,
  });

  final Member member;
  final bool isSaving;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: colorScheme.primaryContainer,
                  foregroundColor: colorScheme.onPrimaryContainer,
                  child: Text(
                    _memberInitial(member.displayName),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    member.displayName,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 12),
                if (isSaving)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    Icons.chevron_right,
                    color: colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
