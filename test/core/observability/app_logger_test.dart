import 'package:bgms_mobile_app/core/observability/app_logger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('진단에는 횟수만 기록하고 메모리 로그는 최근 100개로 제한한다', () async {
    final prefs = await SharedPreferences.getInstance();
    await LocalMetric.review.increment();
    await LocalMetric.review.increment();
    expect(LocalMetric.review.count(prefs), 2);
    expect(prefs.getKeys(), {'bgms_metric_review'});
    final logger = InMemoryAppLogger();
    for (int i = 0; i < 101; i++) {
      logger.info('$i');
    }
    expect(logger.entries.length, 100);
    expect(logger.entries.first.message, '1');
  });

  test('InMemoryAppLogger records error entries with context', () {
    final logger = InMemoryAppLogger();
    final error = StateError('network failed');
    final stackTrace = StackTrace.current;

    logger.error(
      '전적 조회 실패',
      error: error,
      stackTrace: stackTrace,
      context: {'feature': 'stats'},
    );

    expect(logger.entries, hasLength(1));
    expect(logger.entries.single.level, AppLogLevel.error);
    expect(logger.entries.single.message, '전적 조회 실패');
    expect(logger.entries.single.error, same(error));
    expect(logger.entries.single.stackTrace, same(stackTrace));
    expect(logger.entries.single.context['feature'], 'stats');
  });

  test(
    'AppObservability forwards uncaught errors to the configured logger',
    () {
      final logger = InMemoryAppLogger();
      final error = ArgumentError('bad input');
      final stackTrace = StackTrace.current;

      AppObservability.configure(logger: logger);
      AppObservability.recordError(
        error,
        stackTrace,
        context: {'source': 'test'},
      );

      expect(logger.entries, hasLength(1));
      expect(logger.entries.single.level, AppLogLevel.error);
      expect(logger.entries.single.message, '처리되지 않은 오류가 발생했습니다.');
      expect(logger.entries.single.error, same(error));
      expect(logger.entries.single.context['source'], 'test');
    },
  );
}
