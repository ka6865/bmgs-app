import 'dart:convert';
import 'dart:io';
import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/core/theme/app_theme.dart';
import 'package:bgms_mobile_app/features/stats/stats_detail_screen.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_repository.dart';
import 'package:bgms_mobile_app/features/stats/match_detail_screen.dart';
import 'package:bgms_mobile_app/features/stats/match_detail_repository.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'support/fake_http_adapter.dart';
import 'package:bgms_mobile_app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  void narrow(WidgetTester tester) {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final section in ['매치', '요약', 'AI 분석', '상세']) {
    testWidgets('전적 확대 $section', (tester) async {
      narrow(tester);
      Map<String, dynamic> fixture(String name) =>
          jsonDecode(
                File('test/fixtures/${name}_response.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final player = fixture('player');
      const nickname = 'Player_LongName_123456';
      final record = fixture('match');
      final adapter = FakeHttpAdapter()
        ..stub('/api/pubg/player', {
          ...player,
          'nickname': nickname,
          'recentMatches': ['abc'],
        })
        ..stub('/api/pubg/matches-summary', {
          'summaries': {'abc': record},
        })
        ..stub('/api/pubg/match', record);
      final client = BgmsApiClient(
        baseUrl: 'https://bgms.kr',
        dio: createFakeDio(adapter),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: section == '상세'
              ? MatchDetailScreen(
                  matchId: 'abc',
                  nickname: nickname,
                  platform: 'steam',
                  summary: MatchSummary.fromJson('abc', record),
                  repository: MatchDetailRepository(client: client),
                )
              : StatsDetailScreen(
                  nickname: nickname,
                  platform: 'steam',
                  repository: PlayerStatsRepository(client: client),
                ),
        ),
      );
      await tester.pumpAndSettle();
      if (section != '상세') {
        await tester.ensureVisible(find.text(section));
        await tester.tap(find.text(section));
        await tester.pumpAndSettle();
      }
      for (int i = 0; i < 6; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -330));
        await tester.pumpAndSettle();
      }
    });
  }

  for (final path in [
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
    '/support/new',
  ]) {
    testWidgets('320 × 568, 글자 150% $path', (tester) async {
      narrow(tester);
      await tester.pumpWidget(const BgmsApp(enableSuggestions: false));
      final router = GoRouter.of(tester.element(find.byType(NavigationBar)));
      router.go(path);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(router.routeInformationProvider.value.uri.path, path);
      final scroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      if (scroll.evaluate().isNotEmpty) {
        await tester.drag(
          scroll.first,
          const Offset(0, -460),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
