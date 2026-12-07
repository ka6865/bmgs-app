import 'package:bgms_mobile_app/features/board/board_detail_screen.dart';
import 'package:bgms_mobile_app/features/board/board_models.dart';
import 'package:bgms_mobile_app/features/board/board_repository.dart';
import 'package:bgms_mobile_app/features/board/board_safety.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends BoardRepository {
  int sent = 0;
  @override
  bool get canWrite => true;
  @override
  Future<BoardPostDetail> fetchPost(int postId, {bool refresh = false}) async =>
      BoardPostDetail.fromJson({
        'post': {
          'id': postId,
          'title': '게시글',
          'contentText': '본문',
          'author': '글쓴이',
        },
        'comments': [
          {'id': 1, 'author': '악성유저', 'content': '나쁜 댓글'},
          {'id': 2, 'author': '정상유저', 'content': '좋은 댓글'},
        ],
      });
  @override
  Future<String?> fetchContentHtml(int postId) async => null;
  @override
  Future<BoardCommentPage> fetchComments(int postId, {String? cursor}) async {
    final post = await fetchPost(postId);
    return BoardCommentPage(
      items: post.comments,
      totalCount: post.comments.length,
      hasMore: false,
    );
  }

  @override
  Future<void> createComment({
    required int postId,
    required String content,
    int? parentId,
  }) async => sent++;
}

Future<void> _open(WidgetTester tester, _Repository repo) async {
  tester.view.physicalSize = const Size(2400, 6000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: BoardDetailScreen(postId: 1, repository: repo)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BoardSafety.reset();
  });

  testWidgets('댓글 작성자를 차단하면 숨기고 저장하며, 글 작성자 차단은 본문을 가린다', (tester) async {
    await _open(tester, _Repository());
    expect(find.text('나쁜 댓글'), findsOneWidget);

    final block = find.text('차단').first;
    await tester.ensureVisible(block);
    await tester.tap(block);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '차단'));
    await tester.pumpAndSettle();
    expect(find.text('나쁜 댓글'), findsNothing);
    expect(find.text('좋은 댓글'), findsOneWidget);
    expect(find.text('차단한 사용자의 댓글 1개 숨김 · 관리'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('board.blockedAuthors'), ['악성유저']);

    await tester.ensureVisible(find.text('작성자 차단'));
    await tester.tap(find.text('작성자 차단'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '차단'));
    await tester.pumpAndSettle();
    expect(find.text('차단한 사용자의 글입니다'), findsOneWidget);
    expect(find.text('본문'), findsNothing);

    await tester.tap(find.text('차단 해제'));
    await tester.pumpAndSettle();
    expect(find.text('본문'), findsOneWidget);
  });

  testWidgets('규칙에 동의하지 않으면 댓글을 보내지 않고, 한 번 동의하면 다시 묻지 않는다', (tester) async {
    final repo = _Repository();
    await _open(tester, repo);
    Future<void> send() async {
      await tester.enterText(find.byType(TextField), '댓글');
      await tester.ensureVisible(find.text('댓글 등록'));
      await tester.tap(find.text('댓글 등록'));
      await tester.pumpAndSettle();
    }

    await send();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(repo.sent, 0);

    await send();
    await tester.tap(find.text('동의하고 계속'));
    await tester.pumpAndSettle();
    expect(repo.sent, 1);

    await send();
    expect(find.text('커뮤니티 이용 규칙'), findsNothing);
    expect(repo.sent, 2);
  });
}
