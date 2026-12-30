import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/app/router.dart';

class MiseAndBatchApp extends ConsumerWidget {
  const MiseAndBatchApp({this.router, this.onRouterCreated, super.key});

  final GoRouter? router;
  final ValueChanged<GoRouter>? onRouterCreated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter activeRouter =
        router ?? ref.watch<GoRouter>(appRouterProvider);
    onRouterCreated?.call(activeRouter);

    return MaterialApp.router(
      title: 'Mise and Batch',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3E6B48),
      ),
      routerConfig: activeRouter,
    );
  }
}
