import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps production code away from render flags that only exist in debug.
///
/// `RenderObject.debugNeedsLayout` (and `debugNeedsPaint`,
/// `debugNeedsCompositedLayerUpdate`) are assert-gated: the statement that
/// assigns their result lives inside an `assert`, so a release build compiles
/// it away and the getter itself throws `LateInitializationError`. The
/// framework documents it in as many words — "In release builds, this throws."
///
/// Nothing in `flutter test` can catch a caller, because tests run with
/// asserts on. The failure is also out of all proportion to the mistake: an
/// exception thrown while building an `OverlayPortal` child hands that child to
/// the framework's ErrorWidget, whose release-mode paint is a 94% opaque
/// light-grey box stretched over every constraint it was given — a full-window
/// veil that swallows every pointer event while the keyboard shortcuts above
/// it keep working. That is exactly what 1.2.0's volume popover did on
/// Windows: one click on the speaker icon and the app looked frozen until it
/// was restarted.
///
/// So the source is scanned instead. The three getters may only be read in the
/// one file that reads them inside an `assert`, which is the only place they
/// are legal.
void main() {
  const allowList = <String>{'lib/core/layout/layout_state.dart'};
  final forbidden = RegExp(
    r'\.debug(?:NeedsLayout|NeedsPaint|NeedsCompositedLayerUpdate)\b',
  );

  test('debug-only render flags are read only inside an assert', () {
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) {
        continue;
      }
      final path = file.path.replaceAll(Platform.pathSeparator, '/');
      if (allowList.contains(path)) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        // Prose about the flag is fine; reading it is not.
        final code = lines[i].split('//').first;
        if (forbidden.hasMatch(code)) {
          offenders.add('$path:${i + 1}: ${lines[i].trim()}');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'these reads throw LateInitializationError in a release build; use '
          'needsLayoutOf() from lib/core/layout/layout_state.dart instead',
    );
  });

  test('the one allowed reader keeps its read inside an assert', () {
    final source = File('lib/core/layout/layout_state.dart').readAsStringSync();
    final insideAssert = RegExp(
      r'assert\(\(\)\s*\{[^}]*debugNeedsLayout',
      dotAll: true,
    );
    expect(
      insideAssert.hasMatch(source),
      isTrue,
      reason:
          'needsLayoutOf must stay the one place that asks the debug-only '
          'getter, and it must ask it inside an assert',
    );
  });
}
