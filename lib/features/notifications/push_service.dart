import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/network/bgms_api_client.dart';
import '../../core/observability/app_logger.dart';
import 'notification_presenter.dart';

/// iOS 서버 푸시(게시글·댓글 알림)의 기기 등록과 탭 처리.
///
/// 실패는 로그만 남긴다. 푸시는 보조 기능이라 로그인·로그아웃 흐름을 막지 않는다.
class PushService {
  PushService({
    required this._client,
    required this._presenter,
    this._channel = const MethodChannel('kr.bgms.app/push'),
    this._platform,
  });

  final BgmsApiClient _client;
  final NotificationPresenter _presenter;
  final MethodChannel _channel;
  final TargetPlatform? _platform;
  String? _token;

  bool get _supported =>
      !kIsWeb && (_platform ?? defaultTargetPlatform) == TargetPlatform.iOS;

  // 개발 빌드 토큰은 APNs sandbox에서만 유효하다.
  static String get _environment => kReleaseMode ? 'production' : 'sandbox';

  /// 로그인 상태에서 알림 권한을 받고 이 기기 토큰을 계정에 등록한다.
  Future<void> register(String accessToken) async {
    if (!_supported) return;
    try {
      if (!await _presenter.requestPermission()) return;
      final token = await _channel.invokeMethod<String>('register');
      if (token == null || token.isEmpty) return;
      await _client.registerPushToken(
        token: token,
        environment: _environment,
        accessToken: accessToken,
      );
      _token = token;
    } catch (error, stackTrace) {
      _log('register', error, stackTrace);
    }
  }

  /// 로그아웃 직전에 호출한다. 이 기기로 이전 계정 알림이 오지 않게 한다.
  Future<void> unregister(String accessToken) async {
    final token = _token;
    if (token == null) return;
    try {
      await _client.deletePushToken(token: token, accessToken: accessToken);
      _token = null;
    } catch (error, stackTrace) {
      _log('unregister', error, stackTrace);
    }
  }

  /// 알림을 탭하면 게시글 ID를 넘긴다. 앱이 꺼진 상태에서 탭한 알림도 처리한다.
  void listenTaps(void Function(int postId) onTap) {
    if (!_supported) return;
    Future<void> take() async {
      try {
        final postId = await _channel.invokeMethod<int>('takeTappedPostId');
        if (postId != null) onTap(postId);
      } catch (error, stackTrace) {
        _log('tap', error, stackTrace);
      }
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'tapped') await take();
    });
    take();
  }

  void _log(String operation, Object error, StackTrace stackTrace) {
    AppObservability.logger.warning(
      '푸시 알림 처리에 실패했습니다.',
      error: error,
      stackTrace: stackTrace,
      context: {'feature': 'push', 'operation': operation},
    );
  }
}
