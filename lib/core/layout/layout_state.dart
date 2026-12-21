import 'package:flutter/rendering.dart';

/// Whether [object] is still waiting for a layout pass.
///
/// This is [RenderObject.debugNeedsLayout] asked in a way a release build can
/// survive. The framework getter is assert-gated: the statement that assigns
/// its result lives inside an `assert`, so a release build compiles it away
/// and the getter itself throws `LateInitializationError` the moment any
/// production code reads it.
///
/// That is not hypothetical. The player bar's volume popover guarded
/// `localToGlobal` with `anchorBox.debugNeedsLayout`; in a release build every
/// click on the speaker icon threw inside the overlay child, and the framework
/// replaced that child with its ErrorWidget — which outside debug paints a
/// 94% opaque light grey box sized to the whole window. The app looked
/// veiled, swallowed every pointer event, and only a restart cleared it.
///
/// A release build cannot observe the flag at all, so it gets `false` — the
/// answer the code had before the guard existed. Debug builds keep the guard
/// exactly as it was written.
bool needsLayoutOf(RenderObject? object) {
  var result = false;
  assert(() {
    result = object?.debugNeedsLayout ?? false;
    return true;
  }());
  return result;
}
