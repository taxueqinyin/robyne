import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/layout_state.dart';
import '../../../core/theme/application/theme_providers.dart';
import '../../../core/theme/domain/theme_strings.dart';
import '../../../core/theme/infrastructure/token_resolver.dart';
import '../../../core/theme/presentation/theme_ambient.dart';
import '../../lyrics/application/lyrics_providers.dart';
import '../../lyrics/domain/lyric_document.dart';
import '../../playlists/application/playlist_providers.dart';
import '../../playlists/infrastructure/playlist_repository.dart';
import '../application/player_providers.dart';
import '../domain/playback_item.dart';
import 'artwork_view.dart';
import 'progress_slider.dart';
import 'queue_page.dart';

const double _headerHeight = 56;
const double _actionRowHeight = 48;
const double _controlGap = 10;
const double _progressHeight = 54;
const double _controlsHeight = 64;
const double _footerBlankHeight = 36;
const double _horizontalInset = 24;

/// The phone's full-screen player.
///
/// One state owns the two reference views: an edge-faded cover and a reading
/// column of lyrics. A tap on either view swaps them. The song identity sits in
/// the header; the favourite/more row and transport stay in the same positions
/// across both views so switching pages never moves touch targets.
///
/// The two `…` actions are supplied by the caller. They are the exact desktop
/// right-click menus for the song surface and the lyric surface, exposed on a
/// touch screen because this project has neither comments nor karaoke.
class MobileNowPlayingPage extends ConsumerStatefulWidget {
  const MobileNowPlayingPage({
    super.key,
    required this.item,
    required this.onClose,
    required this.onSongMore,
    required this.onLyricMore,
  });

  final PlaybackItem item;
  final VoidCallback? onClose;
  final Future<void> Function(Offset anchor) onSongMore;
  final Future<void> Function(Offset anchor) onLyricMore;

  @override
  ConsumerState<MobileNowPlayingPage> createState() =>
      _MobileNowPlayingPageState();
}

class _MobileNowPlayingPageState extends ConsumerState<MobileNowPlayingPage> {
  bool _showLyrics = false;

  void _toggleView() => setState(() => _showLyrics = !_showLyrics);

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(activeThemeStringsProvider);
    final tokens = ref.watch(nowPlayingTokensProvider);
    final colors = tokens.color;
    final layout = ref.watch(activeThemeNowPlayingLayoutProvider);
    final artworkUrl = widget.item.artworkUrl;
    final palette = artworkUrl == null || artworkUrl.isEmpty
        ? null
        : ref.watch(artworkPaletteProvider(artworkUrl)).value;
    final surface = palette == null
        ? colors.backgroundBase
        : Color.lerp(
                colors.backgroundBase,
                palette.primary,
                layout.artworkGradientStrength.clamp(0.0, 0.85),
              ) ??
              colors.backgroundBase;
    final ink = palette == null
        ? colors.textPrimary
        : TokenResolver.contrastOn(surface);
    final quietInk = ink.withValues(alpha: 0.72);
    final faintInk = ink.withValues(alpha: 0.5);
    final lowerSurface =
        Color.lerp(surface, colors.backgroundBase, 0.28) ?? surface;
    final metadata = _metadataOf(widget.item);

