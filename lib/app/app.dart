import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mise_and_batch/app/router.dart';

class MiseAndBatchApp extends ConsumerStatefulWidget {
  const MiseAndBatchApp({this.router, super.key});

  final GoRouter? router;

  @override
  ConsumerState<MiseAndBatchApp> createState() => _MiseAndBatchAppState();
}

class _MiseAndBatchAppState extends ConsumerState<MiseAndBatchApp> {
  late final GoRouter _router = widget.router ?? buildAppRouter();

  @override
  void dispose() {
    if (widget.router == null) {
      _router.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Mise and Batch',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3E6B48),
      ),
      routerConfig: _router,
    );
  }
}
