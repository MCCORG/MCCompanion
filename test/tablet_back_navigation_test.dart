import 'package:MCCompanion/screens/app_shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _TestDesktopShellHarness extends StatefulWidget {
  final bool isDesktop;
  final int initialPage;

  const _TestDesktopShellHarness({
    super.key,
    this.isDesktop = true,
    this.initialPage = 0,
  });

  @override
  State<_TestDesktopShellHarness> createState() =>
      _TestDesktopShellHarnessState();
}

class _TestDesktopShellHarnessState extends State<_TestDesktopShellHarness> {
  static const int _pageHome = 0;

  final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
  final ValueNotifier<bool> nestedCanPop = ValueNotifier(false);
  late final ValueNotifier<int> pageIndex = ValueNotifier(widget.initialPage);

  late final DesktopNavGuard navGuard = DesktopNavGuard(
    () => navKey.currentState,
    onStackChanged: _onNestedNavStackChanged,
  );

  void _onNestedNavStackChanged(bool canPop) {
    if (!mounted) return;
    nestedCanPop.value = canPop;
  }

  bool get _canPop => pageIndex.value == _pageHome;

  void goTo(int page) {
    navKey.currentState?.popUntil((r) => r.isFirst);
    setState(() => pageIndex.value = page);
  }

  void _handlePop() {
    if (tryPopNestedNavigator(navKey.currentState)) {
      return;
    }
    if (pageIndex.value != _pageHome) {
      goTo(_pageHome);
    }
  }

  void pushDetail(String label, {bool blockPop = false}) {
    navKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PopScope(
          canPop: !blockPop,
          child: Scaffold(body: Center(child: Text(label))),
        ),
      ),
    );
  }

  @override
  void dispose() {
    nestedCanPop.dispose();
    pageIndex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: nestedCanPop,
      builder: (_, hasNestedRoute, child) => PopScope(
        key: const ValueKey('root_pop_scope'),
        canPop: shouldAllowRootPop(
          canPopPage: _canPop,
          isDesktop: widget.isDesktop,
          hasNestedRoute: hasNestedRoute,
        ),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _handlePop();
        },
        child: child!,
      ),
      child: widget.isDesktop
          ? Navigator(
              key: navKey,
              observers: [navGuard],
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => ValueListenableBuilder<int>(
                  valueListenable: pageIndex,
                  builder: (_, index, _) =>
                      Scaffold(body: Center(child: Text('tab:$index'))),
                ),
              ),
            )
          : Scaffold(body: Center(child: Text('mobile:${pageIndex.value}'))),
    );
  }
}

