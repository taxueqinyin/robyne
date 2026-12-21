import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robyne/app/router.dart';
import 'package:robyne/core/result/result.dart';
import 'package:robyne/core/theme/application/theme_providers.dart';
import 'package:robyne/features/lyrics/application/lyrics_providers.dart';
import 'package:robyne/features/lyrics/domain/lyric_document.dart';
import 'package:robyne/features/player/application/player_providers.dart';
import 'package:robyne/features/player/domain/audio_player_service.dart';
import 'package:robyne/features/player/domain/media_source.dart';
import 'package:robyne/features/player/domain/playback_item.dart';
import 'package:robyne/features/player/presentation/mobile_now_playing_page.dart';
import 'package:robyne/features/player/presentation/now_playing_page.dart';

import 'support/xuan_fixture.dart';

const PlaybackItem _item = PlaybackItem(
  id: 'plugin:x:A',
  type: PlaybackItemType.plugin,
  title: '测试歌曲',
  platform: 'Test',
  artist: '测试歌手',
  album: '测试专辑',
  duration: Duration(minutes: 2, seconds: 3),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the phone cover view fades its sides and keeps a blank footer', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    await tester.pumpWidget(_app(mobile: true));
    await tester.pump();

    final cover = find.byKey(const Key('mobile-now-playing-cover-toggle'));
    expect(cover, findsOneWidget);
    final artworkMask = tester.widget<ShaderMask>(
      find.descendant(of: cover, matching: find.byType(ShaderMask)),
    );
    final shader = artworkMask.shaderCallback(
      const Rect.fromLTWH(0, 0, 400, 400),
    );
    expect(shader, isA<Shader>());
    expect(artworkMask.blendMode, BlendMode.dstIn);
    final footer = find.byKey(const Key('mobile-now-playing-footer-space'));
    expect(footer, findsOneWidget);
    expect(tester.getRect(footer).bottom, closeTo(800, 0.01));
    expect(
      find.descendant(of: footer, matching: find.byType(Icon)),
      findsNothing,
    );
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('心动'), findsNothing);
    expect(find.text('歌曲百科'), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.byKey(const Key('mobile-now-playing-refresh')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone player uses unframed actions and lifted controls', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    await tester.pumpWidget(_app(mobile: true));
    await tester.pump();

    final actionRow = find.byKey(const Key('mobile-now-playing-actions'));
    final progress = find.byKey(const Key('mobile-now-playing-progress'));
    final play = find.byKey(const Key('mobile-now-playing-play'));
    expect(actionRow, findsOneWidget);
    expect(progress, findsOneWidget);
    expect(play, findsOneWidget);
    expect(
      tester.getRect(actionRow).bottom,
      lessThanOrEqualTo(tester.getRect(progress).top),
    );
    expect(
      tester.getRect(progress).bottom,
      lessThanOrEqualTo(tester.getRect(play).top),
    );

    final buttons = <Key>[
      const Key('mobile-now-playing-share'),
      const Key('mobile-now-playing-like'),
      const Key('mobile-now-playing-song-more'),
      const Key('mobile-now-playing-mode'),
      const Key('mobile-now-playing-previous'),
      const Key('mobile-now-playing-play'),
      const Key('mobile-now-playing-next'),
      const Key('mobile-now-playing-playlist'),
    ];
    for (final key in buttons) {
      final finder = find.byKey(key);
      expect(finder, findsOneWidget, reason: '$key should stay functional');
      expect(
        find.descendant(of: finder, matching: find.byType(DecoratedBox)),
        findsNothing,
        reason: '$key must not have a circular outline',
      );
    }
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    expect(find.byKey(const Key('mobile-now-playing-quality')), findsOneWidget);
    expect(find.text('极高音质'), findsNothing);
    expect(find.text('flac'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the share button copies title, artist and source', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(_app(mobile: true));
    await tester.pump();
    await tester.tap(find.byKey(const Key('mobile-now-playing-share')));
    await tester.pump();

    expect(copied, <String>['测试歌曲 | 测试歌手 | Test']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tapping the cover opens lyrics; tapping lyrics returns to cover',
    (tester) async {
      _setViewport(tester, const Size(400, 800));
      await tester.pumpWidget(_app(mobile: true));
      await tester.pump();

      final coverActions = tester.getRect(
        find.byKey(const Key('mobile-now-playing-actions')),
      );
      final coverLike = tester.getCenter(
        find.byKey(const Key('mobile-now-playing-like')),
      );
      final coverMore = tester.getCenter(
        find.byKey(const Key('mobile-now-playing-song-more')),
      );
      final coverProgress = tester.getRect(
        find.byKey(const Key('mobile-now-playing-progress')),
      );

      await tester.tap(
        find.byKey(const Key('mobile-now-playing-cover-toggle')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));

      expect(
        find.byKey(const Key('mobile-now-playing-lyrics-toggle')),
        findsOneWidget,
      );
      expect(find.text('测试歌曲 · 测试歌手/测试专辑'), findsOneWidget);
      expect(find.text('第一句歌词'), findsOneWidget);
      expect(find.text('心动'), findsNothing);
      expect(find.text('歌曲百科'), findsNothing);
      expect(
        find.byKey(const Key('mobile-now-playing-translate')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('mobile-now-playing-lyric-more')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('mobile-now-playing-song-more')),
        findsNothing,
      );

      final lyricsActions = tester.getRect(
        find.byKey(const Key('mobile-now-playing-actions')),
      );
      final lyricLike = tester.getCenter(
        find.byKey(const Key('mobile-now-playing-like')),
      );
      final lyricMore = tester.getCenter(
        find.byKey(const Key('mobile-now-playing-lyric-more')),
      );
      final lyricProgress = tester.getRect(
        find.byKey(const Key('mobile-now-playing-progress')),
      );
      expect(lyricsActions.top, closeTo(coverActions.top, 0.01));
      expect(lyricLike, equals(coverLike));
      expect(lyricMore.dx, closeTo(coverMore.dx, 0.01));
      expect(lyricMore.dy, closeTo(coverMore.dy, 0.01));
      expect(lyricProgress.top, closeTo(coverProgress.top, 0.01));
      expect(lyricsActions.bottom, lessThanOrEqualTo(lyricProgress.top));

      await tester.tap(
        find.byKey(const Key('mobile-now-playing-lyrics-toggle')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      expect(
        find.byKey(const Key('mobile-now-playing-cover-toggle')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('song and lyric more buttons have separate touch entry points', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final songAnchors = <Offset>[];
    final lyricAnchors = <Offset>[];

    await tester.pumpWidget(
      _mobileApp(
        onSongMore: (anchor) async => songAnchors.add(anchor),
        onLyricMore: (anchor) async => lyricAnchors.add(anchor),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('mobile-now-playing-song-more')));
    await tester.pump();
    expect(songAnchors, hasLength(1));
    expect(lyricAnchors, isEmpty);

    await tester.tap(find.byKey(const Key('mobile-now-playing-cover-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await tester.tap(find.byKey(const Key('mobile-now-playing-lyric-more')));
    await tester.pump();
    expect(songAnchors, hasLength(1));
    expect(lyricAnchors, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow desktop window keeps the desktop player', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    await tester.pumpWidget(_app(mobile: false));
    await tester.pump();

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byKey(const Key('mobile-now-playing')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone player renders in landscape without overflow', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 360));
    await tester.pumpWidget(_app(mobile: true));
    await tester.pump();
    expect(find.byKey(const Key('mobile-now-playing')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('mobile-now-playing-cover-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    expect(
      find.byKey(const Key('mobile-now-playing-lyrics-toggle')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  group('the shell chooses the immersive player by size class', () {
    testWidgets('a phone-sized shell uses the full-screen player', (
      tester,
    ) async {
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      _setViewport(tester, const Size(400, 800));

      await _pumpShell(tester);
      expect(find.byKey(const Key('mobile-now-playing')), findsOneWidget);
      expect(find.byKey(const Key('now-playing-close')), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = previous;
    });

    testWidgets('an expanded window keeps the desktop player', (tester) async {
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      _setViewport(tester, const Size(1280, 900));

      await _pumpShell(tester);
      expect(find.byKey(const Key('mobile-now-playing')), findsNothing);
      expect(find.byKey(const Key('now-playing-immersive')), findsOneWidget);
      expect(find.byKey(const Key('now-playing-close')), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = previous;
    });
  });
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app({required bool mobile}) {
  return ProviderScope(
    overrides: [
      baseThemePackageProvider.overrideWithValue(xuanFixture()),
      audioPlayerServiceProvider.overrideWithValue(
        _FakeAudio(
          const PlayerSnapshot(
            currentSource: MediaSource(url: 'test://a', quality: 'flac'),
          ),
        ),
      ),
      playerControllerProvider.overrideWith(
        () => _SeededController(
          const PlayerControllerState(
            queue: <PlaybackItem>[_item],
            currentItem: _item,
            lastDuration: Duration(minutes: 2, seconds: 3),
          ),
        ),
      ),
      storedCurrentLyricsProvider.overrideWith(
        (ref) async => LyricDocument.parse(
          '[00:00.00]第一句歌词\n[00:08.00]第二句歌词',
          sourceType: LyricSourceType.plugin,
        ),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(body: NowPlayingPage(immersive: true, mobile: mobile)),
    ),
  );
}

Widget _mobileApp({
  required Future<void> Function(Offset anchor) onSongMore,
  required Future<void> Function(Offset anchor) onLyricMore,
}) {
  return ProviderScope(
    overrides: [
      baseThemePackageProvider.overrideWithValue(xuanFixture()),
      audioPlayerServiceProvider.overrideWithValue(
        _FakeAudio(
          const PlayerSnapshot(
            currentSource: MediaSource(url: 'test://a', quality: 'flac'),
          ),
        ),
      ),
      playerControllerProvider.overrideWith(
        () => _SeededController(
          const PlayerControllerState(
            queue: <PlaybackItem>[_item],
            currentItem: _item,
            lastDuration: Duration(minutes: 2, seconds: 3),
          ),
        ),
      ),
      storedCurrentLyricsProvider.overrideWith(
        (ref) async => LyricDocument.parse(
          '[00:00.00]第一句歌词\n[00:08.00]第二句歌词',
          sourceType: LyricSourceType.plugin,
        ),
      ),
    ],
    child: MaterialApp(
      home: _ThemedMobilePlayer(
        onSongMore: onSongMore,
        onLyricMore: onLyricMore,
      ),
    ),
  );
}

class _ThemedMobilePlayer extends ConsumerWidget {
  const _ThemedMobilePlayer({
    required this.onSongMore,
    required this.onLyricMore,
  });

  final Future<void> Function(Offset anchor) onSongMore;
  final Future<void> Function(Offset anchor) onLyricMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Theme(
      data: ref.watch(nowPlayingThemeDataProvider),
      child: Scaffold(
        body: MobileNowPlayingPage(
          item: _item,
          onClose: null,
          onSongMore: onSongMore,
          onLyricMore: onLyricMore,
        ),
      ),
    );
  }
}

Future<void> _pumpShell(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Object>[
        baseThemePackageProvider.overrideWithValue(xuanFixture()),
        audioPlayerServiceProvider.overrideWithValue(_FakeAudio()),
        playerControllerProvider.overrideWith(
          () => _SeededController(
            const PlayerControllerState(
              queue: <PlaybackItem>[_item],
              currentItem: _item,
              lastDuration: Duration(minutes: 2, seconds: 3),
            ),
          ),
        ),
        storedCurrentLyricsProvider.overrideWith(
          (ref) async => LyricDocument.parse(
            '[00:00.00]第一句歌词\n[00:08.00]第二句歌词',
            sourceType: LyricSourceType.plugin,
          ),
        ),
      ].cast(),
      child: Consumer(
        builder: (context, ref, _) => MaterialApp(
          theme: ref.watch(darkThemeDataProvider),
          home: const RobyneShell(),
        ),
      ),
    ),
  );
  await tester.pump();
  ProviderScope.containerOf(
    tester.element(find.byType(RobyneShell)),
  ).read(nowPlayingImmersiveProvider.notifier).open();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

class _SeededController extends PlayerController {
  _SeededController(this._seed);

  final PlayerControllerState _seed;

  @override
  Future<PlayerControllerState> build() async => _seed;
}

class _FakeAudio implements AudioPlayerService {
  _FakeAudio([this._snapshot = const PlayerSnapshot()]);

  final PlayerSnapshot _snapshot;

  @override
  PlayerSnapshot get snapshot => _snapshot;

  @override
  Stream<PlayerSnapshot> get snapshots async* {
    yield _snapshot;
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
  Future<Result<void>> seek(Duration position) async => const Ok(null);

  @override
  Future<Result<void>> setVolume(double volume) async => const Ok(null);

  @override
  Future<Result<void>> stop() async => const Ok(null);

  @override
  Future<void> dispose() async {}
}
