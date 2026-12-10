import 'package:bgms_mobile_app/core/network/bgms_api_client.dart';
import 'package:bgms_mobile_app/features/notifications/notification_models.dart';
import 'package:bgms_mobile_app/features/notifications/notification_presenter.dart';
import 'package:bgms_mobile_app/features/notifications/push_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http_adapter.dart';

class _Presenter implements NotificationPresenter {
  _Presenter(this.granted);
  final bool granted;

  @override
  Future<bool> requestPermission() async => granted;

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<void> show(BgmsNotification notification) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/push');
  final token = 'ab' * 32;
  late FakeHttpAdapter adapter;
  late List<String> calls;
  int? tappedPostId;

  PushService build({bool granted = true, TargetPlatform? platform}) {
    return PushService(
      client: BgmsApiClient(
        baseUrl: 'https://bgms.kr',
        dio: createFakeDio(adapter),
      ),
      presenter: _Presenter(granted),
      channel: channel,
      platform: platform ?? TargetPlatform.iOS,
    );
  }

  setUp(() {
    adapter = FakeHttpAdapter(
      responses: {
        '/api/mobile/push-tokens': {'success': true},
      },
    );
    calls = [];
    tappedPostId = 7;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'register') return token;
          if (call.method == 'takeTappedPostId') {
            final value = tappedPostId;
            tappedPostId = null;
            return value;
          }
          return null;
        });
  });

  test('권한을 받으면 기기 토큰을 계정에 등록하고 로그아웃 때 지운다', () async {
    final push = build();
    await push.register('access');

    final post = adapter.recordedRequests.single;
    expect(post.method, 'POST');
    expect(post.data, {'token': token, 'environment': 'sandbox'});
    expect(post.headers['Authorization'], 'Bearer access');

    await push.unregister('access');
    final delete = adapter.recordedRequests.last;
    expect(delete.method, 'DELETE');
    expect(delete.data, {'token': token});
  });

  test('권한을 거부하면 토큰을 요청하지 않는다', () async {
    await build(granted: false).register('access');
    expect(calls, isEmpty);
    expect(adapter.recordedRequests, isEmpty);
  });

  test('iOS가 아니면 아무것도 하지 않는다', () async {
    await build(platform: TargetPlatform.android).register('access');
    expect(calls, isEmpty);
  });

  test('등록한 적 없으면 로그아웃 때 서버를 부르지 않는다', () async {
    await build().unregister('access');
    expect(adapter.recordedRequests, isEmpty);
  });

  test('앱 시작 전에 탭한 알림의 게시글로 이동한다', () async {
    final opened = <int>[];
    build().listenTaps(opened.add);
    await pumpEventQueue();
    expect(opened, [7]);
  });
}