    return Theme(
      data: Theme.of(context).copyWith(
        iconTheme: IconThemeData(color: quietInk),
        textTheme: Theme.of(
          context,
        ).textTheme.apply(bodyColor: ink, displayColor: ink),
      ),
      child: DecoratedBox(
        key: const Key('mobile-now-playing'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[surface, lowerSurface],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: <Widget>[
              SizedBox(
                height: _headerHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _horizontalInset,
                  ),
                  child: Row(
                    children: <Widget>[
                      if (widget.onClose != null)
                        _PlainAction(
                          key: const Key('now-playing-close'),
                          tooltip: strings.resolve(
                            ThemeStringKey.nowPlayingClose,
                          ),
                          icon: Icons.keyboard_arrow_down,
                          color: faintInk,
                          onTap: widget.onClose,
                        ),
                      Expanded(
                        child: Center(
                          child: Text(
                            _showLyrics
                                ? <String>[widget.item.title, metadata]
                                      .where((value) => value.isNotEmpty)
                                      .join(' · ')
                                : '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, color: ink),
                          ),
                        ),
                      ),
                      _PlainAction(
                        key: const Key('mobile-now-playing-share'),
                        tooltip: strings.resolve(ThemeStringKey.actionShare),
                        icon: Icons.share_outlined,
                        color: faintInk,
                        onTap: () => _copyShareText(context, widget.item),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: _showLyrics
                      ? _MobileLyricsView(
                          key: const ValueKey<String>('lyrics'),
                          strings: strings,
                          ink: ink,
                          quietInk: quietInk,
                          onToggle: _toggleView,
                        )
                      : _MobileCoverView(
                          key: const ValueKey<String>('cover'),
                          item: widget.item,
                          ink: ink,
                          quietInk: quietInk,
                          faintInk: faintInk,
                          onToggle: _toggleView,
                        ),
                ),
              ),
              SizedBox(
                key: const Key('mobile-now-playing-actions'),
                height: _actionRowHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _horizontalInset,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      if (!_showLyrics)
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  metadata,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: quietInk,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: faintInk,
                              ),
                            ],
                          ),
                        )
                      else
                        const Spacer(),
                      const SizedBox(width: 12),
                      _MobileFavoriteButton(item: widget.item, color: quietInk),
                      const SizedBox(width: _controlGap),
                      Builder(
                        builder: (anchorContext) => _PlainAction(
                          key: Key(
                            _showLyrics
                                ? 'mobile-now-playing-lyric-more'
                                : 'mobile-now-playing-song-more',
                          ),
                          tooltip: strings.resolve(ThemeStringKey.playerMore),
                          icon: Icons.more_horiz,
                          color: quietInk,
                          onTap: () => _openAt(
                            anchorContext,
                            _showLyrics
                                ? widget.onLyricMore
                                : widget.onSongMore,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: _progressHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _horizontalInset,
                  ),
                  child: _MobileProgress(
                    strings: strings,
                    ink: ink,
                    quietInk: quietInk,
                  ),
                ),
              ),
              SizedBox(
                height: _controlsHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _horizontalInset,
                  ),
                  child: _MobileTransport(ink: ink, quietInk: quietInk),
                ),
              ),
              // The reference's last row of utilities has no counterpart in
              // this project. Keep its height empty above the system gesture
              // inset, instead of filling it with decorative dead buttons.
              const SizedBox(
                key: Key('mobile-now-playing-footer-space'),
                height: _footerBlankHeight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyShareText(BuildContext context, PlaybackItem item) async {
    final strings = ref.read(activeThemeStringsProvider);
    final text = mobileSongShareText(
      item,
      localSource: strings.resolve(ThemeStringKey.playlistsSourceLocal),
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(strings.resolve(ThemeStringKey.actionCopiedSongInfo)),
      ),
    );
  }
}

Offset _anchorOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || needsLayoutOf(box)) {
    return Offset.zero;
  }
  return box.localToGlobal(box.size.bottomLeft(Offset.zero)) +
      const Offset(0, 4);
}

Future<void> _openAt(
  BuildContext context,
  Future<void> Function(Offset anchor) open,
) => open(_anchorOf(context));

String _metadataOf(PlaybackItem item) => <String?>[item.artist, item.album]
    .whereType<String>()
    .where((value) => value.trim().isNotEmpty)
    .map((value) => value.trim())
    .join('/');

/// The phone share button copies one human-readable line, not a fake URL.
///
/// Plugin tracks expose their origin as `platform`; local tracks have no
/// platform and are labelled with the same local source wording as playlists.
String mobileSongShareText(
  PlaybackItem item, {
  String localSource = '本地',
  String unknownSource = '未知来源',
  String unknownArtist = '未知歌手',
}) {
  final artist = item.artist?.trim().isNotEmpty == true
      ? item.artist!.trim()
      : unknownArtist;
  final source = item.isLocal
      ? localSource
      : item.platform?.trim().isNotEmpty == true
      ? item.platform!.trim()
      : unknownSource;
  return '${item.title} | $artist | $source';
}

class _MobileCoverView extends ConsumerWidget {
  const _MobileCoverView({
    super.key,
    required this.item,
    required this.ink,
    required this.quietInk,
    required this.faintInk,
    required this.onToggle,
  });

