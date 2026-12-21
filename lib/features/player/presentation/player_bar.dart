import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/layout/layout_state.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/theme/domain/theme_materials.dart';
import '../../../core/theme/application/theme_providers.dart';
import '../../../core/theme/domain/theme_icons.dart';
import '../../../core/theme/domain/theme_strings.dart';
import '../../../core/theme/domain/theme_tokens.dart';
import '../../../core/theme/infrastructure/token_resolver.dart';
import '../../../core/theme/presentation/theme_icon.dart';
import '../../../core/theme/presentation/theme_material.dart';
import '../../downloads/application/download_providers.dart';
import '../../playlists/application/playlist_providers.dart';
import '../../playlists/infrastructure/playlist_repository.dart';
import '../../settings/application/settings_providers.dart';
import '../application/player_providers.dart';
import '../domain/playback_item.dart';
import 'artwork_view.dart';
import 'progress_slider.dart';

const _tracePlayerBar = bool.fromEnvironment('ROBYNE_PLAYER_TRACE');

class PlayerBar extends ConsumerStatefulWidget {
  const PlayerBar({
    super.key,
    this.compactHeight = false,
    this.onOpenNowPlaying,
  });

  /// True when the window is short (landscape phone).
  ///
  /// The bar then collapses to a single-row mini bar: the progress slider and
  /// every secondary transport control go away, because a ~360dp tall window
  /// cannot carry both chrome and content. See ADR-001 decision D5.
  ///
  /// The shell passes this; when the bar is used standalone it derives it from
  /// the viewport, so the behaviour is identical either way.
  final bool compactHeight;

  /// Opens the immersive Now Playing surface.
  ///
  /// Kept as a callback so the bar does not need to know whether it is hosted
  /// by the shell, a test, or a future secondary window.
  final VoidCallback? onOpenNowPlaying;

  /// Icon buttons are 42dp so they are comfortably hittable at every size
  /// class. See `docs/design/UI_DESIGN_SPEC.md` §5.1.
  static const double actionSize = 42;

