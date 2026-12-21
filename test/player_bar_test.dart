import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robyne/core/result/result.dart';
import 'package:robyne/features/player/application/player_providers.dart';
import 'package:robyne/features/player/domain/audio_player_service.dart';
import 'package:robyne/features/player/domain/media_source.dart';
import 'package:robyne/features/player/domain/playback_item.dart';
import 'package:robyne/features/player/presentation/player_bar.dart';
import 'package:robyne/features/player/presentation/progress_slider.dart';

void main() {
  testWidgets('play pause button resumes after playback is paused', (
    tester,
  ) async {
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        playing: false,
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.pause), findsNothing);

    final playButton = find.widgetWithIcon(IconButton, Icons.play_arrow);
    expect(tester.widget<IconButton>(playButton).onPressed, isNotNull);

    await tester.tap(playButton);
    await tester.pump();

    expect(audio.resumeCount, 1);
  });

  testWidgets(
    'restored current item enables play button without a loaded source',
    (tester) async {
      // The design spec (§5.1) hides the volume slider below a 960dp window,
      // so this test has to declare a desktop viewport to see it.
      _setViewport(tester, const Size(1280, 900));
      final audio = _FakeAudioPlayerService();
      final item = PlaybackItem.plugin(
        platform: 'Test',
        musicId: 'A',
        title: 'A',
        raw: const <String, Object?>{'id': 'A'},
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            playerControllerProvider.overrideWith(
              () => _SeededPlayerController(
                PlayerControllerState(
                  queue: <PlaybackItem>[item],
                  currentItem: item,
                  volume: 32,
                  lastPosition: const Duration(seconds: 9),
                  lastDuration: const Duration(minutes: 3),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: PlayerBar())),
        ),
      );
      await tester.pump();

      final playButton = find.widgetWithIcon(IconButton, Icons.play_arrow);
      expect(tester.widget<IconButton>(playButton).onPressed, isNotNull);
      expect(find.byKey(const Key('player-volume-button')), findsOneWidget);
      expect(find.text('00:09'), findsOneWidget);
      expect(find.text('03:00'), findsOneWidget);

      final progressSlider = find.byKey(const Key('player-progress-slider'));
      // The bar's scrub line is enabled for seeking; the flat-at-rest look is
      // covered by `progress_slider_test.dart`.
      expect(
        tester.widget<ProgressSlider>(progressSlider).onChangeEnd,
        isNotNull,
      );
      await tester.drag(progressSlider, const Offset(80, 0));
      await tester.pump();
      expect(find.text('00:00 / 03:00'), findsNothing);
    },
  );

  testWidgets('narrow windows drop the volume slider, not the transport', (
    tester,
  ) async {
    _setViewport(tester, const Size(800, 600));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    // Design spec §5.1: below 960dp the desktop-only controls go, but
    // play/pause, mode and the queue entry must survive.
    expect(find.byKey(const Key('player-volume-slider')), findsNothing);
    expect(find.byKey(const Key('player-volume-button')), findsNothing);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byKey(const Key('player-mode-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow content column collapses before its controls overflow', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        volume: 50,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
        child: const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 520, child: PlayerBar()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // The window is wide, but a docked queue or a widened rail can still
    // leave the bar with a narrow content column. That case has to fall back
    // to the mini bar rather than overflow.
    expect(find.byKey(const Key('player-progress-slider')), findsNothing);
    expect(find.byKey(const Key('player-volume-button')), findsNothing);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'volume popover keeps the slider and percentage without a speaker',
    (tester) async {
      _setViewport(tester, const Size(1280, 900));
      final audio = _FakeAudioPlayerService(
        const PlayerSnapshot(
          currentSource: MediaSource(url: 'https://example.com/a.mp3'),
          duration: Duration(minutes: 3),
          volume: 8,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
          child: const MaterialApp(home: Scaffold(body: PlayerBar())),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('player-volume-slider')), findsNothing);

      await tester.tap(find.byKey(const Key('player-volume-button')));
      await tester.pump();

      final slider = tester.widget<Slider>(
        find.byKey(const Key('player-volume-slider')),
      );
      expect(slider.value, 8);

      final panel = tester.getRect(
        find.byKey(const Key('player-volume-popover')),
      );
      final sliderRect = tester.getRect(
        find.byKey(const Key('player-volume-slider')),
      );
      final button = tester.getRect(
        find.byKey(const Key('player-volume-button')),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('player-volume-popover')),
          matching: find.byIcon(Icons.volume_up),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('player-volume-percent')), findsOneWidget);
      expect(find.text('8%'), findsOneWidget);
      expect(sliderRect.height, greaterThan(panel.height * 0.8));
      expect(panel.bottom, lessThan(button.bottom));

      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('player-volume-slider')), findsNothing);
    },
  );

  testWidgets('volume popover responds to mouse wheel steps', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        volume: 8,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioPlayerServiceProvider.overrideWithValue(audio)],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('player-volume-button')));
    await tester.pump();

    final location = tester.getCenter(
      find.byKey(const Key('player-volume-slider')),
    );
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    pointer.hover(location);

    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -20)));
    await tester.pump();
    expect(find.text('13%'), findsOneWidget);

    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 20)));
    await tester.pump();
    expect(find.text('8%'), findsOneWidget);
  });

  testWidgets(
    'restoring playback keeps the saved position during zero snapshots',
    (tester) async {
      final audio = _FakeAudioPlayerService(
        const PlayerSnapshot(
          currentSource: MediaSource(url: 'https://example.com/a.mp3'),
          position: Duration.zero,
          duration: Duration(minutes: 3),
        ),
      );
      final item = PlaybackItem.plugin(
        platform: 'Test',
        musicId: 'A',
        title: 'A',
        raw: const <String, Object?>{'id': 'A'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            playerControllerProvider.overrideWith(
              () => _SeededPlayerController(
                PlayerControllerState(
                  queue: <PlaybackItem>[item],
                  currentItem: item,
                  lastPosition: const Duration(seconds: 50),
                  lastDuration: const Duration(minutes: 3),
                  restoreTargetPosition: const Duration(seconds: 50),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: PlayerBar())),
        ),
      );
      await tester.pump();

      expect(find.text('00:50'), findsOneWidget);
      expect(find.text('03:00'), findsOneWidget);
      expect(find.text('00:00 / 03:00'), findsNothing);
    },
  );

  testWidgets(
    'restoring playback keeps the saved duration during duration snapshots',
    (tester) async {
      final audio = _FakeAudioPlayerService(
        const PlayerSnapshot(
          currentSource: MediaSource(url: 'https://example.com/a.mp3'),
          position: Duration(seconds: 51),
          duration: Duration(minutes: 3, seconds: 1),
        ),
      );
      final item = PlaybackItem.plugin(
        platform: 'Test',
        musicId: 'A',
        title: 'A',
        raw: const <String, Object?>{'id': 'A'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            playerControllerProvider.overrideWith(
              () => _SeededPlayerController(
                PlayerControllerState(
                  queue: <PlaybackItem>[item],
                  currentItem: item,
                  lastPosition: const Duration(seconds: 50),
                  lastDuration: const Duration(minutes: 3),
                  restoreTargetPosition: const Duration(seconds: 50),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: PlayerBar())),
        ),
      );
      await tester.pump();

      expect(find.text('00:50'), findsOneWidget);
      expect(find.text('03:00'), findsOneWidget);
      expect(find.text('00:50 / 03:01'), findsNothing);
    },
  );

  testWidgets(
    'restored playback bridges rounded item and shorter saved duration',
    (tester) async {
      final audio = _FakeAudioPlayerService();
      final item = PlaybackItem.plugin(
        platform: 'Test',
        musicId: 'A',
        title: 'A',
        duration: const Duration(minutes: 3),
        raw: const <String, Object?>{'id': 'A'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            playerControllerProvider.overrideWith(
              () => _SeededPlayerController(
                PlayerControllerState(
                  queue: <PlaybackItem>[item],
                  currentItem: item,
                  lastPosition: const Duration(seconds: 50),
                  lastDuration: const Duration(minutes: 2, seconds: 58),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: PlayerBar())),
        ),
      );
      await tester.pump();

      expect(find.text('00:50'), findsOneWidget);
      expect(find.text('02:59'), findsOneWidget);
      expect(find.text('00:50 / 02:58'), findsNothing);
      expect(find.text('00:50 / 03:00'), findsNothing);
    },
  );

  testWidgets('loaded source with zero duration still shows saved duration', (
    tester,
  ) async {
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        position: Duration(seconds: 51),
      ),
    );
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'A',
      raw: const <String, Object?>{'id': 'A'},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _SeededPlayerController(
              PlayerControllerState(
                queue: <PlaybackItem>[item],
                currentItem: item,
                lastPosition: const Duration(seconds: 51),
                lastDuration: const Duration(minutes: 3),
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    expect(find.text('00:51'), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);
    expect(find.text('00:51 / 00:00'), findsNothing);
  });

  testWidgets('loaded source keeps saved duration during one second jitter', (
    tester,
  ) async {
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        position: Duration(seconds: 55),
        duration: Duration(minutes: 3, seconds: 1),
      ),
    );
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'A',
      raw: const <String, Object?>{'id': 'A'},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _SeededPlayerController(
              PlayerControllerState(
                queue: <PlaybackItem>[item],
                currentItem: item,
                lastPosition: const Duration(seconds: 54),
                lastDuration: const Duration(minutes: 3),
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    expect(find.text('00:55'), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);
    expect(find.text('00:55 / 03:01'), findsNothing);
  });

  testWidgets(
    'loaded source bridges rounded plugin and shorter probed duration',
    (tester) async {
      final audio = _FakeAudioPlayerService(
        const PlayerSnapshot(
          currentSource: MediaSource(url: 'https://example.com/a.mp3'),
          position: Duration(seconds: 55),
          duration: Duration(minutes: 2, seconds: 58),
        ),
      );
      final item = PlaybackItem.plugin(
        platform: 'Test',
        musicId: 'A',
        title: 'A',
        duration: const Duration(minutes: 3),
        raw: const <String, Object?>{'id': 'A'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            playerControllerProvider.overrideWith(
              () => _SeededPlayerController(
                PlayerControllerState(
                  queue: <PlaybackItem>[item],
                  currentItem: item,
                  lastPosition: const Duration(seconds: 54),
                  lastDuration: const Duration(minutes: 3),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: PlayerBar())),
        ),
      );
      await tester.pump();

      expect(find.text('00:55'), findsOneWidget);
      expect(find.text('02:59'), findsOneWidget);
      expect(find.text('00:55 / 02:58'), findsNothing);
      expect(find.text('00:55 / 03:00'), findsNothing);
    },
  );

  testWidgets('plugin item duration wins over polluted saved duration', (
    tester,
  ) async {
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        position: Duration(seconds: 55),
        duration: Duration(minutes: 3, seconds: 1),
      ),
    );
    final item = PlaybackItem.plugin(
      platform: 'Test',
      musicId: 'A',
      title: 'A',
      duration: const Duration(minutes: 3),
      raw: const <String, Object?>{'id': 'A'},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _SeededPlayerController(
              PlayerControllerState(
                queue: <PlaybackItem>[item],
                currentItem: item,
                lastPosition: const Duration(seconds: 54),
                lastDuration: const Duration(minutes: 3, seconds: 1),
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    expect(find.text('00:55'), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);
    expect(find.text('00:55 / 03:01'), findsNothing);
  });

  testWidgets('the mobile play control has a progress ring and swipe skips', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        position: Duration(seconds: 45),
      ),
    );
    final items = <PlaybackItem>[
      for (var i = 0; i < 3; i += 1)
        PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$i',
          title: 'Track $i',
          raw: <String, Object?>{'id': '$i'},
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _CountingPlayerController(
              PlayerControllerState(queue: items, currentItem: items.first),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    final playControl = find.byKey(const Key('mobile-player-progress-play'));
    expect(playControl, findsOneWidget);
    final playControlSize = tester.getSize(playControl);
    expect(playControlSize.width, lessThanOrEqualTo(36));
    final ring = tester.widget<CircularProgressIndicator>(
      find.descendant(
        of: playControl,
        matching: find.byType(CircularProgressIndicator),
      ),
    );
    expect(ring.value, closeTo(0.25, 0.01));
    expect(ring.strokeWidth, lessThanOrEqualTo(2));
    final playIconButton = find.descendant(
      of: playControl,
      matching: find.widgetWithIcon(IconButton, Icons.play_arrow),
    );
    expect(tester.widget<IconButton>(playIconButton).iconSize, 18);

    final container = ProviderScope.containerOf(tester.element(playControl));
    final controller =
        container.read(playerControllerProvider.notifier)
            as _CountingPlayerController;
    final swipe = find.byKey(const Key('mobile-player-swipe'));
    await tester.drag(swipe, const Offset(-120, 0));
    await tester.pump();
    expect(controller.nextCount, 1);
    await tester.drag(swipe, const Offset(120, 0));
    await tester.pump();
    expect(controller.previousCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile swipe previews adjacent tracks and can be pulled back', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
        duration: Duration(minutes: 3),
        position: Duration(seconds: 45),
      ),
    );
    final items = <PlaybackItem>[
      for (var i = 0; i < 3; i += 1)
        PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$i',
          title: 'Track $i',
          raw: <String, Object?>{'id': '$i'},
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _CountingPlayerController(
              PlayerControllerState(queue: items, currentItem: items[1]),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    final swipe = find.byKey(const Key('mobile-player-swipe'));
    final swipeRect = tester.getRect(swipe);
    final gesture = await tester.createGesture(kind: PointerDeviceKind.touch);
    await gesture.down(tester.getCenter(swipe));
    await tester.pump();
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();

    final current = find.byKey(const Key('mobile-player-track-current'));
    final next = find.byKey(const Key('mobile-player-track-next'));
    final previous = find.byKey(const Key('mobile-player-track-previous'));
    expect(current, findsOneWidget);
    expect(next, findsOneWidget);
    expect(previous, findsOneWidget);
    expect(
      find.descendant(of: next, matching: find.text('Track 2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: previous, matching: find.text('Track 0')),
      findsOneWidget,
    );
    final currentRect = tester.getRect(current);
    final nextRect = tester.getRect(next);
    final previousRect = tester.getRect(previous);
    expect(nextRect.left - currentRect.right, greaterThanOrEqualTo(16));
    expect(currentRect.left - previousRect.right, greaterThanOrEqualTo(16));
    expect(currentRect.right, greaterThan(swipeRect.left));
    expect(nextRect.left, lessThan(swipeRect.right));

    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    final controller =
        ProviderScope.containerOf(
              tester.element(swipe),
            ).read(playerControllerProvider.notifier)
            as _CountingPlayerController;
    expect(controller.nextCount, 0);
    expect(controller.previousCount, 0);
    expect(find.byKey(const Key('mobile-player-track-next')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile swipe keeps the current track centred at drag start', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
      ),
    );
    final items = <PlaybackItem>[
      for (var i = 0; i < 3; i += 1)
        PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$i',
          title: 'Track $i',
          raw: <String, Object?>{'id': '$i'},
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _CountingPlayerController(
              PlayerControllerState(queue: items, currentItem: items[1]),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    final swipe = find.byKey(const Key('mobile-player-swipe'));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.touch);
    await gesture.down(tester.getCenter(swipe));
    await tester.pump();
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();

    final current = find.byKey(const Key('mobile-player-track-current'));
    final previous = find.byKey(const Key('mobile-player-track-previous'));
    final next = find.byKey(const Key('mobile-player-track-next'));
    expect(
      find.descendant(of: current, matching: find.text('Track 1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: previous, matching: find.text('Track 0')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: next, matching: find.text('Track 2')),
      findsOneWidget,
    );
    final currentRect = tester.getRect(current);
    final previousRect = tester.getRect(previous);
    final nextRect = tester.getRect(next);
    expect(
      currentRect.left,
      greaterThan(previousRect.right),
      reason: 'the previous card must be outside the visible identity slot',
    );
    expect(
      nextRect.left,
      greaterThan(currentRect.right),
      reason: 'the next card must be outside the visible identity slot',
    );
    final swipeRect = tester.getRect(swipe);
    expect(currentRect.left, lessThan(swipeRect.left + 40));
    expect(currentRect.right, lessThanOrEqualTo(swipeRect.right));

    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile swipe preview matches the committed skip direction', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
      ),
    );
    final items = <PlaybackItem>[
      for (var i = 0; i < 3; i += 1)
        PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$i',
          title: 'Track $i',
          raw: <String, Object?>{'id': '$i'},
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _CountingPlayerController(
              PlayerControllerState(queue: items, currentItem: items[1]),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();
    final swipe = find.byKey(const Key('mobile-player-swipe'));
    final controller =
        ProviderScope.containerOf(
              tester.element(swipe),
            ).read(playerControllerProvider.notifier)
            as _CountingPlayerController;

    await tester.drag(swipe, const Offset(-120, 0));
    await tester.pump();
    expect(controller.nextItems, <String>['Track 2']);
    expect(controller.previousItems, isEmpty);
    expect(
      find.descendant(of: swipe, matching: find.text('Track 1')),
      findsOneWidget,
    );

    await tester.drag(swipe, const Offset(120, 0));
    await tester.pump();
    expect(controller.previousItems, <String>['Track 0']);
    expect(controller.nextItems, <String>['Track 2']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile swipe shows the real next target outside sequence mode', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
      ),
    );
    final items = <PlaybackItem>[
      for (var i = 0; i < 3; i += 1)
        PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$i',
          title: 'Track $i',
          raw: <String, Object?>{'id': '$i'},
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _CountingPlayerController(
              PlayerControllerState(
                queue: items,
                currentItem: items[2],
                playbackMode: PlaybackMode.allLoop,
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();
    final swipe = find.byKey(const Key('mobile-player-swipe'));
    final controller =
        ProviderScope.containerOf(
              tester.element(swipe),
            ).read(playerControllerProvider.notifier)
            as _CountingPlayerController;

    final gesture = await tester.createGesture(kind: PointerDeviceKind.touch);
    await gesture.down(tester.getCenter(swipe));
    await tester.pump();
    await gesture.moveBy(
      const Offset(-40, 0),
      timeStamp: const Duration(milliseconds: 16),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(
      const Offset(-40, 0),
      timeStamp: const Duration(milliseconds: 32),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      find.descendant(
        of: find.byKey(const Key('mobile-player-track-next')),
        matching: find.text('Track 0'),
      ),
      findsOneWidget,
      reason: 'all-loop wraps from Track 2 back to Track 0',
    );
    await gesture.up(timeStamp: const Duration(milliseconds: 48));
    await tester.pump();
    expect(controller.nextItems, <String>['Track 0']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile swipe keeps fast flings and Directionality', (
    tester,
  ) async {
    _setViewport(tester, const Size(400, 800));
    final audio = _FakeAudioPlayerService(
      const PlayerSnapshot(
        currentSource: MediaSource(url: 'https://example.com/a.mp3'),
      ),
    );
    final items = <PlaybackItem>[
      for (var i = 0; i < 3; i += 1)
        PlaybackItem.plugin(
          platform: 'Test',
          musicId: '$i',
          title: 'Track $i',
          raw: <String, Object?>{'id': '$i'},
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          playerControllerProvider.overrideWith(
            () => _CountingPlayerController(
              PlayerControllerState(queue: items, currentItem: items[1]),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlayerBar())),
      ),
    );
    await tester.pump();

    final controller =
        ProviderScope.containerOf(
              tester.element(find.byType(PlayerBar)),
            ).read(playerControllerProvider.notifier)
            as _CountingPlayerController;
    final swipe = find.byKey(const Key('mobile-player-swipe'));
    await tester.drag(swipe, const Offset(-120, 0));
    await tester.pump();
    expect(controller.nextCount, 1);
    expect(controller.nextItems, <String>['Track 2']);
    await tester.drag(swipe, const Offset(120, 0));
    await tester.pump();
    expect(controller.previousCount, 1);
    expect(controller.previousItems, <String>['Track 0']);
    expect(tester.takeException(), isNull);
  });
}

class _CountingPlayerController extends PlayerController {
  _CountingPlayerController(this._state);

  final PlayerControllerState _state;
  int nextCount = 0;
  int previousCount = 0;
  final List<String> nextItems = <String>[];
  final List<String> previousItems = <String>[];

  @override
  Future<PlayerControllerState> build() async => _state;

  @override
  Future<void> playNext() async {
    nextCount += 1;
  }

  @override
  Future<void> playPrevious() async {
    previousCount += 1;
  }

  @override
  Future<void> playNextItem(PlaybackItem item) async {
    nextCount += 1;
    nextItems.add(item.title);
  }

  @override
  Future<void> playPreviousItem(PlaybackItem item) async {
    previousCount += 1;
    previousItems.add(item.title);
  }
}

class _SeededPlayerController extends PlayerController {
  _SeededPlayerController(this._state);

  final PlayerControllerState _state;

  @override
  Future<PlayerControllerState> build() async => _state;
}

/// Pins the widget test viewport to [size].
///
/// Flutter defaults to 800x600, which silently sits below the design spec's
/// 960dp "desktop controls" threshold (§5.1) and hides the very sliders these
/// tests assert on.
void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

class _FakeAudioPlayerService implements AudioPlayerService {
  _FakeAudioPlayerService([this._snapshot = const PlayerSnapshot()]);

  final _controller = StreamController<PlayerSnapshot>.broadcast();
  PlayerSnapshot _snapshot;
  int resumeCount = 0;

  @override
  PlayerSnapshot get snapshot => _snapshot;

  @override
  Stream<PlayerSnapshot> get snapshots async* {
    yield _snapshot;
    yield* _controller.stream;
  }

  void emit(PlayerSnapshot snapshot) {
    _snapshot = snapshot;
    _controller.add(snapshot);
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
  Future<Result<void>> resume() async {
    resumeCount += 1;
    return const Ok(null);
  }

  @override
  Future<Result<void>> seek(Duration position) async => const Ok(null);

  @override
  Future<Result<void>> setVolume(double volume) async => const Ok(null);

  @override
  Future<Result<void>> stop() async => const Ok(null);

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}