  final PlaybackItem item;
  final Color ink;
  final Color quietInk;
  final Color faintInk;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final artworkExtent = constraints.maxWidth > constraints.maxHeight
            ? constraints.maxWidth * 1.1
            : constraints.maxWidth * 1.35;
        return GestureDetector(
          key: const Key('mobile-now-playing-cover-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // A wide horizontal alpha ramp dissolves only the two side
              // edges. The long opaque middle and eased stops avoid the hard
              // vignette edge of a radial mask.
              Positioned.fill(
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: <Color>[
                      Color(0x00FFFFFF),
                      Color(0x33FFFFFF),
                      Color(0xBFFFFFFF),
                      Color(0xFFFFFFFF),
                      Color(0xFFFFFFFF),
                      Color(0xBFFFFFFF),
                      Color(0x33FFFFFF),
                      Color(0x00FFFFFF),
                    ],
                    stops: <double>[0, 0.035, 0.09, 0.18, 0.82, 0.91, 0.965, 1],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    alignment: Alignment.center,
                    child: ArtworkView(
                      key: const Key('mobile-now-playing-artwork'),
                      artworkUrl: item.artworkUrl,
                      size: artworkExtent,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: _horizontalInset,
                right: _horizontalInset,
                bottom: 28,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  _metadataOf(item),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: quietInk,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: faintInk,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MobileLyricsView extends ConsumerWidget {
  const _MobileLyricsView({
    super.key,
    required this.strings,
    required this.ink,
    required this.quietInk,
    required this.onToggle,
  });

  final ThemeStrings strings;
  final Color ink;
  final Color quietInk;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyrics = ref.watch(currentLyricsProvider);
    final activeIndex = ref.watch(activeLyricIndexProvider);
    return GestureDetector(
      key: const Key('mobile-now-playing-lyrics-toggle'),
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: ShaderMask(
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: <double>[0, 0.12, 0.88, 1],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: lyrics.when(
          loading: () => const SizedBox.shrink(),
          error: (error, stackTrace) => const SizedBox.shrink(),
          data: (document) {
            final lines = document?.lines ?? const <LyricLine>[];
            if (lines.isEmpty) {
              return Center(
                child: Text(
                  strings.resolve(ThemeStringKey.playerLyricsEmpty),
                  style: TextStyle(fontSize: 15, color: quietInk),
                ),
              );
            }
            return _MobileLyricLines(
              lines: lines,
              activeIndex: activeIndex,
              ink: ink,
              quietInk: quietInk,
            );
          },
        ),
      ),
    );
  }
}

class _MobileLyricLines extends StatefulWidget {
  const _MobileLyricLines({
    required this.lines,
    required this.activeIndex,
    required this.ink,
    required this.quietInk,
  });

  final List<LyricLine> lines;
  final int activeIndex;
  final Color ink;
  final Color quietInk;

  @override
  State<_MobileLyricLines> createState() => _MobileLyricLinesState();
}

class _MobileLyricLinesState extends State<_MobileLyricLines> {
  static const double _lineExtent = 74;
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerActiveLine());
  }

  @override
  void didUpdateWidget(covariant _MobileLyricLines oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex) {
      _centerActiveLine();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _centerActiveLine() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || widget.activeIndex < 0) {
        return;
      }
      final position = _controller.position;
      final target =
          (widget.activeIndex * _lineExtent -
                  (position.viewportDimension - _lineExtent) / 2)
              .clamp(0, position.maxScrollExtent)
              .toDouble();
      if ((target - position.pixels).abs() < 0.5) {
        return;
      }
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _controller,
      itemExtent: _lineExtent,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      itemCount: widget.lines.length,
      itemBuilder: (context, index) {
        final active = index == widget.activeIndex;
        final text = widget.lines[index].text;
        return Center(
          child: Text(
            text.isEmpty ? '...' : text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: active ? 22 : 17,
              height: 1.4,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? widget.ink : widget.quietInk,
            ),
          ),
        );
      },
    );
  }
}

class _MobileProgress extends ConsumerWidget {
  const _MobileProgress({
    required this.strings,
    required this.ink,
    required this.quietInk,
  });

  final ThemeStrings strings;
  final Color ink;
  final Color quietInk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(playbackProgressProvider);
    final quality = ref
        .watch(playerSnapshotsProvider)
        .value
        ?.currentSource
        ?.quality;
    final qualityLabel = quality?.trim().isNotEmpty == true
        ? quality!.trim()
        : strings.resolve(ThemeStringKey.qualityUnknown);
    final timeStyle = TextStyle(fontSize: 11, color: quietInk);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        ProgressSlider(
          key: const Key('mobile-now-playing-progress'),
          value: progress.position.inMilliseconds.toDouble(),
          max: progress.max,
          trackHeight: 2,
          thumbRadius: 5,
          overlayRadius: 9,
          activeColor: ink,
          inactiveColor: ink.withValues(alpha: 0.22),
          onChangeEnd: progress.duration > Duration.zero
              ? (value) => ref
                    .read(playerControllerProvider.notifier)
                    .seek(Duration(milliseconds: value.round()))
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(_formatTime(progress.position), style: timeStyle),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    qualityLabel,
                    key: const Key('mobile-now-playing-quality'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: quietInk),
                  ),
                ),
              ),
              Text(_formatTime(progress.duration), style: timeStyle),
            ],
          ),
        ),
      ],
    );
  }
}

class _MobileTransport extends ConsumerWidget {
  const _MobileTransport({required this.ink, required this.quietInk});

