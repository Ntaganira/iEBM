import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/app.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/shared/widgets/skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shimmer wraps skeleton children and respects reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Shimmer(child: SkeletonLine(width: 220)),
        ),
      ),
    );
    expect(find.byType(ShaderMask), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.byType(ShaderMask), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(
            body: Shimmer(child: SkeletonLine(width: 220)),
          ),
        ),
      ),
    );
    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byType(SkeletonLine), findsOneWidget);
  });

  testWidgets('startup skeleton shows while bootstrap is pending', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final completer = Completer<AppStore>();
    await tester.pumpWidget(IebmBootstrapApp(bootstrap: () => completer.future));
    await tester.pump();

    expect(find.byKey(const ValueKey('startup-skeleton')), findsOneWidget);
    expect(find.text('Preparing your workspace...'), findsOneWidget);
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.byType(Shimmer), findsWidgets);

    final store = await tester.runAsync(AppStore.bootstrap);
    completer.complete(store);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('startup errors show retry action', (tester) async {
    await tester.pumpWidget(
      IebmBootstrapApp(
        bootstrap: () async => throw StateError('disk failed'),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Could not start iEBM'), findsOneWidget);
    expect(find.textContaining('disk failed'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
