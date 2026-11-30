import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skytrails/features/navigation/root_tab_shell.dart';
import 'package:skytrails/features/navigation/widgets/liquid_glass_nav_bar.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  List<Widget> stubPages() => [
        Builder(
          builder: (ctx) {
            final scope = RootShellScope.of(ctx);
            return Center(
              child: Text(
                'HomePage tablet=${scope?.isTabletTopNav} bottom=${scope?.bottomPadding}',
              ),
            );
          },
        ),
        const Center(child: Text('WatchlistPage')),
        const Center(child: Text('IdPage')),
      ];

  group('Responsive iOS Liquid Glass Navigation', () {
    testWidgets('Tablet uses top floating Liquid Glass segmented pill bar',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(home: RootTabShell(pages: stubPages())),
      );
      await tester.pump();

      expect(find.byType(LiquidGlassTabletTopBar), findsOneWidget);
      expect(find.byType(LiquidGlassPhoneBottomBar), findsNothing);
      expect(find.text('HomePage tablet=true bottom=20.0'), findsOneWidget);

      final barRect =
          tester.getRect(find.byType(LiquidGlassTabletTopBar));
      expect(barRect.top, lessThan(80));
      expect(barRect.center.dx, closeTo(512, 4));
      expect(find.text('Watchlist'), findsOneWidget);
      expect(find.text('Identification'), findsOneWidget);
    });

    testWidgets('Phone uses bottom floating Liquid Glass dock bar',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(home: RootTabShell(pages: stubPages())),
      );
      await tester.pump();

      expect(find.byType(LiquidGlassPhoneBottomBar), findsOneWidget);
      expect(find.byType(LiquidGlassTabletTopBar), findsNothing);
      expect(find.text('HomePage tablet=false bottom=94.0'), findsOneWidget);

      final dockRect =
          tester.getRect(find.byType(LiquidGlassPhoneBottomBar));
      expect(dockRect.bottom, greaterThan(800));
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Watchlist'), findsOneWidget);
      expect(find.text('Identification'), findsOneWidget);
    });

    testWidgets('LiquidGlassTabletTopBar & LiquidGlassPhoneBottomBar handle selection taps',
        (tester) async {
      var tabletSelected = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LiquidGlassTabletTopBar(
                selectedIndex: 0,
                onTap: (i) => tabletSelected = i,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Identification'));
      expect(tabletSelected, 2);

      var phoneSelected = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LiquidGlassPhoneBottomBar(
                selectedIndex: 0,
                onTap: (i) => phoneSelected = i,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Watchlist'));
      expect(phoneSelected, 1);
    });
  });
}
