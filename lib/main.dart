import 'dart:async';

import 'package:flutter/services.dart' hide DiagnosticLevel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide DiagnosticLevel;
import 'package:mise_and_batch/app/app.dart';
import 'package:mise_and_batch/app/app_config.dart';
import 'package:mise_and_batch/app/bootstrap.dart';
import 'package:mise_and_batch/app/di_overrides.dart';
import 'package:mise_and_batch/app/error_boundary.dart';
import 'package:mise_and_batch/src/household/domain/household_ids.dart';
import 'package:mise_and_batch/src/household/infrastructure/shared_preferences_active_profile_store.dart';
import 'package:mise_and_batch/src/household/infrastructure/supabase_household_repository.dart';
import 'package:mise_and_batch/src/recipes/infrastructure/supabase_recipe_repository.dart';
import 'package:mise_and_batch/src/shared/application/ports/diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/domain/app_failure.dart';
import 'package:mise_and_batch/src/shared/domain/result.dart';
import 'package:mise_and_batch/src/shared/infrastructure/developer_diagnostic_logger.dart';
import 'package:mise_and_batch/src/shared/infrastructure/supabase_sync_status_controller.dart';
import 'package:mise_and_batch/src/shared/infrastructure/uuid_id_generator.dart';
import 'package:mise_and_batch/src/shared/presentation/failure_message_formatter.dart';
import 'package:mise_and_batch/src/shopping_list/application/generate_shopping_list_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/application/shopping_list_weekly_menu_cycle_adapter.dart';
import 'package:mise_and_batch/src/shopping_list/application/start_new_weekly_menu_use_case.dart';
import 'package:mise_and_batch/src/shopping_list/infrastructure/supabase_shopping_list_repository.dart';
import 'package:mise_and_batch/src/weekly_menu/infrastructure/supabase_weekly_menu_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  const logger = DeveloperDiagnosticLogger();
  VoidCallback? recoverNavigation;
  installGlobalErrorBoundary(
    logger,
    onRecover: () => recoverNavigation?.call(),
  );

  final configResult = AppConfig.fromEnvironment();
  runApp(
    _BootstrapHost(
      configResult: configResult,
      logger: logger,
      onRecoverReady: (callback) => recoverNavigation = callback,
    ),
  );
}

class _BootstrapHost extends StatefulWidget {
  const _BootstrapHost({
    required this.configResult,
    required this.logger,
    required this.onRecoverReady,
  });

  final Result<AppConfig, String> configResult;
  final DiagnosticLogger logger;
  final ValueChanged<VoidCallback> onRecoverReady;

  @override
  State<_BootstrapHost> createState() => _BootstrapHostState();
}

class _BootstrapHostState extends State<_BootstrapHost> {
  final SupabaseSyncStatusController _syncStatusController =
      SupabaseSyncStatusController();
  final UuidIdGenerator _idGenerator = const UuidIdGenerator();

  HouseholdId? _householdId;
  SupabaseHouseholdRepository? _householdRepository;
  SharedPreferencesActiveProfileStore? _activeProfileStore;
  SupabaseRecipeRepository? _recipeRepository;
  SupabaseWeeklyMenuRepository? _weeklyMenuRepository;
  SupabaseShoppingListRepository? _shoppingListRepository;
  ShoppingListWeeklyMenuCycleAdapter? _weeklyMenuCycleAdapter;

  bool _isLoading = true;
  bool _isReady = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_attemptBootstrap());
  }

  @override
  void dispose() {
    unawaited(_syncStatusController.dispose());
    super.dispose();
  }

  Future<void> _attemptBootstrap() async {
    switch (widget.configResult) {
      case Failure(:final error):
        widget.logger.log(
          level: DiagnosticLevel.fatal,
          module: 'app',
          operation: 'config',
          code: 'InvalidAppConfig',
          message: error,
        );
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isReady = false;
          _errorMessage =
              'Falta configuración válida de arranque para conectar con el hogar.';
        });
      case Success(:final value):
        if (mounted) {
          setState(() {
            _isLoading = true;
            _errorMessage = null;
          });
        }
        final bootstrap = SupabaseSessionBootstrap(
          config: value,
          logger: widget.logger,
        );
        final sessionResult = await bootstrap.ensureAuthenticatedSession();
        if (!mounted) return;
        switch (sessionResult) {
          case Success<Unit, InfrastructureFailure> _:
            final preferences = await SharedPreferences.getInstance();
            if (!mounted) return;
            final client = Supabase.instance.client;
            _householdId ??= HouseholdId(value.bootstrapHouseholdId);
            _householdRepository ??= SupabaseHouseholdRepository(
              client: client,
              syncStatusController: _syncStatusController,
              logger: widget.logger,
            );
            _activeProfileStore ??= SharedPreferencesActiveProfileStore(
              preferences: preferences,
              logger: widget.logger,
            );
            _recipeRepository ??= SupabaseRecipeRepository(
              client: client,
              syncStatusController: _syncStatusController,
              logger: widget.logger,
            );
            _weeklyMenuRepository ??= SupabaseWeeklyMenuRepository(
              client: client,
              syncStatusController: _syncStatusController,
              logger: widget.logger,
            );
            _shoppingListRepository ??= SupabaseShoppingListRepository(
              client: client,
              syncStatusController: _syncStatusController,
              logger: widget.logger,
            );
            _weeklyMenuCycleAdapter ??= ShoppingListWeeklyMenuCycleAdapter(
              shoppingListRepository: _shoppingListRepository!,
              generateShoppingListUseCase: GenerateShoppingListUseCase(
                weeklyMenuRepository: _weeklyMenuRepository!,
                recipeRepository: _recipeRepository!,
                shoppingListRepository: _shoppingListRepository!,
                idGenerator: _idGenerator,
              ),
              startNewWeeklyMenuUseCase: StartNewWeeklyMenuUseCase(
                shoppingListRepository: _shoppingListRepository!,
              ),
            );
            setState(() {
              _isLoading = false;
              _isReady = true;
              _errorMessage = null;
            });
          case Failure(:final error):
            _syncStatusController.markOffline();
            setState(() {
              _isLoading = false;
              _isReady = false;
              _errorMessage = formatInfrastructureFailureMessage(error);
            });
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isReady &&
        _householdId != null &&
        _householdRepository != null &&
        _activeProfileStore != null &&
        _recipeRepository != null &&
        _weeklyMenuRepository != null &&
        _shoppingListRepository != null &&
        _weeklyMenuCycleAdapter != null) {
      return ProviderScope(
        overrides: buildProductionOverrides(
          householdId: _householdId!,
          syncStatusPort: _syncStatusController,
          logger: widget.logger,
          idGenerator: _idGenerator,
          householdRepository: _householdRepository!,
          activeProfileStore: _activeProfileStore!,
          recipeRepository: _recipeRepository!,
          recipeUsageQuery: _weeklyMenuRepository!,
          weeklyMenuRepository: _weeklyMenuRepository!,
          shoppingListRepository: _shoppingListRepository!,
          weeklyMenuCyclePort: _weeklyMenuCycleAdapter!,
        ),
        child: MiseAndBatchApp(
          onRouterCreated:
              (router) => widget.onRecoverReady(() => router.go('/')),
        ),
      );
    }

    return MaterialApp(
      title: 'Mise and Batch',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3E6B48),
      ),
      home:
          _isLoading
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : BootstrapErrorScreen(
                onRetry: () => unawaited(_attemptBootstrap()),
                message:
                    _errorMessage ??
                    'Se necesita conexión a internet la primera vez para conectar con el hogar.',
              ),
    );
  }
}
