import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robyne/app/router.dart';
import 'package:robyne/core/theme/application/theme_providers.dart';
import 'package:robyne/features/mobile/presentation/mobile_pages.dart';
import 'package:robyne/features/player/domain/playback_item.dart';
import 'package:robyne/features/player/application/player_providers.dart';
import 'package:robyne/features/player/presentation/queue_page.dart';
import 'package:robyne/features/playlists/application/playlist_providers.dart';
import 'package:robyne/features/playlists/domain/music_playlist.dart';
import 'package:robyne/features/search/application/search_history_controller.dart';
import 'package:robyne/features/search/domain/search_history_entry.dart';
import 'package:robyne/shared/widgets/horizontal_wheel_scroll.dart';
import 'package:robyne/shared/widgets/search_field_with_history.dart';

import 'support/xuan_fixture.dart';

/// Regressions for the second mobile pass: desktop-pointer support, exact
/// dropdown geometry, a pure history page and hover-safe render-box reads.
void main() {
  testWidgets('the search history dropdown right edge matches the field', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    final container = ProviderContainer(
      overrides: [
        searchHistoryControllerProvider.overrideWith(_SeededHistory.new),
      ],
    );
    addTearDown(container.dispose);
    final focus = FocusNode();
    final controller = TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 260,
                child: SearchFieldWithHistory(
                  controller: controller,
                  focusNode: focus,
                  onSubmit: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    focus.requestFocus();
    await tester.pumpAndSettle();

    final fieldBox = tester.renderObject<RenderBox>(
      find.byType(TextField).first,
    );
    final panelBox = tester.renderObject<RenderBox>(
      find.byKey(const Key('search-history-panel')).first,
    );
    final fieldRect = fieldBox.localToGlobal(Offset.zero) & fieldBox.size;
    final panelRect = panelBox.localToGlobal(Offset.zero) & panelBox.size;

    expect(panelRect.left, closeTo(fieldRect.left, 1));
    expect(panelRect.right, closeTo(fieldRect.right, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a mouse drag and a wheel both move the plugin strip', (
    tester,
  ) async {
    ScrollController? controller;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 40,
            child: HorizontalWheelScroll(
              builder: (context, scrollController) {
                controller = scrollController;
                return ListView.builder(
                  controller: scrollController,
                  scrollDirection: Axis.horizontal,
                  itemCount: 30,
                  itemBuilder: (context, index) =>
                      SizedBox(width: 120, child: Text('source-$index')),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final strip = controller!;
    expect(strip.offset, 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final start = const Offset(300, 20);
    await mouse.addPointer(location: start);
    await mouse.down(start);
    await mouse.moveTo(const Offset(180, 20));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    expect(strip.offset, greaterThan(0), reason: 'mouse drag');

    final dragged = strip.offset;
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(200, 20),
        scrollDelta: Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();
    expect(strip.offset, greaterThan(dragged), reason: 'plain wheel');
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile history has no queue, playback-mode or clear chrome', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Object>[
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
          playerControllerProvider.overrideWith(_SeededPlayerController.new),
        ].cast(),
        child: const MaterialApp(home: RobyneShell()),
      ),
    );
    await _pumpShell(tester);

    await tester.tap(find.byKey(const Key('mobile-shortcut-history')));
    await _pumpShell(tester);

    expect(find.byType(MobileHistoryPage), findsOneWidget);
    expect(find.byType(PlaybackHistoryList), findsOneWidget);
    expect(find.byType(QueuePage), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('播放队列'), findsNothing);
    expect(find.byKey(const Key('clear-history-button')), findsNothing);
    expect(find.byIcon(Icons.clear_all), findsNothing);
    expect(find.text('播放历史'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hovering during a dirty search-history layout is safe', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600) * 3;
    addTearDown(tester.view.resetPhysicalSize);
    final container = ProviderContainer(
      overrides: [
        searchHistoryControllerProvider.overrideWith(_SeededHistory.new),
      ],
    );
    addTearDown(container.dispose);
    final focus = FocusNode();
    final controller = TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: SearchFieldWithHistory(
                  controller: controller,
                  focusNode: focus,
                  onSubmit: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pumpAndSettle();

    // The field and root overlay are dirty while a real mouse moves across the
    // open panel. The outside-dismiss route must not call localToGlobal on a
    // box with pending layout: that produces a debugNeedsLayout red screen.
    final panel = find.byKey(const Key('search-history-panel')).first;
    final panelBox = tester.renderObject<RenderBox>(panel);
    panelBox.parent?.markNeedsLayout();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(panel));
    await tester.pump();
    await mouse.removePointer();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mobile playlists use cover-above-name cards and drag-only shelves',
    (tester) async {
      tester.view.physicalSize =
          const Size(400, 800) * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
      final container = ProviderContainer(
        overrides: [
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
          playlistControllerProvider.overrideWith(_SeededPlaylists.new),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: MobileHomePage())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('自建歌单'), findsOneWidget);
      expect(find.text('收藏歌单'), findsOneWidget);
      expect(find.text('你的私荐歌单'), findsNothing);
      final ownedShelf = find.byKey(const Key('mobile-playlist-owned-shelf'));
      final collectedShelf = find.byKey(
        const Key('mobile-playlist-collected-shelf'),
      );
      expect(ownedShelf, findsOneWidget);
      expect(collectedShelf, findsOneWidget);
      expect(
        tester.widget<ListView>(ownedShelf).scrollDirection,
        Axis.horizontal,
      );
      expect(
        tester.widget<ListView>(collectedShelf).scrollDirection,
        Axis.horizontal,
      );
      expect(find.byType(HorizontalWheelScroll), findsNWidgets(2));
      for (final shelf in <Finder>[ownedShelf, collectedShelf]) {
        final wrapper = find.ancestor(
          of: shelf,
          matching: find.byType(HorizontalWheelScroll),
        );
        expect(wrapper, findsOneWidget);
        expect(
          tester.widget<HorizontalWheelScroll>(wrapper).translateVerticalWheel,
          isFalse,
        );
      }
      final ownedList = tester.widget<ListView>(ownedShelf);
      expect(
        (ownedList.childrenDelegate as SliverChildBuilderDelegate).childCount,
        5,
        reason:
            'The pinned favorite and four owned playlists fill three columns.',
      );
      final name = find.byKey(
        const ValueKey<String>('mobile-playlist-name-playlist:owned'),
      );
      final card = find.byKey(
        const ValueKey<String>('mobile-playlist-playlist:owned'),
      );
      expect(name, findsOneWidget);
      expect(tester.getRect(name).top, greaterThan(tester.getRect(card).top));
      final cover = find.descendant(
        of: card,
        matching: find.byType(AspectRatio),
      );
      expect(cover, findsOneWidget);
      expect(
        tester.getRect(name).top,
        greaterThanOrEqualTo(tester.getRect(cover).bottom),
        reason: 'the playlist name belongs below the square cover',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('liked songs is pinned first in the owned playlist shelf', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Object>[
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
          playlistControllerProvider.overrideWith(_SeededPlaylists.new),
        ].cast(),
        child: const MaterialApp(home: Scaffold(body: MobileHomePage())),
      ),
    );
    await tester.pumpAndSettle();

    final ownedShelf = find.byKey(const Key('mobile-playlist-owned-shelf'));
    final ownedList = tester.widget<ListView>(ownedShelf);
    final delegate = ownedList.childrenDelegate as SliverChildBuilderDelegate;
    expect(
      delegate.childCount,
      5,
      reason: 'five owned cards plus the pinned favorite fill three columns',
    );
    final firstCard = find.byKey(
      const ValueKey<String>('mobile-playlist-favorites'),
    );
    expect(firstCard, findsOneWidget);
    expect(
      find.descendant(of: firstCard, matching: find.text('我喜欢')),
      findsOneWidget,
    );
    expect(
      find
          .ancestor(
            of: firstCard,
            matching: find.byKey(const Key('mobile-playlist-owned-shelf')),
          )
          .evaluate()
          .isNotEmpty,
      isTrue,
      reason: 'liked songs belongs to 自建歌单, not 收藏歌单',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('playlist count badges have a blurred, readable backdrop', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Object>[
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
          playlistControllerProvider.overrideWith(_SeededPlaylists.new),
        ].cast(),
        child: const MaterialApp(home: Scaffold(body: MobileHomePage())),
      ),
    );
    await tester.pumpAndSettle();

    final badge = find.byKey(
      const ValueKey<String>('mobile-playlist-count-playlist:owned'),
    );
    expect(badge, findsOneWidget);
    final blur = find.descendant(
      of: badge,
      matching: find.byType(BackdropFilter),
    );
    expect(blur, findsOneWidget);
    final blurRect = tester.getRect(blur);
    final foreground = find.descendant(
      of: blur,
      matching: find.byWidgetPredicate(
        (widget) => widget is Container && widget.padding != null,
      ),
    );
    expect(foreground, findsOneWidget);
    expect(
      blurRect,
      equals(tester.getRect(foreground)),
      reason:
          'the blur must cover exactly the original small badge, '
          'not a larger surrounding widget',
    );
    expect(blurRect.width, lessThan(100));
    expect(blurRect.height, lessThan(28));
    final decoratedBadge = tester.widget<Container>(foreground);
    expect(
      decoratedBadge.margin,
      isNull,
      reason: 'layout spacing must sit outside the blur',
    );
    final decoration = decoratedBadge.decoration! as BoxDecoration;
    expect(
      decoration.border,
      isNull,
      reason: 'the badge must not draw a second outlined visual style',
    );
    final badgeClips = find.descendant(
      of: badge,
      matching: find.byType(ClipRRect),
    );
    expect(
      badgeClips,
      findsOneWidget,
      reason: 'the small badge needs exactly one rounded shape',
    );
    expect(
      tester.widget<BackdropFilter>(blur).filter.toString(),
      contains('ImageFilter.blur'),
      reason: 'the count label must sit on a Gaussian-blurred backdrop',
    );
    expect(
      find.descendant(of: badge, matching: find.text('0 首')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mine tab no longer duplicates the home playlist groups', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    final container = ProviderContainer(
      overrides: [
        baseThemePackageProvider.overrideWithValue(xuanFixture()),
        playlistControllerProvider.overrideWith(_SeededPlaylists.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MobileMinePage())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('我的'), findsOneWidget);
    expect(find.byKey(const Key('mobile-tool-my-playlists')), findsOneWidget);
    expect(find.text('我的歌单'), findsOneWidget);
    expect(find.text('自建歌单'), findsNothing);
    expect(find.text('收藏歌单'), findsNothing);
    expect(find.byKey(const Key('mobile-playlist-owned-shelf')), findsNothing);
    expect(
      find.byKey(const Key('mobile-playlist-collected-shelf')),
      findsNothing,
    );
    expect(find.byType(HorizontalWheelScroll), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpShell(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

class _SeededHistory extends SearchHistoryController {
  @override
  Future<List<SearchHistoryEntry>> build() async => <SearchHistoryEntry>[
    SearchHistoryEntry(keyword: 'moonhalo', searchedAt: DateTime(2026, 1, 2)),
  ];
}

class _SeededPlaylists extends PlaylistController {
  @override
  Future<List<MusicPlaylist>> build() async => <MusicPlaylist>[
    const MusicPlaylist(
      id: 'playlist:owned',
      name: '自建歌单示例',
      isFavorites: false,
      items: <PlaybackItem>[],
    ),
    const MusicPlaylist(
      id: 'playlist:owned-2',
      name: '自建歌单示例二',
      isFavorites: false,
      items: <PlaybackItem>[],
    ),
    const MusicPlaylist(
      id: 'playlist:owned-3',
      name: '自建歌单示例三',
      isFavorites: false,
      items: <PlaybackItem>[],
    ),
    const MusicPlaylist(
      id: 'playlist:owned-4',
      name: '自建歌单示例四',
      isFavorites: false,
      items: <PlaybackItem>[],
    ),
    const MusicPlaylist(
      id: 'collection:saved',
      name: '收藏歌单示例',
      isFavorites: false,
      items: <PlaybackItem>[],
    ),
    const MusicPlaylist(
      id: 'favorites',
      name: '我喜欢',
      isFavorites: true,
      items: <PlaybackItem>[],
    ),
  ];
}

class _SeededPlayerController extends PlayerController {
  @override
  PlayerControllerState build() => const PlayerControllerState();
}
