import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robyne/core/layout/window_size_class.dart';
import 'package:robyne/core/result/result.dart';
import 'package:robyne/core/theme/application/theme_providers.dart';
import 'package:robyne/features/player/application/player_providers.dart';
import 'package:robyne/features/player/domain/audio_player_service.dart';
import 'package:robyne/features/player/domain/media_source.dart';
import 'package:robyne/features/player/domain/playback_item.dart';
import 'package:robyne/features/player/presentation/now_playing_page.dart';
import 'package:robyne/features/player/presentation/player_bar.dart';
import 'package:robyne/features/player/presentation/progress_slider.dart';
import 'package:robyne/features/player/presentation/queue_page.dart';
import 'package:robyne/features/playlists/application/playlist_providers.dart';
import 'package:robyne/features/playlists/domain/music_playlist.dart';

import 'support/xuan_fixture.dart';

/// Representative surfaces the app must render without dropping content.
///
/// Each size deliberately sits on a different side of the Material 3
/// breakpoints defined in [WindowSizeClass]:
///
/// - phone portrait: compact width + medium height
/// - phone landscape: medium width + compact height (the case that used to
///   borrow the desktop shell and clip its content)
/// - desktop: expanded width + expanded height
const _phonePortrait = Size(400, 800);
const _phoneLandscape = Size(800, 360);
const _desktop = Size(1280, 900);

