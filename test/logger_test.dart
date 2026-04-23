import 'dart:convert';
import 'dart:io';

import 'package:shipnotes/src/logger.dart';
import 'package:test/test.dart';

/// Minimal [IOSink] that buffers writes into a [StringBuffer] so tests
/// can inspect what a [Logger] would have written.
class _BufferSink implements IOSink {
  final StringBuffer _buffer = StringBuffer();

  String get output => _buffer.toString();

  @override
  Encoding encoding = utf8;

  @override
  void write(Object? obj) => _buffer.write(obj);

  @override
  void writeln([Object? obj = '']) => _buffer.writeln(obj);

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) {
    var first = true;
    for (final o in objects) {
      if (!first) _buffer.write(separator);
      _buffer.write(o);
      first = false;
    }
  }

  @override
  void writeCharCode(int charCode) => _buffer.writeCharCode(charCode);

  @override
  void add(List<int> data) => _buffer.write(utf8.decode(data));

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {}

  @override
  Future<void> close() async {}

  @override
  Future<void> flush() async {}

  @override
  Future<void> get done => Future.value();
}

void main() {
  group('Logger.redact', () {
    test('replaces values for matching keys and leaves others intact', () {
      final logger = Logger();
      final result = logger.redact({
        'api_key': 'abc123',
        'secret_token': 'xyz',
        'password': 'hunter2',
        'username': 'dave',
        'count': 42,
      });
      expect(result, contains('api_key: ***'));
      expect(result, contains('secret_token: ***'));
      expect(result, contains('password: ***'));
      expect(result, contains('username: dave'));
      expect(result, contains('count: 42'));
      expect(result, isNot(contains('abc123')));
      expect(result, isNot(contains('xyz')));
      expect(result, isNot(contains('hunter2')));
    });

    test('matches case-insensitively', () {
      final logger = Logger();
      final result = logger.redact({
        'API_KEY': 'v',
        'AuthToken': 'v',
        'DatabasePassword': 'v',
      });
      expect(result, isNot(contains(': v')));
    });
  });

  group('Logger level filtering', () {
    test('debug calls at info level produce no output', () {
      final sink = _BufferSink();
      final logger = Logger(sink: sink);
      logger.debug('should not appear');
      logger.info('should appear');
      expect(sink.output, isNot(contains('should not appear')));
      expect(sink.output, contains('should appear'));
    });

    test('debug calls at debug level do appear', () {
      final sink = _BufferSink();
      final logger = Logger(level: LogLevel.debug, sink: sink);
      logger.debug('now visible');
      expect(sink.output, contains('now visible'));
    });
  });

  group('Logger colors', () {
    test('colors disabled when a custom sink is passed (non-TTY)', () {
      final sink = _BufferSink();
      final logger = Logger(sink: sink);
      logger.info('plain');
      logger.step('Section');
      logger.success('ok');
      expect(sink.output, isNot(contains('\x1B[')));
    });
  });

  group('Logger.step', () {
    test('output includes the section name and a visually distinct marker', () {
      final sink = _BufferSink();
      final logger = Logger(sink: sink);
      logger.step('Preflight');
      expect(sink.output, contains('Preflight'));
      expect(sink.output, contains('==>'));
    });
  });
}
