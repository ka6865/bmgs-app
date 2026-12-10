import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/platform/orientation_policy.dart';
import 'core/providers.dart';
import 'core/theme/app_theme.dart';
import 'features/notifications/notification_providers.dart';
import 'navigation/app_router.dart';

/// 앱 루트. ProviderScope를 스스로 포함하므로 호출부에서 감쌀 필요가 없다.
class BgmsApp extends StatelessWidget {
  const BgmsApp({super.key, this.enableSuggestions = true});

  /// 닉네임 자동완성 사용 여부. 위젯 테스트는 false로 두어 네트워크를 타지 않는다.
  final bool enableSuggestions;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: _BgmsAppView(enableSuggestions: enableSuggestions),
    );
  }
}

class _BgmsAppView extends ConsumerStatefulWidget {
  const _BgmsAppView({required this.enableSuggestions});

  final bool enableSuggestions;

  @override
  ConsumerState<_BgmsAppView> createState() => _BgmsAppViewState();
}

class _BgmsAppViewState extends ConsumerState<_BgmsAppView>
    with WidgetsBindingObserver {
  // 기존 동작을 유지하기 위해 라우터 인스턴스를 화면 수명과 함께 둔다.
  // enableSuggestions는 위젯 테스트가 네트워크를 타지 않도록 하는 스위치다.
  late final GoRouter _router = createAppRouter(
    enableSuggestions: widget.enableSuggestions,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkNotifications();
    _setUpPush();
  }

  /// 로그인한 계정에 이 기기를 푸시 대상으로 등록하고, 알림 탭을 게시글로 연결한다.
  void _setUpPush() {
    final push = ref.read(pushServiceProvider);
    push.listenTaps((postId) => _router.go('/board/$postId'));
    ref.listenManual(authSessionProvider, (previous, next) {
      final session = next.value;
      if (session == null) return;
      // 토큰 갱신 이벤트마다 다시 등록하지 않도록 계정이 바뀔 때만 등록한다.
      if (previous?.value?.user.id == session.user.id) return;
      push.register(session.accessToken);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _checkNotifications();
    }
  }

  /// 앱이 앞으로 나올 때 확인 주기가 지났으면 즐겨찾기 전적을 다시 확인한다.
  ///
  /// 실패는 서비스 내부에서 로깅하고 넘긴다. 알림은 보조 기능이므로 앱 시작을 막지 않는다.
  void _checkNotifications() {
    Future<void>(() async {
      await ref.read(notificationControllerProvider).checkIfDue();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'BGMS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: _router,
      builder: (context, child) {
        OrientationPolicy.setWide(
          MediaQuery.sizeOf(context).shortestSide >= 600,
        );
        return GestureDetector(
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child,
        );
      },
    );
  }
}
