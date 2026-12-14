import 'package:bgms_mobile_app/app.dart';
import 'package:bgms_mobile_app/core/config/app_config.dart';
import 'package:bgms_mobile_app/features/stats/widgets/match_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (AppConfig.local.canInitializeSupabase) {
      await Supabase.initialize(
        url: AppConfig.local.supabaseUrl!,
        publishableKey: AppConfig.local.supabaseAnonKey!,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
    }
  });

  testWidgets('출시 점검 · 주요 경로와 전적 첫 표시 시간', (tester) async {
    final watch = Stopwatch()..start();
    await tester.pumpWidget(const BgmsApp(enableSuggestions: false));
    final router = GoRouter.of(tester.element(find.byType(NavigationBar)));
    Future<void> waitFor(Finder target) async {
      for (int i = 0; i < 300 && target.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(target, findsWidgets);
    }

    Future<void> shot(String name) async {
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await binding.takeScreenshot('review_$name');
    }

    for (int run = 0; run < 3; run++) {
      if (run != 0) {
        router.go('/stats');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        watch.reset();
        router.go('/');
      }
      await waitFor(find.text('닉네임 검색'));
      debugPrint('REVIEW home_ms=${watch.elapsedMilliseconds}');
      if (run == 0) {
        for (final path in const [
          '/',
          '/stats',
          '/maps',
          '/codex',
          '/board',
          '/rankings',
          '/my',
          '/support',
          '/notifications',
          '/crates',
          '/hotdrop',
          '/tools/weapons',
          '/meta',
          '/meta/loadouts',
        ]) {
          router.go(path);
          await shot(
            path == '/' ? 'home' : path.substring(1).replaceAll('/', '_'),
          );
        }
        router.go('/');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
      }
      watch.reset();
      router.go('/stats?nickname=TGLTN&platform=steam');
      await waitFor(find.text('AI 분석'));
      debugPrint('REVIEW profile_ms=${watch.elapsedMilliseconds}');
      await waitFor(find.byType(MatchCard));
      debugPrint('REVIEW matches_ms=${watch.elapsedMilliseconds}');
      final cards = tester.widgetList<MatchCard>(find.byType(MatchCard));
      final complete = cards.where((card) {
        final match = card.match;
        return !match.isFallback &&
            match.rank != null &&
            match.damage != null &&
            match.kills != null;
      });
      debugPrint('REVIEW complete_cards=${complete.length}/${cards.length}');
      if (run == 0) {
        await shot('history');
        for (final section in ['요약', 'AI 분석']) {
          await tester.ensureVisible(find.text(section));
          await tester.tap(find.text(section));
          await shot(section == '요약' ? 'summary' : 'coaching');
        }
      }
      router.go('/');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }
  });
}
