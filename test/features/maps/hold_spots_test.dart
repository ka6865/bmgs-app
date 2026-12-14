import 'dart:convert';
import 'dart:io';

import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/features/maps/hold_spots_layer.dart';
import 'package:bgms_mobile_app/features/maps/map_models.dart';
import 'package:bgms_mobile_app/features/maps/maps_repository.dart';
import 'package:bgms_mobile_app/features/maps/maps_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http_adapter.dart';

class _Repository extends MapsRepository {
  _Repository(FakeHttpAdapter adapter)
    : super(
        client: BgmsApiClient(
          baseUrl: 'https://bgms.kr',
          dio: createFakeDio(adapter),
        ),
      );

  @override
  Future<Map<String, List<String>>> fetchMapCategorySettings() async => {};
}

void main() {
  late FakeHttpAdapter adapter;
  setUp(() => adapter = FakeHttpAdapter());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MapsScreen(repository: _Repository(adapter))),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('꿀자리를 켜면 조건별로 요청하고 칸을 그린다', (tester) async {
    adapter.stub(
      '/api/pubg/hold-spots',
      jsonDecode(
        File('test/fixtures/hold_spots_erangel.json').readAsStringSync(),
      ),
    );
    await pump(tester);
    expect(
      adapter.requestedPaths.where((p) => p.contains('hold-spots')),
      isEmpty,
    );

    await tester.tap(find.widgetWithText(FilterChip, '꿀자리'));
    await tester.pumpAndSettle();
    final raw = jsonDecode(
      File('test/fixtures/hold_spots_erangel.json').readAsStringSync(),
    );
    final count = (raw['snapshot']['spots'] as List).length;
    expect(find.textContaining('많이 버틴 $count곳'), findsOneWidget);
    expect(find.byType(HoldSpotsOverlay), findsOneWidget);
    expect(find.bySemanticsLabel('꿀자리 1위'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '듀오'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '경쟁'));
    await tester.pumpAndSettle();
    expect(adapter.requestedPaths.where((p) => p.contains('hold-spots')), [
      endsWith('map=erangel&size=4&mode=auto'),
      endsWith('map=erangel&size=2&mode=auto'),
      endsWith('map=erangel&size=2&mode=competitive'),
    ]);
  });

  testWidgets('작은 화면에서 순위를 선택하면 정밀 지도가 확대되고 다음 위치와 상세를 확인한다', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    adapter.stub(
      '/api/pubg/hold-spots',
      jsonDecode(
        File('test/fixtures/hold_spots_erangel.json').readAsStringSync(),
      ),
    );
    await pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, '꿀자리'));
    await tester.pumpAndSettle();
    final ranks = find.text('꿀자리 순위로 찾기');
    await tester.ensureVisible(ranks);
    await tester.pumpAndSettle();
    await tester.tap(ranks);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('1위'));
    await tester.tap(find.text('1위'));
    await tester.pumpAndSettle();
    HoldSpotsOverlay overlay() =>
        tester.widget<HoldSpotsOverlay>(find.byType(HoldSpotsOverlay));
    expect(overlay().scale, greaterThan(1));
    expect(overlay().selected, 0);
    await tester.tap(find.byTooltip('다음 꿀자리'));
    await tester.pumpAndSettle();
    expect(overlay().selected, 1);
    await tester.tap(find.textContaining('172회'));
    await tester.pumpAndSettle();
    expect(find.text('꿀자리 2위'), findsOneWidget);
    Navigator.pop(tester.element(find.text('꿀자리 2위')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('지도 전체 보기'));
    await tester.pumpAndSettle();
    expect(overlay().scale, 1);
    expect(overlay().selected, isNull);
    await tester.tap(find.byTooltip('정밀 지도 닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(HoldSpotsOverlay), findsOneWidget);
    expect(
      adapter.requestedPaths.where((p) => p.contains('hold-spots')),
      hasLength(1),
    );
  });

  testWidgets('전체 화면 버튼으로 열어도 꿀자리 레이어가 유지된다', (tester) async {
    adapter.stub(
      '/api/pubg/hold-spots',
      jsonDecode(
        File('test/fixtures/hold_spots_erangel.json').readAsStringSync(),
      ),
    );
    await pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, '꿀자리'));
    await tester.pumpAndSettle();
    final expand = find.byTooltip('지도 전체 화면');
    await tester.ensureVisible(expand);
    await tester.pumpAndSettle();
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.byTooltip('정밀 지도 닫기'), findsOneWidget);
    expect(find.byType(HoldSpotsOverlay), findsOneWidget);
    expect(find.bySemanticsLabel('꿀자리 1위'), findsOneWidget);
  });

  testWidgets('실패하면 서버 메시지를 보여주고 칸을 그리지 않는다', (tester) async {
    adapter.stub('/api/pubg/hold-spots', {
      'error': '꿀자리 데이터를 불러오지 못했습니다.',
    }, statusCode: 503);
    await pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, '꿀자리'));
    await tester.pumpAndSettle();
    expect(find.textContaining('꿀자리 데이터를 불러오지 못했습니다.'), findsOneWidget);
    expect(find.byType(HoldSpotsOverlay), findsNothing);
  });

  testWidgets('데이터가 없으면(null) 빈 상태를 알린다', (tester) async {
    // 운영 null(JSON)은 클라이언트에서 빈 맵이 된다.
    adapter.stub('/api/pubg/hold-spots', <String, dynamic>{});
    await pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, '꿀자리'));
    await tester.pumpAndSettle();
    expect(find.text('이 조건으로 수집된 경기가 아직 없습니다.'), findsOneWidget);
    expect(bgmsMapCatalog.first.id, 'Erangel');
  });
}
