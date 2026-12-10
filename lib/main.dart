import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:go_router/go_router.dart';
import 'core/config/app_config.dart';
import 'core/db/app_database.dart';
import 'core/sync/background_sync.dart';
import 'core/db/dev_seed.dart';
import 'core/di/providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/sync/presentation/sync_provider.dart';
import 'features/update/presentation/app_update_provider.dart';
import 'features/update/presentation/app_update_ui.dart';
import 'features/trip/presentation/trip_provider.dart';

Future<void> _refreshAndSync(ProviderContainer container) async {
  await container.read(authControllerProvider.notifier).refreshSessionToken();
  await Future.wait<Object?>([
    container.read(triggerSyncProvider).sync(),
    container.read(appUpdateControllerProvider.notifier).check(),
  ]);
}

/// Étape de démarrage facultative : son échec est signalé, jamais bloquant.
Future<void> _sansBloquer(Future<void> Function() etape) async {
  try {
    await etape();
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(kOverlaySurClair);
  final db = await AppDatabase.open();
  if (AppConfig.demo) await DevSeeder(db).seedIfEmpty();
  final container = ProviderContainer(
    overrides: [dbProvider.overrideWithValue(db)],
  );

  // Restaure la session existante (garde du routeur).
  final session = await container.read(authRepositoryProvider).currentSession();
  container.read(authControllerProvider.notifier).setSession(session);

  // Le service Android continue sans l'UI. Au redémarrage, la base permet de
  // restaurer ou d'arrêter proprement le suivi selon les lots encore en route.
  // GPS coupé ou permission refusée ne doit pas bloquer l'app sur le splash.
  await _sansBloquer(
    () => container.read(tripTrackerProvider).restoreFromDatabase(),
  );

  final router = container.read(routerProvider);

  // Tap sur une notification de rappel → ouvre le détail du chargement.
  await _sansBloquer(
    () => container
        .read(notificationServiceProvider)
        .init(onTap: (chargementId) => router.go('/detail/$chargementId')),
  );

  // Reprend les opérations bloquées (app tuée en plein push).
  await container.read(localSyncStoreProvider).resetInFlight();
  await container.read(authControllerProvider.notifier).refreshSessionToken();

  // Sync initiale au démarrage : charge le référentiel + pousse les en-attente.
  // (onConnectivityChanged ne se déclenche pas à froid si déjà en ligne.)
  container.read(triggerSyncProvider).sync();
  container.read(appUpdateControllerProvider.notifier).check();

  // Sync périodique garantie en arrière-plan (même app tuée).
  await registerBackgroundSync();

  // Sync au retour réseau
  Connectivity().onConnectivityChanged.listen((status) {
    if (status.any((s) => s != ConnectivityResult.none)) {
      _refreshAndSync(container);
    }
  });

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: MicaFleetApp(router: router),
    ),
  );
}

class MicaFleetApp extends ConsumerStatefulWidget {
  final GoRouter router;
  const MicaFleetApp({super.key, required this.router});

  @override
  ConsumerState<MicaFleetApp> createState() => _MicaFleetAppState();
}

class _MicaFleetAppState extends ConsumerState<MicaFleetApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        // Le réseau peut être resté connecté pendant que l'app était fermée :
        // on rafraîchit les référentiels et les lots à chaque retour.
        final connectivity = Connectivity();
        connectivity.checkConnectivity().then((status) {
          if (status.any((s) => s != ConnectivityResult.none)) {
            _refreshAndSync(ref.container);
          }
        });
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Traçabilité',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(),
    routerConfig: widget.router,
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: kOverlaySurClair,
      child: AppUpdateBanner(child: child ?? const SizedBox.shrink()),
    ),
  );
}