void main() {
  late int systemPopCount;

  setUp(() {
    systemPopCount = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemNavigator.pop') {
            systemPopCount++;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets(
    'back on detail screen from home pops detail instead of exiting',
    (tester) async {
      final key = GlobalKey<_TestDesktopShellHarnessState>();
      await tester.pumpWidget(
        MaterialApp(home: _TestDesktopShellHarness(key: key)),
      );
      await tester.pumpAndSettle();

      expect(find.text('tab:0'), findsOneWidget);
      expect(key.currentState!.nestedCanPop.value, isFalse);

      key.currentState!.pushDetail('ServerDetail');
      await tester.pumpAndSettle();

      expect(find.text('ServerDetail'), findsOneWidget);
      expect(key.currentState!.nestedCanPop.value, isTrue);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(systemPopCount, 0);
      expect(find.text('ServerDetail'), findsNothing);
      expect(find.text('tab:0'), findsOneWidget);
      expect(key.currentState!.nestedCanPop.value, isFalse);
    },
  );

  testWidgets(
    'back on detail screen from non-home tab pops detail and stays on tab',
    (tester) async {
      final key = GlobalKey<_TestDesktopShellHarnessState>();
      await tester.pumpWidget(
        MaterialApp(home: _TestDesktopShellHarness(key: key, initialPage: 4)),
      );
      await tester.pumpAndSettle();

      expect(find.text('tab:4'), findsOneWidget);

      key.currentState!.pushDetail('UserSearch');
      await tester.pumpAndSettle();

      expect(find.text('UserSearch'), findsOneWidget);
      expect(key.currentState!.nestedCanPop.value, isTrue);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(systemPopCount, 0);
      expect(find.text('UserSearch'), findsNothing);
      expect(find.text('tab:4'), findsOneWidget);
      expect(key.currentState!.pageIndex.value, 4);
      expect(key.currentState!.nestedCanPop.value, isFalse);

      // Next back press returns from non-home tab to home.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(systemPopCount, 0);
      expect(find.text('tab:0'), findsOneWidget);
      expect(key.currentState!.pageIndex.value, 0);
    },
  );

  testWidgets('back on stacked detail screens pops one route at a time', (
    tester,
  ) async {
    final key = GlobalKey<_TestDesktopShellHarnessState>();
    await tester.pumpWidget(
      MaterialApp(home: _TestDesktopShellHarness(key: key, initialPage: 4)),
    );
    await tester.pumpAndSettle();

    key.currentState!.pushDetail('Detail1');
    await tester.pumpAndSettle();
    key.currentState!.pushDetail('Detail2');
    await tester.pumpAndSettle();

    expect(find.text('Detail2'), findsOneWidget);
    expect(key.currentState!.nestedCanPop.value, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(systemPopCount, 0);
    expect(find.text('Detail2'), findsNothing);
    expect(find.text('Detail1'), findsOneWidget);
    expect(key.currentState!.nestedCanPop.value, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(systemPopCount, 0);
    expect(find.text('Detail1'), findsNothing);
    expect(find.text('tab:4'), findsOneWidget);
    expect(key.currentState!.nestedCanPop.value, isFalse);
  });

  testWidgets('back press after returning to home root exits the app', (
    tester,
  ) async {
    final key = GlobalKey<_TestDesktopShellHarnessState>();
    await tester.pumpWidget(
      MaterialApp(home: _TestDesktopShellHarness(key: key)),
    );
    await tester.pumpAndSettle();

    key.currentState!.pushDetail('ServerDetail');
    await tester.pumpAndSettle();

    // First back pops detail screen back to home root.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(systemPopCount, 0);
    expect(find.text('tab:0'), findsOneWidget);

    // Second back at home root invokes SystemNavigator.pop.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(systemPopCount, 1);
  });

  testWidgets('nested route with its own PopScope can intercept maybePop', (
    tester,
  ) async {
    final key = GlobalKey<_TestDesktopShellHarnessState>();
    await tester.pumpWidget(
      MaterialApp(home: _TestDesktopShellHarness(key: key, initialPage: 4)),
    );
    await tester.pumpAndSettle();

    key.currentState!.pushDetail('GuardedDetail', blockPop: true);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(systemPopCount, 0);
    expect(find.text('GuardedDetail'), findsOneWidget);
    expect(key.currentState!.pageIndex.value, 4);
    expect(key.currentState!.nestedCanPop.value, isTrue);
  });

  testWidgets('resizing from tablet to phone does not leave stale canPop', (
    tester,
  ) async {
    final key = GlobalKey<_TestDesktopShellHarnessState>();
    await tester.pumpWidget(
      MaterialApp(home: _TestDesktopShellHarness(key: key, isDesktop: true)),
    );
    await tester.pumpAndSettle();

    key.currentState!.pushDetail('ServerDetail');
    await tester.pumpAndSettle();
    expect(key.currentState!.nestedCanPop.value, isTrue);

    // Switch to phone layout while nestedCanPop was true.
    await tester.pumpWidget(
      MaterialApp(home: _TestDesktopShellHarness(key: key, isDesktop: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('mobile:0'), findsOneWidget);
    final popScope = tester.widget<PopScope<dynamic>>(
      find.byKey(const ValueKey('root_pop_scope')),
    );
    expect(popScope.canPop, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(systemPopCount, 1);
  });

  testWidgets('disposing immediately after nested push does not throw', (
    tester,
  ) async {
    final key = GlobalKey<_TestDesktopShellHarnessState>();
    await tester.pumpWidget(
      MaterialApp(home: _TestDesktopShellHarness(key: key)),
    );
    await tester.pumpAndSettle();

    key.currentState!.pushDetail('ServerDetail');
    // Dispose before the microtask in DesktopNavGuard runs.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
