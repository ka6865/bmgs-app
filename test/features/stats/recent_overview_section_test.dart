import 'dart:convert';
import 'dart:io';

import 'package:bgms_mobile_app/core/theme/bgms_theme.dart';
import 'package:bgms_mobile_app/features/stats/player_stats_models.dart';
import 'package:bgms_mobile_app/features/stats/widgets/match_card.dart';
import 'package:bgms_mobile_app/features/stats/widgets/recent_overview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<MatchSummary> _fixtureMatches() {
  final json =
      jsonDecode(
            File(
              'test/fixtures/matches_summary_death_response.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  return [
    for (final row in (json['summaries'] as List).cast<Map<String, dynamic>>())
      MatchSummary.fromJson(row['matchId'] as String, row),
  ];
}

void main() {
  testWidgets('최근 20경기 블록과 사망 줄을 휴대폰 폭에서 그린다', (tester) async {
    tester.view.physicalSize = const Size(375 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final matches = _fixtureMatches();
    final death = matches.firstWhere((m) => m.death != null);
    final profile = PlayerStatsProfile.fromJson({
      'nickname': 'kangheesung_',
      'platform': 'steam',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: BgmsTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                MatchCard(
                  match: death,
                  profile: profile,
                  repeatKillerOrdinal: 2,
                ),
                RecentOverviewSection(matches: matches, platform: 'steam'),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('최근 세션'), findsOneWidget);
    expect(find.text('맵별 성적'), findsOneWidget);
    expect(find.text('함께한 팀원'), findsOneWidget);
    expect(find.textContaining('사망 '), findsOneWidget);
    expect(find.textContaining('같은 상대 2번째'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
