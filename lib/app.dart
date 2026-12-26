import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'data/app_store.dart';
import 'data/store_scope.dart';
import 'features/auth/login_page.dart';
import 'features/auth/startup_skeleton.dart';
import 'features/shell/app_shell.dart';

class IebmBootstrapApp extends StatefulWidget {
  const IebmBootstrapApp({super.key, this.bootstrap});

  final Future<AppStore> Function()? bootstrap;

  @override
  State<IebmBootstrapApp> createState() => _IebmBootstrapAppState();
}

class _IebmBootstrapAppState extends State<IebmBootstrapApp> {
  late Future<AppStore> _future;

  Future<AppStore> _start() =>
      widget.bootstrap == null ? AppStore.bootstrap() : widget.bootstrap!();

  @override
  void initState() {
    super.initState();
    _future = _start();
  }

  void _retry() {
    setState(() => _future = _start());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppStore>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasData) return IebmApp(store: snapshot.data!);
        return MaterialApp(
          title: 'iEBM - Smart Invoice Client',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('en')],
          home: snapshot.hasError
              ? StartupErrorView(error: snapshot.error!, onRetry: _retry)
              : const StartupSkeleton(),
        );
      },
    );
  }
}

class IebmApp extends StatelessWidget {
  const IebmApp({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: MaterialApp(
        title: 'iEBM · Smart Invoice Client',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en')],
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: store.currentUser == null
          ? const LoginPage(key: ValueKey('login'))
          : AppShell(key: ValueKey('shell-${store.currentUser!.userId}')),
    );
  }
}
