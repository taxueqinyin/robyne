import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robyne/core/theme/application/theme_providers.dart';
import 'package:robyne/features/player/application/player_providers.dart';
import 'package:robyne/features/player/domain/playback_item.dart';
import 'package:robyne/features/player/presentation/now_playing_page.dart';
import 'package:robyne/shared/widgets/song_actions_menu.dart';

import 'support/xuan_fixture.dart';

const PlaybackItem _item = PlaybackItem(
  id: 'plugin:x:A',
  type: PlaybackItemType.plugin,
  title: '测试歌曲',
  artist: '测试歌手',
  duration: Duration(minutes: 2),
);

void main() {
  tearDown(endSongMenu);

  testWidgets('the phone song more button opens the desktop song menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    await tester.pump();

    await tester.tap(find.byKey(const Key('mobile-now-playing-song-more')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('歌曲相关功能'), findsOneWidget);
    expect(find.text('下一首播放'), findsOneWidget);
    expect(find.text('歌词相关功能'), findsNothing);
  });

  testWidgets('the phone lyric more button opens the desktop lyric menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    await tester.pump();

    await tester.tap(find.byKey(const Key('mobile-now-playing-cover-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    await tester.tap(find.byKey(const Key('mobile-now-playing-lyric-more')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('歌词相关功能'), findsOneWidget);
    expect(find.text('搜索并关联歌词'), findsOneWidget);
    expect(find.text('歌曲相关功能'), findsNothing);
  });
}

Widget _app() {
  return ProviderScope(
    overrides: [
      baseThemePackageProvider.overrideWithValue(xuanFixture()),
      playerControllerProvider.overrideWith(
        () => _SeededController(
          const PlayerControllerState(
            queue: <PlaybackItem>[_item],
            currentItem: _item,
            lastDuration: Duration(minutes: 2),
          ),
        ),
      ),
    ],
    child: const MaterialApp(
      home: Scaffold(
        body: NowPlayingPage(immersive: true, mobile: true, onClose: null),
      ),
    ),
  );
}

class _SeededController extends PlayerController {
  _SeededController(this._seed);

  final PlayerControllerState _seed;

  @override
  Future<PlayerControllerState> build() async => _seed;
}