  final Color ink;
  final Color quietInk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    final state = ref.watch(playerControllerProvider).value;
    final progress = ref.watch(playbackProgressProvider);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        _PlainAction(
          key: const Key('mobile-now-playing-mode'),
          tooltip: _modeLabel(strings, state?.playbackMode),
          icon: _modeIcon(state?.playbackMode),
          iconSize: 22,
          color: quietInk,
          onTap: () => ref
              .read(playerControllerProvider.notifier)
              .setPlaybackMode(_nextMode(state?.playbackMode)),
        ),
        _PlainAction(
          key: const Key('mobile-now-playing-previous'),
          tooltip: strings.resolve(ThemeStringKey.playerPrevious),
          icon: Icons.skip_previous,
          iconSize: 30,
          color: ink,
          onTap: () =>
              ref.read(playerControllerProvider.notifier).playPrevious(),
        ),
        SizedBox(
          key: const Key('mobile-now-playing-play'),
          width: 58,
          height: 58,
          child: IconButton(
            tooltip: strings.resolve(
              progress.playing
                  ? ThemeStringKey.playerPause
                  : ThemeStringKey.playerPlay,
            ),
            onPressed: progress.playing
                ? () => ref.read(playerControllerProvider.notifier).pause()
                : () => ref
                      .read(playerControllerProvider.notifier)
                      .resumeOrPlayCurrent(),
            icon: Icon(
              progress.playing ? Icons.pause : Icons.play_arrow,
              size: 32,
              color: ink,
            ),
          ),
        ),
        _PlainAction(
          key: const Key('mobile-now-playing-next'),
          tooltip: strings.resolve(ThemeStringKey.playerNext),
          icon: Icons.skip_next,
          iconSize: 30,
          color: ink,
          onTap: () => ref.read(playerControllerProvider.notifier).playNext(),
        ),
        _PlainAction(
          key: const Key('mobile-now-playing-playlist'),
          tooltip: strings.resolve(ThemeStringKey.playerQueue),
          icon: Icons.playlist_play,
          iconSize: 24,
          color: quietInk,
          onTap: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75,
            ),
            builder: (sheetContext) => Theme(
              data: Theme.of(context),
              child: SafeArea(
                child: SizedBox(
                  height: MediaQuery.sizeOf(sheetContext).height * 0.7,
                  child: QueuePage(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MobileFavoriteButton extends ConsumerWidget {
  const _MobileFavoriteButton({required this.item, required this.color});

  final PlaybackItem item;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    final favorite =
        ref
            .watch(playlistControllerProvider)
            .value
            ?.where((playlist) => playlist.id == PlaylistRepository.favoritesId)
            .any(
              (playlist) =>
                  playlist.items.any((candidate) => candidate.id == item.id),
            ) ??
        false;
    return _PlainAction(
      key: const Key('mobile-now-playing-like'),
      tooltip: strings.resolve(
        favorite
            ? ThemeStringKey.playerRemoveFromLiked
            : ThemeStringKey.playerAddToLiked,
      ),
      icon: favorite ? Icons.favorite : Icons.favorite_border,
      color: color,
      onTap: () =>
          ref.read(playlistControllerProvider.notifier).toggleFavorite(item),
    );
  }
}

/// An unframed touch target: mobile transport icons are glyph-only.
class _PlainAction extends StatelessWidget {
  const _PlainAction({
    super.key,
    required this.color,
    this.icon,
    this.iconSize = 22,
    this.tooltip,
    this.onTap,
  });

  final IconData? icon;
  final double iconSize;
  final Color color;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: 36,
      height: 36,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Icon(icon, size: iconSize, color: color),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

String _formatTime(Duration duration) {
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

IconData _modeIcon(PlaybackMode? mode) => switch (mode) {
  PlaybackMode.random => Icons.shuffle,
  PlaybackMode.allLoop => Icons.repeat,
  PlaybackMode.singleLoop => Icons.repeat_one,
  _ => Icons.replay_circle_filled_outlined,
};

PlaybackMode _nextMode(PlaybackMode? mode) => switch (mode) {
  PlaybackMode.random => PlaybackMode.allLoop,
  PlaybackMode.allLoop => PlaybackMode.singleLoop,
  PlaybackMode.singleLoop => PlaybackMode.sequence,
  _ => PlaybackMode.random,
};

String _modeLabel(ThemeStrings strings, PlaybackMode? mode) =>
    strings.resolve(switch (mode) {
      PlaybackMode.random => ThemeStringKey.modeRandom,
      PlaybackMode.allLoop => ThemeStringKey.modeAllLoop,
      PlaybackMode.singleLoop => ThemeStringKey.modeSingleLoop,
      _ => ThemeStringKey.modeSequence,
    });
