import 'dart:io';

/// Minimum severity a message must have to be emitted. Ordering:
/// debug < info < warn < error.
enum LogLevel { debug, info, warn, error }

/// Colored, level-aware CLI logger with secret redaction.
///
/// ANSI color codes are emitted only when no custom `sink` is passed
/// and `stdout.hasTerminal` is true. Passing any custom sink disables
/// colors, which keeps test output clean.
///
/// `warn` and `error` go to stderr; `info`, `debug`, `step`, and
/// `success` go to stdout (or the `sink` override). `failure` goes to
/// stderr. `step`, `success`, and `failure` ignore [level] — they're
/// semantic CLI output, not debug traces.
class Logger {
  /// Minimum severity to emit. Messages below this level are dropped.
  /// Defaults to [LogLevel.info].
  final LogLevel level;

  final IOSink _sink;
  final IOSink _errSink;
  final bool _useColors;

  Logger({this.level = LogLevel.info, IOSink? sink, IOSink? errorSink})
      : _sink = sink ?? stdout,
        _errSink = errorSink ?? stderr,
        _useColors = sink == null && stdout.hasTerminal;

  static const _reset = '\x1B[0m';
  static const _dim = '\x1B[2m';
  static const _bold = '\x1B[1m';
  static const _red = '\x1B[31m';
  static const _green = '\x1B[32m';
  static const _yellow = '\x1B[33m';
  static const _cyan = '\x1B[36m';

  static final _redactPattern = RegExp(
    r'key|secret|token|password',
    caseSensitive: false,
  );

  void debug(String message) {
    if (_shouldShow(LogLevel.debug)) {
      _sink.writeln(_color('[debug] $message', _dim));
    }
  }

  void info(String message) {
    if (_shouldShow(LogLevel.info)) {
      _sink.writeln(message);
    }
  }

  void warn(String message) {
    if (_shouldShow(LogLevel.warn)) {
      _errSink.writeln(_color('warning: $message', _yellow));
    }
  }

  void error(String message) {
    if (_shouldShow(LogLevel.error)) {
      _errSink.writeln(_color('error: $message', '$_bold$_red'));
    }
  }

  /// Prints a section header with a blank-line spacer. Always shown.
  void step(String name) {
    _sink.writeln('');
    _sink.writeln(_color('==> $name', '$_bold$_cyan'));
  }

  /// Prints a step-end marker with elapsed time. Always shown. Paired
  /// with [step] (the open) so a reader can see where each step started
  /// and stopped. Uses the dim color so completed-step lines don't
  /// compete visually with the active [step] header above them.
  void stepEnd(String name, Duration elapsed) {
    final secs = (elapsed.inMilliseconds / 1000).toStringAsFixed(1);
    _sink.writeln(_color('<== $name (${secs}s)', _dim));
  }

  /// Prints a step-end marker for a skipped step. Always shown. Uses a
  /// verb instead of `(0.0s)` because skipped steps did effectively no
  /// wall-clock work and the verb reads more clearly in the log.
  void stepSkipped(String name) {
    _sink.writeln(_color('<== $name skipped', _dim));
  }

  /// Prints a step-end marker for an interactive (human-in-the-loop)
  /// step. Always shown. No duration — wall-clock on interactive
  /// steps measures how long the human took to respond, which is
  /// noise, not signal.
  void stepEndInteractive(String name) {
    _sink.writeln(_color('<== $name', _dim));
  }

  /// Prints a green check + message. Always shown.
  void success(String message) {
    _sink.writeln(_color('  \u2713 $message', _green));
  }

  /// Prints a red X + message to stderr. Always shown.
  void failure(String message) {
    _errSink.writeln(_color('  \u2717 $message', _red));
  }

  /// Returns a `{k: v, ...}` rendering of [data] with values of keys
  /// matching `/key|secret|token|password/i` replaced with `***`.
  String redact(Map<String, dynamic> data) {
    final buf = StringBuffer('{');
    var first = true;
    data.forEach((key, value) {
      if (!first) buf.write(', ');
      first = false;
      buf.write('$key: ');
      buf.write(_redactPattern.hasMatch(key) ? '***' : value);
    });
    buf.write('}');
    return buf.toString();
  }

  bool _shouldShow(LogLevel messageLevel) => messageLevel.index >= level.index;

  String _color(String text, String code) {
    if (!_useColors) return text;
    return '$code$text$_reset';
  }
}
