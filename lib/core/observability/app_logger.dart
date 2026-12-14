import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LocalMetric {
  launch('앱 실행'),
  search('전적 조회 완료'),
  review('사망 장면 복기'),
  frameworkError('Flutter 오류'),
  uncaughtError('미처리 오류');

  const LocalMetric(this.label);
  final String label;
  String get _key => 'bgms_metric_$name';

  int count(SharedPreferences store) => store.getInt(_key) ?? 0;

  // 진단은 기기 내 누적 횟수만 보관한다. 원문, 경로, 계정 정보는 남기지 않는다.
  Future<void> increment() async {
    try {
      final store = await SharedPreferences.getInstance();
      await store.setInt(_key, count(store) + 1);
    } catch (_) {
      // 오류 처리 중 저장소 오류가 재귀적으로 보고되는 것을 막는다.
    }
  }
}

enum AppLogLevel { info, warning, error }

class AppLogEntry {
  const AppLogEntry({
    required this.level,
    required this.message,
    required this.occurredAt,
    this.error,
    this.stackTrace,
    this.context = const {},
  });

  final AppLogLevel level;
  final String message;
  final DateTime occurredAt;
  final Object? error;
  final StackTrace? stackTrace;
  final Map<String, Object?> context;
}

abstract class AppLogger {
  void info(String message, {Map<String, Object?> context = const {}});

  void warning(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  });

  void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  });
}

class InMemoryAppLogger implements AppLogger {
  final List<AppLogEntry> _entries = [];

  List<AppLogEntry> get entries => List.unmodifiable(_entries);

  @override
  void info(String message, {Map<String, Object?> context = const {}}) {
    _add(AppLogLevel.info, message, context: context);
  }

  @override
  void warning(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  }) {
    _add(
      AppLogLevel.warning,
      message,
      error: error,
      stackTrace: stackTrace,
      context: context,
    );
  }

  @override
  void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  }) {
    _add(
      AppLogLevel.error,
      message,
      error: error,
      stackTrace: stackTrace,
      context: context,
    );
  }

  void _add(
    AppLogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  }) {
    if (_entries.length >= 100) _entries.removeAt(0);
    _entries.add(
      AppLogEntry(
        level: level,
        message: message,
        occurredAt: DateTime.now(),
        error: error,
        stackTrace: stackTrace,
        context: Map.unmodifiable(context),
      ),
    );
  }
}

class DebugAppLogger extends InMemoryAppLogger {
  @override
  void info(String message, {Map<String, Object?> context = const {}}) {
    if (kReleaseMode) return;
    super.info(message, context: context);
    _debugLog(AppLogLevel.info, message, context: context);
  }

  @override
  void warning(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  }) {
    if (kReleaseMode) return;
    super.warning(
      message,
      error: error,
      stackTrace: stackTrace,
      context: context,
    );
    _debugLog(AppLogLevel.warning, message, error: error, context: context);
  }

  @override
  void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?> context = const {},
  }) {
    if (kReleaseMode) return;
    super.error(
      message,
      error: error,
      stackTrace: stackTrace,
      context: context,
    );
    _debugLog(AppLogLevel.error, message, error: error, context: context);
  }

  void _debugLog(
    AppLogLevel level,
    String message, {
    Object? error,
    Map<String, Object?> context = const {},
  }) {
    if (kReleaseMode) return;
    debugPrint(
      '[BGMS ${level.name}] $message ${context.isEmpty ? '' : context}',
    );
    if (error != null) debugPrint('  error: ${error.runtimeType}');
  }
}

class AppObservability {
  AppObservability._();

  static AppLogger _logger = DebugAppLogger();

  static AppLogger get logger => _logger;

  static void configure({AppLogger? logger}) {
    if (logger != null) _logger = logger;
  }

  static void recordError(
    Object error,
    StackTrace stackTrace, {
    Map<String, Object?> context = const {},
  }) {
    unawaited(LocalMetric.uncaughtError.increment());
    _logger.error(
      '처리되지 않은 오류가 발생했습니다.',
      error: error,
      stackTrace: stackTrace,
      context: context,
    );
  }

  static void configureFlutterErrorHandling() {
    FlutterError.onError = (details) {
      if (!kReleaseMode) FlutterError.presentError(details);
      unawaited(LocalMetric.frameworkError.increment());
      _logger.error(
        'Flutter 프레임워크 오류가 발생했습니다.',
        error: details.exception,
        stackTrace: details.stack,
        context: {
          'library': details.library,
          'context': details.context?.toString(),
        },
      );
    };
  }
}
