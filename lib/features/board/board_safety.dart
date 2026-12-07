import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';

/// 게시판 사용자 차단과 커뮤니티 규칙 동의(App Store 1.2 UGC 요건).
///
/// shortcut: 서버가 작성자 ID를 내려주지 않아 표시 닉네임으로 기기에만 저장한다.
/// 닉네임을 바꾸면 차단이 풀리고 익명 글은 한꺼번에 가려진다. 서버 차단 API가 생기면 계정 ID로 옮긴다.
class BoardSafety {
  BoardSafety._();

  static const _blockedKey = 'board.blockedAuthors';
  static const _termsKey = 'board.termsAccepted';

  /// 차단한 작성자 닉네임. 화면은 이 값을 구독해 즉시 다시 그린다.
  static final blocked = ValueNotifier<Set<String>>(const {});
  static bool _termsAccepted = false;
  static bool _loaded = false;

  static Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      // 저장소를 못 쓰면 이번 실행 동안만 메모리에 유지한다.
      return null;
    }
  }

  // Future 대신 완료 여부만 기억한다. 같은 Future를 여러 곳에서 재사용하지 않으면
  // 중복 로드가 생길 수 있지만 읽기뿐이라 무해하다.
  static Future<void> load() async {
    if (_loaded) return;
    final prefs = await _prefs();
    if (_loaded) return;
    blocked.value = {...?prefs?.getStringList(_blockedKey)};
    _termsAccepted = prefs?.getBool(_termsKey) ?? false;
    _loaded = true;
  }

  static bool isBlocked(String author) => blocked.value.contains(author);

  static Future<void> setBlocked(String author, bool value) async {
    await load();
    final next = {...blocked.value};
    value ? next.add(author) : next.remove(author);
    blocked.value = next;
    await (await _prefs())?.setStringList(_blockedKey, next.toList());
  }

  /// 차단 확인 후 차단한다. 차단했으면 true.
  static Future<bool> confirmBlock(BuildContext context, String author) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$author 차단'),
        content: const Text(
          '이 사용자의 글과 댓글이 이 기기에서 보이지 않습니다. '
          '커뮤니티 화면의 차단 목록에서 언제든 해제할 수 있습니다.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('차단'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    await setBlocked(author, true);
    return true;
  }

  /// 차단 목록을 보여주고 해제할 수 있게 한다.
  static Future<void> showBlockedList(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('차단한 사용자'),
      content: ValueListenableBuilder<Set<String>>(
        valueListenable: blocked,
        builder: (context, names, _) => names.isEmpty
            ? const Text('차단한 사용자가 없습니다.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final name in names)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(name),
                      trailing: TextButton(
                        onPressed: () => setBlocked(name, false),
                        child: const Text('해제'),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기'),
        ),
      ],
    ),
  );

  /// 처음 글·댓글을 쓰기 전에 커뮤니티 규칙 동의를 받는다. 동의했으면 true.
  static Future<bool> ensureTermsAccepted(BuildContext context) async {
    await load();
    if (_termsAccepted || !context.mounted) return _termsAccepted;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('커뮤니티 이용 규칙'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '욕설, 비방, 음란물, 혐오 표현, 불법 프로그램 홍보 등 부적절한 글과 댓글은 '
              '허용하지 않습니다. 신고된 내용은 검토 후 삭제되며 작성자는 이용이 제한될 수 있습니다.',
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => launchUrl(
                Uri.parse(AppConfig.local.termsUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('이용약관 전문 보기'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('동의하고 계속'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    _termsAccepted = true;
    await (await _prefs())?.setBool(_termsKey, true);
    return true;
  }

  @visibleForTesting
  static void reset() {
    _loaded = false;
    _termsAccepted = false;
    blocked.value = const {};
  }
}