void main() {
  group('RobyneLayoutForms', () {
    test('resolves exactly three shell forms', () {
      expect(
        RobyneLayoutForms.fromSize(const Size(400, 800)),
        RobyneLayoutForm.phonePortrait,
      );
      expect(
        RobyneLayoutForms.fromSize(const Size(800, 360)),
        RobyneLayoutForm.tablet,
      );
      expect(
        RobyneLayoutForms.fromSize(const Size(760, 760)),
        RobyneLayoutForm.tablet,
      );
      expect(
        RobyneLayoutForms.fromSize(const Size(1024, 768)),
        RobyneLayoutForm.desktop,
      );
      expect(
        RobyneLayoutForms.fromSize(const Size(1280, 900)),
        RobyneLayoutForm.desktop,
      );
    });

    test('both mobile forms share the same content decisions', () {
      for (final form in <RobyneLayoutForm>[
        RobyneLayoutForm.phonePortrait,
        RobyneLayoutForm.tablet,
      ]) {
        expect(form.isMobile, isTrue);
        expect(form.isDesktop, isFalse);
      }
      expect(RobyneLayoutForm.phonePortrait.hasBottomTabs, isTrue);
      expect(RobyneLayoutForm.phonePortrait.hasLeftTabs, isFalse);
      expect(RobyneLayoutForm.tablet.hasBottomTabs, isFalse);
      expect(RobyneLayoutForm.tablet.hasLeftTabs, isTrue);
    });
  });

  group('WindowSizeClass', () {
    test('classifies width and height independently', () {
      expect(
        WindowSizeClass.fromSize(const Size(400, 800)),
        isA<WindowSizeClass>()
            .having((c) => c.width, 'width', WindowWidthClass.compact)
            .having((c) => c.height, 'height', WindowHeightClass.medium),
      );

      // The exact combination that regressed: a landscape phone is NOT wide.
      final landscape = WindowSizeClass.fromSize(_phoneLandscape);
      expect(landscape.width, WindowWidthClass.medium);
      expect(landscape.height, WindowHeightClass.compact);
      expect(landscape.isCompactHeight, isTrue);
      expect(landscape.isCompactWidth, isFalse);

      final desktop = WindowSizeClass.fromSize(_desktop);
      expect(desktop.width, WindowWidthClass.expanded);
      expect(desktop.height, WindowHeightClass.expanded);
      expect(desktop.isCompactHeight, isFalse);
    });

    test('clamps declared dimensions into the viewport', () {
      final sizeClass = WindowSizeClass.fromSize(const Size(400, 800));
      // 300dp cover art in a 400dp-wide window must shrink.
      expect(sizeClass.clampDimension(300, maxRatio: 0.62), lessThan(300));
      // A value that already fits is left alone.
      expect(sizeClass.clampDimension(100, maxRatio: 0.62), 100);
    });
  });

  group('survives every viewport without overflow', () {
    for (final size in <Size>[_phonePortrait, _phoneLandscape, _desktop]) {
      testWidgets('PlayerBar renders at $size', (tester) async {
        await _pumpAt(
          tester,
          size,
          Consumer(
            builder: (context, ref, _) =>
                const Scaffold(body: SizedBox(height: 400, child: PlayerBar())),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(PlayerBar), findsOneWidget);
      });

      testWidgets('QueuePage renders at $size', (tester) async {
        await _pumpAt(
          tester,
          size,
          Consumer(builder: (context, ref, _) => const QueuePage()),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(QueuePage), findsOneWidget);
      });

      testWidgets('NowPlayingPage renders at $size', (tester) async {
        final item = PlaybackItem.plugin(
          platform: 'Test',
          musicId: 'A',
          title: 'A Very Long Track Title That Must Not Overflow',
          raw: const <String, Object?>{'id': 'A'},
        );
        await _pumpAt(
          tester,
          size,
          Consumer(builder: (context, ref, _) => const NowPlayingPage()),
          overrides: [
            playerControllerProvider.overrideWith(
              () => _SeededPlayerController(
                PlayerControllerState(
                  queue: <PlaybackItem>[item],
                  currentItem: item,
                ),
              ),
            ),
            playlistControllerProvider.overrideWith(
              () => _SeededPlaylistController(),
            ),
          ],
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('landscape phone keeps the transport controls reachable', (
    tester,
  ) async {
    final audio = _FakeAudio(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        position: Duration(minutes: 1),
      ),
    );

    await _pumpAt(
      tester,
      _phoneLandscape,
      Consumer(
        builder: (context, ref, _) =>
            const Scaffold(body: SizedBox(height: 64, child: PlayerBar())),
      ),
      overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
    );

    // The mini bar must keep play/pause and a way through to the full
    // transport; the progress row is gone because a 360dp window cannot
    // afford it. `mobile-portrait.png` gives the phone bar no previous/next
    // buttons, so the identity block opens the Now Playing page — the
    // controls are relocated, not dropped.
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byKey(const Key('player-identity')), findsOneWidget);
    expect(find.byKey(const Key('player-progress-slider')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('immersive player has one close affordance', (tester) async {
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'Track',
      raw: const <String, Object?>{'id': 'A'},
    );
    await _pumpAt(
      tester,
      _desktop,
      Consumer(
        builder: (context, ref, _) => NowPlayingPage(
          immersive: true,
          showWindowControls: true,
          onClose: () {},
        ),
      ),
      overrides: [
        playerControllerProvider.overrideWith(
          () => _SeededPlayerController(
            PlayerControllerState(
              queue: <PlaybackItem>[item],
              currentItem: item,
            ),
          ),
        ),
        playlistControllerProvider.overrideWith(
          () => _SeededPlaylistController(),
        ),
      ],
    );

    expect(find.byKey(const Key('now-playing-close')), findsOneWidget);
    expect(
      find.byKey(const Key('now-playing-window-controls')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile immersive player has no window buttons', (tester) async {
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'Track',
      raw: const <String, Object?>{'id': 'A'},
    );
    await _pumpAt(
      tester,
      _phonePortrait,
      Consumer(
        builder: (context, ref, _) => NowPlayingPage(
          immersive: true,
          showWindowControls: true,
          onClose: () {},
        ),
      ),
      overrides: [
        playerControllerProvider.overrideWith(
          () => _SeededPlayerController(
            PlayerControllerState(
              queue: <PlaybackItem>[item],
              currentItem: item,
            ),
          ),
        ),
        playlistControllerProvider.overrideWith(
          () => _SeededPlaylistController(),
        ),
      ],
    );

    expect(find.byKey(const Key('now-playing-window-controls')), findsNothing);
    expect(find.byKey(const Key('now-playing-drag-region')), findsNothing);
    // The close affordance is the phone's only visible way out of the
    // immersive surface: the auto-hiding desktop chrome never renders here,
    // so the button must be part of the static layout.
    expect(find.byKey(const Key('now-playing-close')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('immersive progress slider seeks playback', (tester) async {
    final audio = _FakeAudio(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        position: Duration(minutes: 1),
      ),
    );
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'Track',
      raw: const <String, Object?>{'id': 'A'},
    );
    await _pumpAt(
      tester,
      _desktop,
      Consumer(
        builder: (context, ref, _) => NowPlayingPage(
          immersive: true,
          showWindowControls: true,
          onClose: () {},
        ),
      ),
      overrides: [
        audioPlayerServiceProvider.overrideWithValue(audio),
        playerControllerProvider.overrideWith(
          () => _SeededPlayerController(
            PlayerControllerState(
              queue: <PlaybackItem>[item],
              currentItem: item,
            ),
          ),
        ),
        playlistControllerProvider.overrideWith(
          () => _SeededPlaylistController(),
        ),
      ],
    );

    final slider = find.byKey(const Key('now-playing-progress'));
    expect(slider, findsOneWidget);
    // Scrubbing previews locally and commits on release; the end callback is
    // the one wired to playback.
    expect(tester.widget<ProgressSlider>(slider).onChangeEnd, isNotNull);
    await tester.drag(slider, const Offset(120, 0));
    await tester.pump();
    expect(audio.seekCalls, isNotEmpty);
  });

  testWidgets('the lyric pane does not build a scrollbar', (tester) async {
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'Track',
      raw: const <String, Object?>{'id': 'A'},
    );
    await _pumpAt(
      tester,
      _desktop,
      Consumer(
        builder: (context, ref, _) => NowPlayingPage(
          immersive: true,
          showWindowControls: true,
          onClose: () {},
        ),
      ),
      overrides: [
        playerControllerProvider.overrideWith(
          () => _SeededPlayerController(
            PlayerControllerState(
              queue: <PlaybackItem>[item],
              currentItem: item,
            ),
          ),
        ),
        playlistControllerProvider.overrideWith(
          () => _SeededPlaylistController(),
        ),
      ],
    );

    // The lyrics pane uses the no-scrollbar behavior even before a document
    // is linked, so the auto-follow jump cannot flash a scrollbar later.
    final scrollable = find.byType(Scrollable);
    expect(scrollable, findsWidgets);
    expect(find.byType(Scrollbar), findsNothing);
  });

  testWidgets('immersive window controls hide and reappear with the pointer', (
    tester,
  ) async {
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'Track',
      raw: const <String, Object?>{'id': 'A'},
    );
    await _pumpAt(
      tester,
      _desktop,
      Consumer(
        builder: (context, ref, _) => NowPlayingPage(
          immersive: true,
          showWindowControls: true,
          onClose: () {},
        ),
      ),
      overrides: [
        playerControllerProvider.overrideWith(
          () => _SeededPlayerController(
            PlayerControllerState(
              queue: <PlaybackItem>[item],
              currentItem: item,
            ),
          ),
        ),
        playlistControllerProvider.overrideWith(
          () => _SeededPlaylistController(),
        ),
      ],
    );

    final opacity = tester.widget<AnimatedOpacity>(
      find.byKey(const Key('now-playing-window-controls')),
    );
    expect(opacity.opacity, 1);

    await tester.pump(const Duration(milliseconds: 1100));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const Key('now-playing-window-controls')),
          )
          .opacity,
      0,
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    // The chrome bands are the only hover surfaces: the top controls sit in
    // the window's top edge, so the pointer has to land inside that 40dp row
    // for the chrome to appear. The page's centre is the lyrics, which must
    // not hold the chrome up.
    await mouse.addPointer(location: const Offset(1200, 20));
    await mouse.moveTo(const Offset(1201, 21));
    await tester.pump();
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const Key('now-playing-window-controls')),
          )
          .opacity,
      1,
    );
    await mouse.removePointer();
    await tester.pump(const Duration(milliseconds: 1100));
  });

  testWidgets('desktop keeps the full player bar', (tester) async {
    final audio = _FakeAudio(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        position: Duration(minutes: 1),
        volume: 50,
      ),
    );

    await _pumpAt(
      tester,
      _desktop,
      Consumer(
        builder: (context, ref, _) =>
            const Scaffold(body: SizedBox(height: 200, child: PlayerBar())),
      ),
      overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
    );

    expect(find.byKey(const Key('player-progress-slider')), findsOneWidget);
    expect(find.byKey(const Key('player-volume-button')), findsOneWidget);
    expect(find.byKey(const Key('player-mode-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // The elastic bar went through several regressions at width classes that no
  // other test covered: 600dp (below the mode/skip breakpoint) and 1000dp
  // (above the desktop breakpoint but too narrow for the old fixed columns).
  for (final width in <double>[600, 660, 720, 840, 960, 1000, 1180]) {
    testWidgets('player bar survives ${width}dp without overflow', (
      tester,
    ) async {
      final audio = _FakeAudio(
        const PlayerSnapshot(
          currentSource: MediaSource(url: 'https://example.com/a.mp3'),
          duration: Duration(minutes: 3),
          position: Duration(minutes: 1),
          volume: 50,
        ),
      );

      await _pumpAt(
        tester,
        Size(width, 900),
        Consumer(
          builder: (context, ref, _) =>
              const Scaffold(body: SizedBox(height: 200, child: PlayerBar())),
        ),
        overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
      );

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mobile queue tabs keep one stable toolbar and row layout', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      _phonePortrait,
      Consumer(builder: (context, ref, _) => const QueuePage()),
      overrides: [baseThemePackageProvider.overrideWithValue(xuanFixture())],
    );
    expect(find.byType(TabBar), findsNothing);
    expect(find.byKey(const Key('queue-tab-current')), findsOneWidget);
    expect(find.byKey(const Key('queue-tab-history')), findsOneWidget);
    expect(find.text('当前播放'), findsOneWidget);
    expect(find.text('历史记录'), findsOneWidget);
    expect(find.text('播放队列'), findsNothing);
    expect(find.byKey(const Key('queue-mode-button')), findsOneWidget);
    expect(find.byKey(const Key('clear-list-button')), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(find.byIcon(Icons.clear_all), findsNothing);
    final tabsRect = tester.getRect(find.byKey(const Key('queue-tab-current')));
    final toolbarRect = tester.getRect(
      find.byKey(const Key('clear-list-button')),
    );

    await tester.tap(find.byKey(const Key('queue-tab-history')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('queue-mode-button')), findsNothing);
    expect(find.byKey(const Key('clear-list-button')), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const Key('queue-tab-current'))),
      tabsRect,
      reason: 'switching tabs must not move the fixed text tabs',
    );
    expect(
      tester.getRect(find.byKey(const Key('clear-list-button'))),
      toolbarRect,
      reason: 'switching tabs must not move the fixed toolbar',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mobile queue mode shows its label and count and still switches',
    (tester) async {
      final items = List<PlaybackItem>.generate(
        30,
        (index) => PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$index',
          title: 'Track $index',
          raw: <String, Object?>{'id': '$index'},
        ),
      );
      final controller = _SeededPlayerController(
        PlayerControllerState(
          queue: items,
          currentItem: items.first,
          playbackMode: PlaybackMode.allLoop,
        ),
      );
      await _pumpAt(
        tester,
        _phonePortrait,
        Consumer(builder: (context, ref, _) => const QueuePage()),
        overrides: <Object>[
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
          playerControllerProvider.overrideWith(() => controller),
        ],
      );
      final modeButton = find.byKey(const Key('queue-mode-button'));
      expect(modeButton, findsOneWidget);
      expect(find.text('列表循环(30)'), findsOneWidget);
      expect(find.byIcon(Icons.repeat), findsOneWidget);

      await tester.tap(modeButton);
      await tester.pump();
      expect(controller.modeChanges, <PlaybackMode>[PlaybackMode.singleLoop]);
      expect(tester.takeException(), isNull);
    },
  );
}

/// Pumps [child] inside a viewport of exactly [size] logical pixels.
///
/// Flutter widget tests default to 800x600, which hides every compact-height
/// defect; the size must be injected explicitly.
Future<void> _pumpAt(
  WidgetTester tester,
  Size size,
  Widget child, {
  List<Object>? overrides,
}) async {
  // Flutter widget tests default to 800x600, which hides every compact-height
  // defect; the size must be injected explicitly.
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(
    ProviderScope(
      overrides: (overrides ?? const <Object>[]).cast(),
      child: MaterialApp(
        home: Scaffold(body: SizedBox.expand(child: child)),
      ),
    ),
  );
  await tester.pump();
  // Allow the framework to surface layout overflow errors.
  await tester.pump(const Duration(milliseconds: 100));
}

class _SeededPlayerController extends PlayerController {
  _SeededPlayerController(this._state);

  final PlayerControllerState _state;
  final List<PlaybackMode> modeChanges = <PlaybackMode>[];

  @override
  Future<PlayerControllerState> build() async => _state;

  @override
  Future<void> setPlaybackMode(PlaybackMode mode) async {
    modeChanges.add(mode);
  }
}

class _SeededPlaylistController extends PlaylistController {
  @override
  Future<List<MusicPlaylist>> build() async => const <MusicPlaylist>[];
}

class _FakeAudio implements AudioPlayerService {
  _FakeAudio([this._snapshot = const PlayerSnapshot()]);

  final _controller = StreamController<PlayerSnapshot>.broadcast();
  final seekCalls = <Duration>[];
  // Kept mutable so a test can re-emit a new snapshot mid-widget.
  // ignore: prefer_final_fields
  PlayerSnapshot _snapshot;

  @override
  PlayerSnapshot get snapshot => _snapshot;

  @override
  Stream<PlayerSnapshot> get snapshots async* {
    yield _snapshot;
    yield* _controller.stream;
  }

  @override
  Future<Result<void>> play(
    MediaSource source, {
    Duration startPosition = Duration.zero,
    Duration expectedDuration = Duration.zero,
  }) async => const Ok(null);

  @override
  Future<Result<void>> pause() async => const Ok(null);

  @override
  Future<Result<void>> resume() async => const Ok(null);

  @override
  Future<Result<void>> seek(Duration position) async {
    seekCalls.add(position);
    return const Ok(null);
  }

  @override
  Future<Result<void>> setVolume(double volume) async => const Ok(null);

  @override
  Future<Result<void>> stop() async => const Ok(null);

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}