  @override
  ConsumerState<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends ConsumerState<PlayerBar> {
  static const double _swipeThreshold = 72;
  static const double _swipeCancelWindow = 16;
  static const double _swipeTrackGap = 16;
  static const double _swipeTrackInset = 48;

  double _swipeDx = 0;
  bool _isSwiping = false;
  PlaybackItem? _previousItem;
  PlaybackItem? _nextItem;

  void _startSwipe(WidgetRef ref, PlayerControllerState? state) {
    if (state == null) {
      return;
    }
    final controller = ref.read(playerControllerProvider.notifier);
    _swipeDx = 0;
    _isSwiping = true;
    // Freeze the exact targets for this gesture: playback mode (loop/random)
    // must not resolve a different song between preview and release.
    _previousItem = controller.resolvePreviousItem(state);
    _nextItem = controller.resolveNextItem(state);
    setState(() {});
  }

  void _updateSwipe(double delta) {
    if (!_isSwiping) {
      return;
    }
    setState(() => _swipeDx += delta);
  }

  void _endSwipe(WidgetRef ref, double velocity) {
    final dx = _swipeDx;
    final pulledBackToCenter = dx.abs() <= _swipeCancelWindow;
    final shouldSkipNext =
        !pulledBackToCenter &&
        ((velocity < -180 && dx < 0) || dx < -_swipeThreshold);
    final shouldSkipPrevious =
        !pulledBackToCenter &&
        ((velocity > 180 && dx > 0) || dx > _swipeThreshold);
    if (_isSwiping && (shouldSkipNext || shouldSkipPrevious)) {
      final controller = ref.read(playerControllerProvider.notifier);
      if (shouldSkipNext) {
        final target = _nextItem;
        if (target != null) {
          controller.playNextItem(target);
        }
      } else {
        final target = _previousItem;
        if (target != null) {
          controller.playPreviousItem(target);
        }
      }
    }
    _isSwiping = false;
    _swipeDx = 0;
    _previousItem = null;
    _nextItem = null;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final snapshotValue = ref.watch(playerSnapshotsProvider);
    ref.watch(playbackCompletionListenerProvider);
    final snapshot = snapshotValue.value;
    final playerState = ref.watch(playerControllerProvider).value;
    final error = playerState?.error;
    final hasLoadedSource = snapshot?.currentSource != null;
    final hasRestoredItem = playerState?.currentItem != null;
    // Resolved in one place now, because the immersive player draws the same
    // bar and the two used to disagree. See [playbackProgressProvider].
    final progress = ref.watch(playbackProgressProvider);
    final duration = progress.duration;
    final position = progress.position;
    final maxPosition = progress.max;
    final currentPosition = position.inMilliseconds.toDouble();
    if (_tracePlayerBar) {
      debugPrint(
        '[ROBYNE_PLAYER_TRACE] PlayerBar '
        'snapshot.position=${snapshot?.position.inMilliseconds} '
        'snapshot.duration=${snapshot?.duration.inMilliseconds} '
        'state.lastPosition=${playerState?.lastPosition.inMilliseconds} '
        'state.lastDuration=${playerState?.lastDuration.inMilliseconds} '
        'item.duration=${playerState?.currentItem?.duration?.inMilliseconds} '
        'state.restoreTarget=${playerState?.restoreTargetPosition.inMilliseconds} '
        'display.position=${position.inMilliseconds} '
        'display.duration=${duration.inMilliseconds} '
        'hasLoadedSource=$hasLoadedSource',
      );
    }

    // Compact *width* hides the desktop-only controls; compact *height*
    // additionally drops the progress row. These are component-level size
    // budgets, not a fourth layout form.
    final sizeClass = WindowSizeClass.of(context);
    final isCompactWidth = sizeClass.isCompactWidth;
    final isCompactHeight = widget.compactHeight || sizeClass.isCompactHeight;
    final horizontalPadding = isCompactWidth ? 12.0 : 24.0;
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final comp = tokens.components.playerBar;
    final strings = ref.watch(activeThemeStringsProvider);
    final item = playerState?.currentItem;
    final title =
        item?.title ??
        snapshot?.currentSource?.url ??
        strings.resolve(ThemeStringKey.playerNothingPlaying);
    final canPlay = hasLoadedSource || hasRestoredItem;
    final playing = snapshot?.playing == true;
    final mode = playerState?.playbackMode ?? PlaybackMode.sequence;
    final queueLength = playerState?.queue.length ?? 0;

    final playIcon = playing ? Icons.pause : Icons.play_arrow;
    // `mobile-portrait.png` insets the transport card from the shell edges;
    // `desktop-discover.png` insets it on the sides only, with no bottom gap.
    final compactRadius = tokens.radius.lg;
    final compactMargin = EdgeInsets.fromLTRB(10, 0, 10, 8);
    final fullRadius = tokens.radius.lg;
    final fullMargin = EdgeInsets.fromLTRB(12, 0, 12, 12);
    final void Function()? playAction = playing
        ? () => ref.read(playerControllerProvider.notifier).pause()
        : canPlay
        ? () =>
              ref.read(playerControllerProvider.notifier).resumeOrPlayCurrent()
        : null;

    // Mobile surfaces put progress on the transport itself: a thin ring around
    // play/pause replaces the desktop scrub row. Swiping the mini bar is the
    // phone equivalent of the desktop skip buttons.
    final mobilePlayControl = _MobilePlayControl(
      icon: playIcon,
      tooltip: playing
          ? strings.resolve(ThemeStringKey.playerPause)
          : strings.resolve(ThemeStringKey.playerPlay),
      progress: maxPosition <= 0
          ? 0.0
          : (currentPosition / maxPosition).clamp(0.0, 1.0).toDouble(),
      playing: playing,
      onPressed: playAction,
    );
    final miniBarIdentity = Row(
      children: <Widget>[
        ArtworkView(artworkUrl: item?.artworkUrl, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: tokens.typography.resolvedListPrimarySize,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item?.artist?.trim().isNotEmpty == true
                    ? item!.artist!
                    : _formatPosition(position, duration),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: tokens.typography.resolvedLabelSize,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final miniBar = GestureDetector(
      key: const Key('mobile-player-swipe'),
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _startSwipe(ref, playerState),
      onHorizontalDragUpdate: (details) => _updateSwipe(details.delta.dx),
      onHorizontalDragEnd: (details) =>
          _endSwipe(ref, details.primaryVelocity ?? 0),
      onHorizontalDragCancel: () => _endSwipe(ref, 0),
      child: _PlayerSurface(
        colors: colors,
        gradient: comp.gradient,
        material: tokens.materials.playerBar,
        tokens: tokens,
        height: 52,
        radius: compactRadius,
        margin: compactMargin,
        child: ClipRect(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompactWidth ? 12 : 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _isSwiping
                      ? _MobileSwipeTrack(
                          dx: _swipeDx,
                          gap: _swipeTrackGap,
                          inset: _swipeTrackInset,
                          current: miniBarIdentity,
                          previous: _previousItem,
                          next: _nextItem,
                          tokens: tokens,
                        )
                      : InkWell(
                          key: const Key('player-identity'),
                          borderRadius: BorderRadius.all(
                            Radius.circular(tokens.radius.sm),
                          ),
                          onTap:
                              widget.onOpenNowPlaying ??
                              () => ref
                                  .read(nowPlayingImmersiveProvider.notifier)
                                  .open(),
                          child: miniBarIdentity,
                        ),
                ),
                const SizedBox(width: 4),
                _LikeButton(item: item, colors: colors),
                _MoreMenu(item: item, colors: colors),
                mobilePlayControl,
                _QueueToggle(count: queueLength, colors: colors),
              ],
            ),
          ),
        ),
      ),
    );

    if (isCompactHeight || isCompactWidth) {
      return miniBar;
    }

    final modeButton = _PlayerAction(
      key: const Key('player-mode-button'),
      icon: _modeIcon(mode),
      tooltip: _modeLabel(strings, mode),
      color: colors.textSecondary,
      onPressed: () => ref
          .read(playerControllerProvider.notifier)
          .setPlaybackMode(_nextMode(mode)),
    );
    final qualityChip = _QualityChip(
      quality: snapshot?.currentSource?.quality,
      colors: colors,
    );

    // One elastic row, exactly the order `desktop-discover.png` draws: meta,
    // like, more, mode, transport, elapsed, track, total, quality, lyric,
    // queue, volume. Only the progress track flexes.
    //
    // The previous version split the row into two fixed-width halves plus a
    // 470dp-capped middle column. Once the window passed that cap every extra
    // pixel went to the identity block, so the transport drifted left of the
    // real centre while the track stayed 470dp wide on a 1936dp bar — the
    // "ugly when maximised" state. A single row has no such cliff: it is the
    // design's own layout at every width.
    //
    // Design spec §5.1 words its breakpoints as window widths, but the bar does
    // not always get the whole window: docking the queue beside it can hand it
    // 720dp inside a 1280dp window. Measuring the bar itself is the only way
    // the thresholds mean what they say, so the desktop-only controls drop out
    // exactly when the space for them disappears.
    final volume = (playerState?.volume ?? snapshot?.volume ?? 100)
        .clamp(0, 100)
        .toDouble();
    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth;
        // The shell can hand the bar much less width than the window
        // reports: a docked queue or a user-widened rail is outside the
        // bar's own constraints. Decide from this row's budget so a narrow
        // content column degrades instead of overflowing.
        if (barWidth < 600) {
          return miniBar;
        }
        // Design spec §5.1: below 960 the desktop lyric and volume controls
        // go; below 720 the mode badge goes too. The quality chip stays at
        // both, since it is the one control the spec never drops.
        // The spec's 720 boundary, kept exactly. The 3.6dp that used to
        // overflow here came from the time labels, not the badge, so the
        // labels give way instead of moving the breakpoint.
        final showModeBadge = barWidth >= 720;
        // Below 720 the spec keeps the bar down to "like, more, transport,
        // quality, queue". The skip buttons are what actually overflows at
        // 600dp, and the phone bar already teaches users that this size of
        // bar moves previous/next into the immersive surface.
        final showSkip = barWidth >= 720;
        final showDesktopOnly = barWidth >= 960;
        // The design keeps the meta a bounded column instead of a share that
        // grows with the window. Letting it flex was the other half of the
        // maximised-window bug: extra pixels piled up beside the track title
        // instead of stretching the progress line, which is why the transport
        // looked stranded at 1936dp.
        final identityWidth = (barWidth * 0.18).clamp(120.0, 260.0);
        return _PlayerSurface(
          colors: colors,
          gradient: comp.gradient,
          material: tokens.materials.playerBar,
          tokens: tokens,
          height: 92,
          radius: fullRadius,
          margin: fullMargin,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                // The design gives the meta a bounded column (~260dp at
                // 1360dp) rather than a share that grows with the window.
                // Letting it flex was the other half of the maximised-window
                // bug: every extra pixel went to empty space beside the track
                // title instead of to the progress line. `Flexible` keeps it
                // honest on narrow bars, where it may have to shrink.
                SizedBox(
                  width: identityWidth,
                  child: _PlayerIdentity(
                    item: item,
                    title: title,
                    error: error,
                    colors: colors,
                    radius: tokens.radius.sm,
                    onTap:
                        widget.onOpenNowPlaying ??
                        () => ref
                            .read(nowPlayingImmersiveProvider.notifier)
                            .open(),
                  ),
                ),
                _LikeButton(item: item, colors: colors),
                _MoreMenu(item: item, colors: colors),
                if (showModeBadge) ...<Widget>[
                  modeButton,
                  const SizedBox(width: 4),
                ],
                if (showSkip)
                  _PlayerAction(
                    icon: Icons.skip_previous,
                    slot: ThemeIconKey.skipPrevious,
                    tooltip: strings.resolve(ThemeStringKey.playerPrevious),
                    color: colors.textPrimary,
                    onPressed: queueLength == 0
                        ? null
                        : () => ref
                              .read(playerControllerProvider.notifier)
                              .playPrevious(),
                  ),
                _PlayerAction(
                  icon: playIcon,
                  slot: playing ? ThemeIconKey.pause : ThemeIconKey.play,
                  tooltip: playing
                      ? strings.resolve(ThemeStringKey.playerPause)
                      : strings.resolve(ThemeStringKey.playerPlay),
                  color: playing ? colors.brandBase : colors.textPrimary,
                  onPressed: playAction,
                ),
                if (showSkip)
                  _PlayerAction(
                    icon: Icons.skip_next,
                    slot: ThemeIconKey.skipNext,
                    tooltip: strings.resolve(ThemeStringKey.playerNext),
                    color: colors.textPrimary,
                    onPressed: queueLength == 0
                        ? null
                        : () => ref
                              .read(playerControllerProvider.notifier)
                              .playNext(),
                  ),
                const SizedBox(width: 8),
                // Elapsed / total are fixed-width so the thumb never makes
                // the neighbouring labels jitter.
                SizedBox(
                  width: 36,
                  child: Text(
                    _formatElapsed(position),
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                // The track is the only element that grows. Everything else
                // is fixed or bounded, so a maximised window stretches the
                // progress line instead of leaving the transport stranded
                // left of centre.
                Expanded(
                  flex: 3,
                  // The bar's scrub line matches the full-window player: a
                  // flat line at rest, a thumb only under the pointer, and the
                  // seek committed on release instead of on every pixel.
                  child: ProgressSlider(
                    key: const Key('player-progress-slider'),
                    value: currentPosition,
                    max: maxPosition,
                    thumbRadius: 5,
                    overlayRadius: 10,
                    activeColor: comp.progressActive,
                    inactiveColor: comp.progressTrack,
                    onChangeEnd: canPlay
                        ? (value) => ref
                              .read(playerControllerProvider.notifier)
                              .seek(Duration(milliseconds: value.round()))
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  child: Text(
                    _formatTotalDuration(duration),
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                qualityChip,
                if (showDesktopOnly) ...<Widget>[
                  _DesktopLyricToggle(ref: ref, colors: colors),
                  _QueueToggle(count: queueLength, colors: colors),
                  _VolumeSlider(
                    value: volume,
                    colors: colors,
                    tooltip: strings.resolve(ThemeStringKey.playerVolume),
                    onChanged: (value) => ref
                        .read(playerControllerProvider.notifier)
                        .previewVolume(value),
                    onChangeEnd: (value) => ref
                        .read(playerControllerProvider.notifier)
                        .setVolume(value),
                  ),
                ] else
                  _QueueToggle(count: queueLength, colors: colors),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatPosition(Duration position, Duration duration) {
    return '${_formatElapsed(position)} / ${_formatTotalDuration(duration)}';
  }

  String _formatElapsed(Duration duration) {
    return _formatSeconds(duration.inSeconds);
  }

  String _formatTotalDuration(Duration duration) {
    final totalSeconds = (duration.inMilliseconds / 1000).round();
    return _formatSeconds(totalSeconds);
  }

  String _formatSeconds(int totalSeconds) {
    final minutes = (totalSeconds ~/ 60)
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  PlaybackMode _nextMode(PlaybackMode mode) {
    return switch (mode) {
      PlaybackMode.sequence => PlaybackMode.random,
      PlaybackMode.random => PlaybackMode.allLoop,
      PlaybackMode.allLoop => PlaybackMode.singleLoop,
      PlaybackMode.singleLoop => PlaybackMode.sequence,
    };
  }

  IconData _modeIcon(PlaybackMode mode) {
    return switch (mode) {
      PlaybackMode.sequence => Icons.format_list_numbered,
      PlaybackMode.random => Icons.shuffle,
      PlaybackMode.allLoop => Icons.repeat,
      PlaybackMode.singleLoop => Icons.repeat_one,
    };
  }

  String _modeLabel(ThemeStrings strings, PlaybackMode mode) {
    return switch (mode) {
      PlaybackMode.sequence => strings.resolve(ThemeStringKey.modeSequence),
      PlaybackMode.random => strings.resolve(ThemeStringKey.modeRandom),
      PlaybackMode.allLoop => strings.resolve(ThemeStringKey.modeAllLoop),
      PlaybackMode.singleLoop => strings.resolve(ThemeStringKey.modeSingleLoop),
    };
  }
}

/// The player bar surface, painted from `components.playerBar`.
///
/// A skin may give a flat colour or a multi-stop gradient; when it gives
/// neither the bar falls back to the semantic elevated background so an
/// unstyled skin still reads as chrome rather than as content.
///
/// The design floats the transport on a rounded card inset from the shell
/// edges (`desktop-discover.png`), so the region's slot height covers the card
/// *plus* its margin and the card itself is what gets painted.
class _PlayerSurface extends StatelessWidget {
  const _PlayerSurface({
    required this.colors,
    required this.gradient,
    required this.material,
    required this.tokens,
    required this.height,
    required this.child,
    this.radius = 0,
    this.margin = EdgeInsets.zero,
  });

  final ThemeColors colors;
  final ThemeGradient gradient;
  final ThemeMaterial material;
  final ThemeTokens tokens;
  final double height;
  final Widget child;

  /// Corner radius of the painted card. Zero keeps a flush, full-bleed bar for
  /// skins that prefer one.
  final double radius;

  /// Space between the slot edges and the card.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.all(Radius.circular(radius));
    // A material owns the surface whenever it declares anything. Otherwise
    // the component gradient/colour paints exactly as it always has.
    final resolved = resolveSurfaceMaterial(
      material: material,
      tokens: tokens,
      fallbackColor: gradient.isEmpty ? colors.backgroundElevated : null,
      fallbackGradient: gradient,
      fallbackRadius: radius,
    );
    final effectiveMaterial = resolved.copyWith(
      border:
          resolved.border ??
          (radius > 0 ? ThemeMaterialBorder(color: colors.borderSubtle) : null),
    );
    // When the shell supplies a height from the skin's ratio, honour exactly
    // that; otherwise fall back to the intrinsic height. Reading the incoming
    // constraint rather than the window means the bar composes wherever it is
    // placed, including the standalone row used by tests.
    return LayoutBuilder(
      builder: (context, constraints) {
        final constrained = constraints.hasBoundedHeight
            ? constraints.maxHeight - margin.top - margin.bottom
            : height;
        return Padding(
          padding: margin,
          child: SizedBox(
            height: constrained < 0 ? 0 : constrained,
            width: constraints.hasBoundedWidth ? constraints.maxWidth : null,
            child: MaterialSurface(
              material: effectiveMaterial,
              tokens: tokens,
              borderRadius: borderRadius,
              // The plan's height is exact, so rounding can leave a fraction
              // of a pixel over budget. Clipping is the honest fix: the card
              // decoration is what yields, the transport row must stay
              // visible.
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// The identity block: cover, title, artist.
///
/// Kept separate from the transport row so the bar's single `Row` stays
/// readable. The title ellipsises rather than pushing the transport around,
/// which is what lets one elastic bar work at every width.
class _PlayerIdentity extends StatelessWidget {
  const _PlayerIdentity({
    required this.item,
    required this.title,
    required this.error,
    required this.colors,
    required this.radius,
    required this.onTap,
  });

  final PlaybackItem? item;
  final String title;
  final AppError? error;
  final ThemeColors colors;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const Key('player-identity'),
      borderRadius: BorderRadius.all(Radius.circular(radius)),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          ArtworkView(artworkUrl: item?.artworkUrl, size: 46),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                if (error != null)
                  Text(
                    '${error!.code}: ${error!.message}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: colors.danger),
                  )
                else
                  Text(
                    item?.artist ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A single 42dp transport button.
///
/// The size is fixed rather than derived so every control stays hittable at
/// any size class, and so adding a control never reflows the bar.
class _PlayerAction extends StatelessWidget {
  const _PlayerAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
    this.slot,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onPressed;

  /// Which skin icon slot may replace [icon].
  ///
  /// Null for the menus and mode badges, whose glyphs change with state in a
  /// way a single slot cannot express; the transport row is where a skin's
  /// shapes most define its identity, so those are the ones exposed.
  final ThemeIconKey? slot;

  /// Whether the slot is in its selected state (a filled heart, say).
  final bool active;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: PlayerBar.actionSize,
      height: PlayerBar.actionSize,
      child: IconButton(
        tooltip: tooltip,
        icon: slot == null
            ? Icon(icon, size: 22, color: color)
            : ThemeIconView(
                slot: slot!,
                fallback: icon,
                size: 22,
                color: color,
                active: active,
              ),
        // A disabled control still has to be discoverable, so it dims rather
        // than vanishing.
        onPressed: onPressed,
      ),
    );
  }
}

/// The mobile transport's play/pause control with a compact progress ring.
class _MobilePlayControl extends StatelessWidget {
  const _MobilePlayControl({
    required this.icon,
    required this.tooltip,
    required this.progress,
    required this.playing,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final double progress;
  final bool playing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = RobyneTheme.of(context).tokens.color;
    return SizedBox(
      key: const Key('mobile-player-progress-play'),
      width: 36,
      height: PlayerBar.actionSize,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 1.6,
              backgroundColor: colors.borderDefault,
              color: playing ? colors.brandBase : colors.accentBase,
            ),
          ),
          IconButton(
            tooltip: tooltip,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            iconSize: 18,
            onPressed: onPressed,
            icon: Icon(
              icon,
              color: playing ? colors.brandBase : colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// The like toggle (design spec §6.2: `PlayerBarActions.like`).
///
/// Optimistic: the icon flips to a filled brand-coloured heart immediately
/// and the repository write happens after, because waiting a database round
/// trip to see feedback feels broken.
class _LikeButton extends ConsumerWidget {
  const _LikeButton({required this.item, required this.colors});

  final PlaybackItem? item;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistControllerProvider).value;
    final strings = ref.watch(activeThemeStringsProvider);
    final liked =
        playlists
            ?.where((playlist) => playlist.id == PlaylistRepository.favoritesId)
            .any(
              (playlist) => playlist.items.any((entry) => entry.id == item?.id),
            ) ??
        false;

    return _PlayerAction(
      icon: liked ? Icons.favorite : Icons.favorite_border,
      // One slot with an active variant, not two independent slots: a skin
      // that declares only `like` still gets its heart filled when liked,
      // instead of silently falling back to Material for the filled state.
      slot: ThemeIconKey.like,
      active: liked,
      tooltip: liked
          ? strings.resolve(ThemeStringKey.playerRemoveFromLikedShort)
          : strings.resolve(ThemeStringKey.playerAddToLikedShort),
      color: liked ? colors.brandBase : colors.textSecondary,
      onPressed: item == null
          ? null
          : () => ref
                .read(playlistControllerProvider.notifier)
                .toggleFavorite(item!),
    );
  }
}

/// The overflow menu (design spec §3.5 tier 3).
///
/// Everything here is deliberately *not* a transport control: the bar keeps
/// play/pause/next reachable on a phone and pushes the rest of the
/// long tail in here.
class _MoreMenu extends ConsumerWidget {
  const _MoreMenu({required this.item, required this.colors});

  final PlaybackItem? item;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    return SizedBox(
      width: PlayerBar.actionSize,
      height: PlayerBar.actionSize,
      child: PopupMenuButton<String>(
        tooltip: strings.resolve(ThemeStringKey.playerMore),
        icon: Icon(Icons.more_horiz, size: 22, color: colors.textSecondary),
        onSelected: (value) async {
          final current = item;
          if (current == null) {
            return;
          }
          switch (value) {
            case 'download':
              await ref
                  .read(downloadControllerProvider.notifier)
                  .startDownload(current);
            case 'stop':
              await ref.read(playerControllerProvider.notifier).stop();
          }
        },
        itemBuilder: (context) => <PopupMenuEntry<String>>[
          if (item != null)
            PopupMenuItem<String>(
              value: 'download',
              child: ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text(strings.resolve(ThemeStringKey.playerDownload)),
              ),
            ),
          PopupMenuItem<String>(
            value: 'stop',
            child: ListTile(
              leading: const Icon(Icons.stop_outlined),
              title: Text(strings.resolve(ThemeStringKey.playerStopPlayback)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The queue entry point, with a 1..999+ count badge (design spec §5.1).
class _QueueToggle extends ConsumerWidget {
  const _QueueToggle({required this.count, required this.colors});

  final int count;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final override = ref.watch(queuePanelVisibleProvider);
    final strings = ref.watch(activeThemeStringsProvider);
    final isDesktop = RobyneLayoutForms.of(context).isDesktop;
    final docked = override ?? isDesktop;
    final label = count > 999 ? '999+' : '$count';
    return SizedBox(
      width: PlayerBar.actionSize,
      height: PlayerBar.actionSize,
      child: IconButton(
        key: const Key('player-queue-toggle'),
        tooltip: strings.resolve(ThemeStringKey.playerQueue),
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text(label),
          backgroundColor: colors.brandBase,
          textColor: colors.onBrand,
          child: ThemeIconView(
            slot: ThemeIconKey.queue,
            fallback: docked ? Icons.queue_music : Icons.queue_music_outlined,
            size: 22,
            color: docked ? colors.brandBase : colors.textSecondary,
          ),
        ),
        onPressed: () =>
            ref.read(queuePanelVisibleProvider.notifier).setVisible(!docked),
      ),
    );
  }
}

/// The audio-quality chip (design spec §5.1 item 7).
///
/// Lossless reads with the accent colour and everything else reads as a
/// plain surface chip, so the accent always means "better than standard".
class _QualityChip extends ConsumerWidget {
  const _QualityChip({required this.quality, required this.colors});

  final String? quality;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = RobyneTheme.of(context).tokens;
    final strings = ref.watch(activeThemeStringsProvider);
    final isLossless = _isLossless(quality);
    final label = isLossless
        ? strings.resolve(ThemeStringKey.qualityLossless)
        : strings.resolve(ThemeStringKey.qualityStandard);
    final background = isLossless
        ? colors.accentBase
        : tokens.components.card.surface;
    final foreground = isLossless ? colors.onAccent : colors.textSecondary;

    return Tooltip(
      message: _qualityMessage(strings, quality),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.all(Radius.circular(tokens.radius.full)),
          border: Border.all(color: colors.borderSubtle),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: foreground,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  /// The chip's tooltip: the raw plugin string, when there is one.
  ///
  /// The plugin value stays as-is rather than being translated — it is data
  /// from the plugin, not chrome the skin authored.
  static String _qualityMessage(ThemeStrings strings, String? quality) {
    if (quality == null) {
      return strings.resolve(ThemeStringKey.qualityUnknown);
    }
    return strings
        .resolve(ThemeStringKey.qualityTooltip)
        .replaceAll('{quality}', quality);
  }

  /// Plugin quality strings are free-form (`sq`, `hq`, `flac`, `无损`...), so
  /// the classification is a substring match rather than an enum compare.
  static bool _isLossless(String? quality) {
    if (quality == null) {
      return false;
    }
    final normalized = quality.toLowerCase();
    return normalized.contains('lossless') ||
        normalized.contains('flac') ||
        normalized.contains('ape') ||
        normalized.contains('wav') ||
        normalized.contains('hi-res') ||
        normalized.contains('hires') ||
        normalized.contains('sq') ||
        normalized.contains('无损');
  }
}

/// The desktop lyric toggle (design spec §6.2: `PlayerBarActions.desktopLyric`).
class _DesktopLyricToggle extends ConsumerWidget {
  const _DesktopLyricToggle({required this.ref, required this.colors});

  final WidgetRef ref;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    final enabled =
        this.ref
            .watch(settingsControllerProvider)
            .value
            ?.lyricSettings
            .desktopLyricsEnabled ??
        false;
    return SizedBox(
      width: PlayerBar.actionSize,
      height: PlayerBar.actionSize,
      child: IconButton(
        tooltip: enabled
            ? strings.resolve(ThemeStringKey.playerHideDesktopLyric)
            : strings.resolve(ThemeStringKey.playerShowDesktopLyric),
        icon: ThemeIconView(
          slot: ThemeIconKey.lyric,
          fallback: Icons.lyrics_outlined,
          size: 22,
          color: enabled ? colors.accentBase : colors.textSecondary,
        ),
        onPressed: () => this.ref
            .read(settingsControllerProvider.notifier)
            .toggleDesktopLyricsEnabled(),
      ),
    );
  }
}

/// The volume control (design spec §6.2: `PlayerBarActions.volume`).
///
/// The bar owns only the speaker icon. Clicking it opens a vertical slider
/// above the icon, drawn in the nearest [Overlay] so the player card's
/// rounded clip cannot cut the popup off.
///
/// Drag frames stay local: the popover previews the engine value without
/// committing player state, so a drag cannot schedule a database write per
/// pixel. The commit happens once, on release. The wheel commits one step per
/// notch, which is cheap because the engine coalesces overlapping writes.
class _VolumeSlider extends StatefulWidget {
  const _VolumeSlider({
    required this.value,
    required this.colors,
    required this.tooltip,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final ThemeColors colors;
  final String tooltip;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  State<_VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<_VolumeSlider> {
  static const double _panelWidth = 64;
  static const double _panelHeight = 228;
  static const double _panelGap = 8;
  static const double _wheelStep = 5;

  final OverlayPortalController _controller = OverlayPortalController();
  final GlobalKey _anchorKey = GlobalKey();
  final Object _tapGroup = Object();

  double? _dragValue;
  double? _wheelTarget;

  double get _value => (_dragValue ?? widget.value).clamp(0, 100).toDouble();

  void _toggle() {
    _controller.toggle();
  }

  void _close() {
    if (_controller.isShowing) {
      _controller.hide();
    }
  }

  void _onChanged(double value) {
    final normalized = value.clamp(0, 100).toDouble();
    setState(() => _dragValue = normalized);
    widget.onChanged(normalized);
  }

  void _onChangeEnd(double value) {
    final normalized = value.clamp(0, 100).toDouble();
    setState(() => _dragValue = null);
    widget.onChangeEnd(normalized);
  }

  @override
  void didUpdateWidget(covariant _VolumeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      // The committed value caught up (or rolled back); the local wheel
      // accumulator has served its purpose.
      _wheelTarget = null;
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final scroll = event as PointerScrollEvent;
      _applyWheelDelta(scroll.scrollDelta.dy);
    });
  }

  void _applyWheelDelta(double delta) {
    if (delta == 0) {
      return;
    }
    final base = (_wheelTarget ?? _value).clamp(0, 100).toDouble();
    // Scroll up raises the volume, matching every platform's mixer.
    final next = (base - delta.sign * _wheelStep).clamp(0, 100).toDouble();
    if (next == _value) {
      return;
    }
    _wheelTarget = next;
    widget.onChangeEnd(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = RobyneTheme.of(context);
    return OverlayPortal(
      controller: _controller,
      overlayChildBuilder: (context) {
        final anchor = _anchorKey.currentContext;
        final anchorBox = anchor?.findRenderObject() as RenderBox?;
        final overlayBox = Overlay.of(context).context.findRenderObject();
        // Hover can dirty the anchor before its new layout is flushed. Reading
        // `localToGlobal` on that box asserts `debugNeedsLayout`, so the
        // popover waits for the next frame instead of showing an error screen.
        // `needsLayoutOf`, not the raw getter: `debugNeedsLayout` throws in a
        // release build and the error widget would cover the whole window.
        if (anchorBox == null ||
            needsLayoutOf(anchorBox) ||
            overlayBox is! RenderBox ||
            needsLayoutOf(overlayBox)) {
          return const SizedBox.shrink();
        }
        final anchorTopLeft = anchorBox.localToGlobal(
          Offset.zero,
          ancestor: overlayBox,
        );
        final anchorSize = anchorBox.size;
        final overlaySize = overlayBox.size;
        final preferredCenterX = anchorTopLeft.dx + anchorSize.width / 2;
        final minCenterX = _panelWidth / 2 + 8;
        final maxCenterX = overlaySize.width - _panelWidth / 2 - 8;
        final centerX = maxCenterX < minCenterX
            ? overlaySize.width / 2
            : preferredCenterX.clamp(minCenterX, maxCenterX).toDouble();
        final roomAbove = anchorTopLeft.dy - _panelGap;
        final roomBelow =
            overlaySize.height -
            anchorTopLeft.dy -
            anchorSize.height -
            _panelGap;
        final openAbove = roomAbove >= _panelHeight || roomAbove >= roomBelow;
        final preferredTop = openAbove
            ? anchorTopLeft.dy - _panelHeight - _panelGap
            : anchorTopLeft.dy + anchorSize.height + _panelGap;
        final maxTop = overlaySize.height - _panelHeight - 8;
        final top = maxTop < 8
            ? 8.0
            : preferredTop.clamp(8.0, maxTop).toDouble();
        final left = centerX - _panelWidth / 2;
        final connectorTop = openAbove
            ? anchorTopLeft.dy - 5
            : anchorTopLeft.dy + anchorSize.height - 1;
        final regionTop = top < connectorTop ? top : connectorTop;
        final panelBottom = top + _panelHeight;
        final connectorBottom = connectorTop + 10;
        final regionBottom = panelBottom > connectorBottom
            ? panelBottom
            : connectorBottom;

        return Positioned.fill(
          child: Stack(
            children: <Widget>[
              Positioned(
                left: left,
                top: regionTop,
                width: _panelWidth,
                height: regionBottom - regionTop,
                child: TapRegion(
                  groupId: _tapGroup,
                  behavior: HitTestBehavior.translucent,
                  consumeOutsideTaps: false,
                  onTapOutside: (_) => _close(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned(
                        left: 0,
                        top: top - regionTop,
                        width: _panelWidth,
                        height: _panelHeight,
                        child: Material(
                          key: const Key('player-volume-popover'),
                          elevation: 12,
                          color: widget.colors.backgroundElevated,
                          shadowColor: widget.colors.backgroundOverlay,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(theme.tokens.radius.md),
                            ),
                            side: BorderSide(color: widget.colors.borderSubtle),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Listener(
                            onPointerSignal: _onPointerSignal,
                            child: _VolumePanel(
                              value: _value,
                              colors: widget.colors,
                              onChanged: _onChanged,
                              onChangeEnd: _onChangeEnd,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: connectorTop - regionTop,
                        width: _panelWidth,
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Transform.rotate(
                              angle: 0.7853981633974483,
                              child: Container(
                                width: 10,
                                height: 10,
                                color: widget.colors.backgroundElevated,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
      child: SizedBox(
        width: PlayerBar.actionSize,
        height: PlayerBar.actionSize,
        child: TapRegion(
          groupId: _tapGroup,
          child: IconButton(
            key: const Key('player-volume-button'),
            tooltip: widget.tooltip,
            onPressed: _toggle,
            icon: ThemeIconView(
              key: _anchorKey,
              slot: ThemeIconKey.volume,
              fallback: Icons.volume_up,
              size: 22,
              color: _controller.isShowing
                  ? widget.colors.brandBase
                  : widget.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// The vertical volume popover shown above the bar's speaker icon.
///
/// The trigger already carries the speaker glyph, so the popover only needs
/// the slider and the percentage readout that labels it.
class _VolumePanel extends StatelessWidget {
  const _VolumePanel({
    required this.value,
    required this.colors,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final ThemeColors colors;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final theme = RobyneTheme.of(context);
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: <Widget>[
          Expanded(
            child: RotatedBox(
              quarterTurns: 3,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  activeTrackColor: colors.brandBase,
                  inactiveTrackColor: colors.textMuted,
                  thumbColor: colors.brandBase,
                  overlayColor: colors.brandBase.withValues(
                    alpha: colors.brandBase.a * 0.16,
                  ),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 12,
                  ),
                ),
                child: Slider(
                  key: const Key('player-volume-slider'),
                  value: value,
                  min: 0,
                  max: 100,
                  onChanged: onChanged,
                  onChangeEnd: onChangeEnd,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${value.round()}%',
            key: const Key('player-volume-percent'),
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: theme.tokens.typography.resolvedLabelSize,
              fontWeight: FontWeight.w600,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Replaces the identity row while a swipe is in progress. Current, previous
/// and next are one continuous strip: a fixed gap separates each card, and the
/// whole strip follows the finger so pulling back restores the current card.
class _MobileSwipeTrack extends StatelessWidget {
  const _MobileSwipeTrack({
    required this.dx,
    required this.gap,
    required this.inset,
    required this.current,
    required this.previous,
    required this.next,
    required this.tokens,
  });

  final double dx;
  final double gap;
  final double inset;
  final Widget current;
  final PlaybackItem? previous;
  final PlaybackItem? next;
  final ThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth - inset;
        final stride = cardWidth + gap;
        // Align the middle (current) card with the identity slot at dx = 0.
        // A left drag then reveals `next` on the right; a right drag reveals
        // `previous` on the left. Pulling back to dx = 0 cancels the preview.
        return ClipRect(
          child: Transform.translate(
            offset: Offset(dx - stride, 0),
            child: OverflowBox(
              maxWidth: stride * 3,
              minWidth: stride * 3,
              alignment: Alignment.centerLeft,
              child: Row(
                children: <Widget>[
                  SizedBox(
                    key: const Key('mobile-player-track-previous'),
                    width: cardWidth,
                    child: _MobileSwipeIdentity(item: previous, tokens: tokens),
                  ),
                  SizedBox(width: gap),
                  SizedBox(
                    key: const Key('mobile-player-track-current'),
                    width: cardWidth,
                    child: current,
                  ),
                  SizedBox(width: gap),
                  SizedBox(
                    key: const Key('mobile-player-track-next'),
                    width: cardWidth,
                    child: _MobileSwipeIdentity(item: next, tokens: tokens),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MobileSwipeIdentity extends StatelessWidget {
  const _MobileSwipeIdentity({required this.item, required this.tokens});

  final PlaybackItem? item;
  final ThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    final colors = tokens.color;
    return Row(
      children: <Widget>[
        ArtworkView(artworkUrl: item?.artworkUrl, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item?.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: tokens.typography.resolvedListPrimarySize,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item?.artist?.trim().isNotEmpty == true ? item!.artist! : '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: tokens.typography.resolvedLabelSize,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
