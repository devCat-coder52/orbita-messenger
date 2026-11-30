import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'services/key_storage_service.dart';
import 'services/socket_service.dart';
import 'services/user_service.dart';

import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';

import 'data/cache_sync_service.dart';
import 'utils/logger.dart';
import 'utils/navigation.dart';

import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

final ThemeController themeController = ThemeController();

/// Поднимает сокет при возврате из фона.
///
/// В фоне Android может убить соединение, а автопереподключение к моменту
/// возврата уже исчерпает попытки — тогда приложение оставалось без связи
/// до перезапуска. Наблюдатель живёт всё время работы приложения.
class _SocketLifecycleObserver extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SocketService.resume();
    }
  }
}

final _socketLifecycleObserver = _SocketLifecycleObserver();

bool _unauthorizedHandled = false;

void _handleUnauthorized() {
  if (_unauthorizedHandled) return;
  _unauthorizedHandled = true;

  // Рвём сокет и очередь: иначе после входа другим аккаунтом соединение
  // останется авторизованным под прежним пользователем.
  SocketService.disconnect();
  SocketService.clearOutbox();
  UserService().clearCache();
  AuthService.logout().ignore();
  navigatorKey.currentState?.pushNamedAndRemoveUntil(
    '/login',
    (route) => false,
  );

  Future<void>.delayed(const Duration(seconds: 5), () {
    _unauthorizedHandled = false;
  });
}

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.addObserver(_socketLifecycleObserver);

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    log.e('Flutter error: ${details.exceptionAsString()}\n${details.stack}');
  };

  await dotenv.load(fileName: '.env');
  HttpService.init();
  HttpService.onUnauthorized = _handleUnauthorized;
  await themeController.load();
  await initializeDateFormatting('ru', null);

  runApp(const OrbitaApp());

  _deferredInit();
}

Future<void>? _initFuture;

Future<void> _deferredInit() => _initFuture ??= _runDeferredInit();

Future<void> _runDeferredInit() async {
  try {
    await Firebase.initializeApp();
    _initCrashReporting();
    await KeyStorageService.initializeKeys();
    await NotificationService.init();
  } catch (e, s) {
    log.e('Отложенная инициализация завершилась ошибкой: $e', stackTrace: s);
  }
}

/// Падения из релизных сборок отправляются в Firebase Crashlytics.
///
/// В debug-сборке сбор отключён: ошибки и так видно в консоли, а отчёты
/// с отладочными сборками только засоряют статистику.
void _initCrashReporting() {
  final crashlytics = FirebaseCrashlytics.instance;
  crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode).ignore();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    log.e('Flutter error: ${details.exceptionAsString()}\n${details.stack}');
    crashlytics.recordFlutterFatalError(details);
  };

  // Ошибки вне дерева виджетов (асинхронные, платформенные) — тоже в отчёт.
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    log.e('Необработанная ошибка: $error', stackTrace: stack);
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };
}

void main() => _bootstrap();

class OrbitaApp extends StatelessWidget {
  const OrbitaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: 'Orbita',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        navigatorObservers: [routeObserver],
        theme: AppThemes.light(),
        darkTheme: AppThemes.dark(),
        themeMode: themeController.themeMode,
        themeAnimationDuration: const Duration(milliseconds: 350),
        themeAnimationCurve: Curves.easeOutCubic,
        builder: (context, child) {
          _applySystemBars(context);
          return child ?? const SizedBox.shrink();
        },
        initialRoute: '/',
        routes: {
          '/': (context) => const AuthWrapper(),
          '/login': (context) => const LoginScreen(),
          '/home': (context) => const HomeScreen(),
        },
      ),
    );
  }
}

Color? _appliedNavBarColor;

/// Системная полоса навигации окрашивается в цвет шапки, иконки — светлые.
///
/// На Android 15+ включён edge-to-edge и `systemNavigationBarColor` не
/// применяется: там полосу рисует сам экран (см. ChatInputPanelWidget
/// и HomeScreen).
void _applySystemBars(BuildContext context) {
  final tokens = Theme.of(context).extension<AppTokens>();
  if (tokens == null) return;
  if (_appliedNavBarColor == tokens.headerBackground) return;
  _appliedNavBarColor = tokens.headerBackground;

  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: tokens.headerBackground,
      systemNavigationBarDividerColor: tokens.headerBackground,
      systemNavigationBarIconBrightness: Brightness.light,
      // Без системной «вуали» поверх цвета: иначе полоса темнее нашей.
      systemNavigationBarContrastEnforced: false,
    ),
  );
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _isLoading = true;
  bool _isAuthenticated = false;
  bool _splashFinished = false;

  @override
  void initState() {
    super.initState();
    _startup();
  }

  Future<void> _startup() async {
    await _deferredInit();
    final token = await AuthService.getToken();
    if (token != null) CacheSyncService.start();
    if (mounted) {
      setState(() {
        _isAuthenticated = token != null;
        _isLoading = false;
      });
    }
  }

  void _onSplashFinished() {
    if (mounted) {
      setState(() => _splashFinished = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = _isLoading
        ? ColoredBox(color: AppTokens.of(context).headerBackground)
        : (_isAuthenticated ? const HomeScreen() : const LoginScreen());

    return Stack(
      children: [
        screen,
        if (!_splashFinished)
          Positioned.fill(
            child: OrbitaSplashScreen(onFinished: _onSplashFinished),
          ),
      ],
    );
  }
}
