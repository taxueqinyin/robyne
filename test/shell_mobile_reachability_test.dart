import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robyne/app/router.dart';
import 'package:robyne/core/theme/application/theme_providers.dart';
import 'package:robyne/core/theme/domain/theme_strings.dart';
import 'package:robyne/features/discover/application/discover_controller.dart';
import 'package:robyne/features/search/domain/music_item.dart';
import 'package:robyne/features/discover/domain/online_collection.dart';
import 'package:robyne/features/discover/presentation/discover_page.dart';
import 'package:robyne/features/mobile/presentation/mobile_pages.dart';
import 'package:robyne/features/player/application/player_providers.dart';
import 'package:robyne/features/player/domain/playback_item.dart';
import 'package:robyne/features/player/presentation/queue_page.dart';
import 'package:robyne/features/playlists/application/playlist_providers.dart';
import 'package:robyne/features/playlists/presentation/playlists_page.dart';
import 'package:robyne/features/playlists/domain/music_playlist.dart';
import 'package:robyne/features/plugin/domain/plugin_definition.dart';
import 'package:robyne/features/plugin/presentation/plugin_page.dart';
import 'package:robyne/features/settings/presentation/settings_page.dart';

import 'support/xuan_fixture.dart';

/// The phone has exactly two roots, with every other destination reachable
/// from the home shortcuts or the tools on 我的.
void main() {
  testWidgets('the tablet moves the same two tabs to the left', (tester) async {
    tester.view.physicalSize =
        const Size(760, 760) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Object>[
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
          playlistControllerProvider.overrideWith(_SeededPlaylists.new),
        ].cast(),
        child: const MaterialApp(home: RobyneShell()),
      ),
    );
    await _pump(tester);

    final nav = find.byKey(const Key('shell-nav-left'));
    expect(find.byType(MobilePages), findsOneWidget);
    expect(nav, findsOneWidget);
    expect(find.byKey(const Key('shell-nav-bottom')), findsNothing);
    expect(find.descendant(of: nav, matching: find.text('首页')), findsOneWidget);
    expect(find.descendant(of: nav, matching: find.text('我的')), findsOneWidget);
    expect(
      find.descendant(of: nav, matching: find.byType(InkWell)),
      findsNWidgets(2),
    );

    // The tablet form reuses the phone home, not the legacy desktop page.
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('我喜欢'), findsOneWidget);
    expect(find.text('全部歌单'), findsNothing);
    expect(find.byKey(const Key('topbar-search-submit')), findsNothing);
    expect(find.byKey(const Key('shell-nav-more')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone bar has exactly two tabs and no overflow', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);

    final nav = find.byKey(const Key('shell-nav-bottom'));
    expect(nav, findsOneWidget);
    expect(find.descendant(of: nav, matching: find.text('首页')), findsOneWidget);
    expect(find.descendant(of: nav, matching: find.text('我的')), findsOneWidget);
    expect(
      find.descendant(of: nav, matching: find.byType(InkWell)),
      findsNWidgets(2),
    );
    expect(find.byKey(const Key('shell-nav-more')), findsNothing);
  });

  testWidgets('the home shows the redesigned header and four shortcuts', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);

    expect(find.byType(MobileHomePage), findsOneWidget);
    expect(find.text('推荐'), findsOneWidget);
    expect(find.byKey(const Key('mobile-home-logo')), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    // The old shortcut row is gone, including its non-functional 听歌识曲
    // affordance: the new field has no suffix button.
    expect(
      find.descendant(
        of: find.byType(TextField),
        matching: find.byType(IconButton),
      ),
      findsNothing,
    );
    for (final key in <String>[
      'mobile-shortcut-recommended-playlists',
      'mobile-shortcut-rankings',
      'mobile-shortcut-history',
      'mobile-shortcut-local-music',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: key);
    }
    expect(find.text('推荐歌单'), findsOneWidget);
    expect(find.text('榜单'), findsWidgets);
    expect(find.text('播放历史'), findsOneWidget);
    expect(find.text('本地音乐'), findsOneWidget);
    expect(find.text('自建歌单'), findsOneWidget);
    expect(find.text('收藏歌单'), findsOneWidget);
    expect(find.text('你的私荐歌单'), findsNothing);
    expect(find.text('猜你想听'), findsNothing);
    expect(find.text('每日30首'), findsNothing);
    expect(find.text('分类歌单'), findsNothing);
    expect(find.text('领福利'), findsNothing);
  });

  testWidgets('the home shortcuts open plugin shelves and history', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);

    await tester.tap(
      find.byKey(const Key('mobile-shortcut-recommended-playlists')),
    );
    await _pump(tester);
    expect(find.byType(MobileDiscoverBrowser), findsOneWidget);
    expect(
      find.byKey(const Key('mobile-discover-section-recommended')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('mobile-discover-section-rankings')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('mobile-discover-back')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-shortcut-history')));
    await _pump(tester);
    expect(find.byType(MobileHistoryPage), findsOneWidget);
    expect(find.byType(QueuePage), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('播放队列'), findsNothing);
    expect(find.text('播放历史'), findsOneWidget);
  });

  testWidgets('the mine tab keeps tools reachable without playlist groups', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('shell-nav-bottom')),
        matching: find.text('我的'),
      ),
    );
    await _pump(tester);
    expect(find.byType(MobileMinePage), findsOneWidget);
    expect(find.byType(MobileHomePage, skipOffstage: false), findsOneWidget);
    expect(find.byType(MobileHomePage), findsNothing);
    expect(find.byKey(const Key('mobile-tool-plugins')), findsOneWidget);
    expect(find.byKey(const Key('mobile-tool-settings')), findsOneWidget);
    expect(find.text('自建歌单'), findsNothing);
    expect(find.text('收藏歌单'), findsNothing);
    expect(find.byKey(const Key('mobile-playlist-owned-shelf')), findsNothing);
    expect(
      find.byKey(const Key('mobile-playlist-collected-shelf')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('mobile-tool-plugins')));
    await _pump(tester);
    expect(find.byType(PluginPage), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    expect(container.read(selectedTabProvider), RobyneTab.plugins);

    await tester.tap(find.byKey(const Key('mobile-subpage-back')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-tool-settings')));
    await _pump(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(container.read(selectedTabProvider), RobyneTab.settings);
  });

  testWidgets('the desktop discover tab is still the catalogue page', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(1280, 900) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Object>[
          baseThemePackageProvider.overrideWithValue(xuanFixture()),
        ].cast(),
        child: const MaterialApp(home: RobyneShell()),
      ),
    );
    await _pump(tester);

    expect(find.byType(DiscoverPage), findsOneWidget);
    expect(find.text('排行榜'), findsOneWidget);
    expect(find.text('热门歌单'), findsOneWidget);
    final strings = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    ).read(activeThemeStringsProvider);
    expect(
      find.byTooltip(strings.resolve(ThemeStringKey.discoverMore)),
      findsNothing,
    );
  });

  testWidgets('the queue toggle opens a titleless queue drawer on a phone', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );

    await tester.tap(find.byKey(const Key('player-queue-toggle')));
    await _pump(tester);

    expect(find.byType(QueuePage), findsOneWidget);
    expect(container.read(queuePanelVisibleProvider), isTrue);
    expect(find.text('播放队列'), findsNothing);
    expect(find.text('当前播放'), findsOneWidget);
    expect(find.text('历史记录'), findsOneWidget);
    expect(find.byKey(const Key('queue-mode-button')), findsOneWidget);
    expect(find.byKey(const Key('clear-list-button')), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mine tab opens the playlists overview', (tester) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);

    final entry = find.byKey(const Key('mobile-tool-my-playlists'));
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.text('我的歌单')),
      findsOneWidget,
    );
    await tester.tap(entry);
    await _pump(tester);

    expect(container.read(mobileNavigationProvider).page, MobilePage.playlist);
    expect(container.read(selectedPlaylistIdProvider), overviewPlaylistId);
    expect(find.byType(PlaylistsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a playlist detail returns to the playlist overview', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-tool-my-playlists')));
    await _pump(tester);
    await tester.tap(find.text('自建歌单示例0'));
    await _pump(tester);

    expect(container.read(mobileNavigationProvider).page, MobilePage.playlist);
    expect(container.read(selectedPlaylistIdProvider), 'playlist:owned-0');

    await tester.tap(find.byKey(const Key('mobile-subpage-back')));
    await _pump(tester);

    expect(container.read(mobileNavigationProvider).page, MobilePage.playlist);
    expect(container.read(selectedPlaylistIdProvider), overviewPlaylistId);
    expect(find.text('自建歌单示例0'), findsOneWidget);
    expect(find.byKey(const Key('playlists-new-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a collections playlist detail returns to the collections overview',
    (tester) async {
      await _pumpPhoneShell(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(RobyneShell)),
      );
      final nav = find.byKey(const Key('shell-nav-bottom'));
      await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
      await _pump(tester);
      await tester.tap(find.byKey(const Key('mobile-tool-my-playlists')));
      await _pump(tester);
      await tester.tap(find.text('收藏歌单'));
      await _pump(tester);
      await tester.tap(find.text('收藏歌单示例1'));
      await _pump(tester);

      expect(container.read(selectedPlaylistIdProvider), 'collection:saved-1');

      await tester.tap(find.byKey(const Key('mobile-subpage-back')));
      await _pump(tester);
      expect(
        container.read(mobileNavigationProvider).page,
        MobilePage.playlist,
      );
      expect(
        container.read(selectedPlaylistIdProvider),
        overviewCollectionsPlaylistId,
      );
      expect(find.text('收藏歌单示例1'), findsOneWidget);
      expect(
        find.byKey(const Key('playlists-tab-collections')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('mobile-subpage-back')));
      await _pump(tester);
      expect(container.read(mobileNavigationProvider).page, MobilePage.mine);
      expect(find.byType(MobileMinePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a home playlist detail returns to the home root', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('mobile-playlist-playlist:owned-0')),
      warnIfMissed: false,
    );
    await _pump(tester);
    // The first column begins with 我喜欢; use its real cover card if the
    // seeded id is not visible in the first horizontal viewport.
    if (container.read(mobileNavigationProvider).page != MobilePage.playlist) {
      await tester.tap(find.byKey(const Key('mobile-playlist-favorites')));
      await _pump(tester);
    }
    expect(container.read(mobileNavigationProvider).page, MobilePage.playlist);
    expect(container.read(mobileNavigationProvider).root, MobilePage.home);

    await tester.tap(find.byKey(const Key('mobile-subpage-back')));
    await _pump(tester);
    expect(container.read(mobileNavigationProvider).page, MobilePage.home);
    expect(find.byType(MobileHomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all other mobile sub-pages return one level to their root', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));

    for (final key in <String>[
      'mobile-tool-liked',
      'mobile-tool-history',
      'mobile-tool-local-music',
      'mobile-tool-downloads',
      'mobile-tool-plugins',
      'mobile-tool-settings',
    ]) {
      await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
      await _pump(tester);
      await tester.tap(find.byKey(Key(key)));
      await _pump(tester);
      expect(container.read(mobileNavigationProvider).isRoot, isFalse);
      expect(
        container.read(mobileNavigationProvider).root,
        MobilePage.mine,
        reason: '$key must stay under the mine root',
      );
      await tester.tap(find.byKey(const Key('mobile-subpage-back')));
      await _pump(tester);
      expect(
        container.read(mobileNavigationProvider).page,
        MobilePage.mine,
        reason: '$key must return to 我的',
      );
      expect(find.byType(MobileMinePage), findsOneWidget);
    }

    await tester.tap(find.descendant(of: nav, matching: find.text('首页')));
    await _pump(tester);
    for (final key in <String>[
      'mobile-shortcut-recommended-playlists',
      'mobile-shortcut-rankings',
      'mobile-shortcut-history',
      'mobile-shortcut-local-music',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await _pump(tester);
      final expected = key.contains('recommended')
          ? MobilePage.recommendedPlaylists
          : key.contains('rankings')
          ? MobilePage.rankings
          : key.contains('history')
          ? MobilePage.history
          : MobilePage.localMusic;
      expect(container.read(mobileNavigationProvider).page, expected);
      final back =
          expected == MobilePage.recommendedPlaylists ||
              expected == MobilePage.rankings
          ? const Key('mobile-discover-back')
          : const Key('mobile-subpage-back');
      await tester.tap(find.byKey(back));
      await _pump(tester);
      expect(container.read(mobileNavigationProvider).page, MobilePage.home);
      expect(find.byType(MobileHomePage), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('mine history and local music return to the mine root', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);

    for (final key in <String>[
      'mobile-tool-history',
      'mobile-tool-local-music',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await _pump(tester);
      expect(
        container.read(mobileNavigationProvider).root,
        MobilePage.mine,
        reason: '$key must stay under the mine root',
      );
      await tester.tap(find.byKey(const Key('mobile-subpage-back')));
      await _pump(tester);
      expect(
        container.read(mobileNavigationProvider).page,
        MobilePage.mine,
        reason: '$key must return to 我的',
      );
      expect(find.byType(MobileMinePage), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a discover detail returns to its browser before home', (
    tester,
  ) async {
    await _pumpPhoneShell(
      tester,
      overrides: <Object>[
        discoverControllerProvider.overrideWith(_SeededDiscover.new),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    await tester.tap(
      find.byKey(const Key('mobile-shortcut-recommended-playlists')),
    );
    await _pump(tester);
    await tester.tap(find.text('推荐歌单示例'));
    await _pump(tester);
    expect(
      container.read(mobileNavigationProvider).page,
      MobilePage.discoverDetail,
    );
    expect(find.byType(DiscoverPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await _pump(tester);
    expect(
      container.read(mobileNavigationProvider).page,
      MobilePage.recommendedPlaylists,
    );
    expect(find.byType(MobileDiscoverBrowser), findsOneWidget);

    await tester.tap(find.byKey(const Key('mobile-discover-back')));
    await _pump(tester);
    expect(container.read(mobileNavigationProvider).page, MobilePage.home);
    expect(find.byType(MobileHomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system back returns one mobile level instead of leaving', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-tool-my-playlists')));
    await _pump(tester);
    await tester.tap(find.text('自建歌单示例0'));
    await _pump(tester);

    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    await navigator.maybePop();
    await _pump(tester);
    expect(container.read(mobileNavigationProvider).page, MobilePage.playlist);
    expect(container.read(selectedPlaylistIdProvider), overviewPlaylistId);
    expect(find.byType(RobyneShell), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bottom tabs reset a stale sub-page return stack', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-tool-my-playlists')));
    await _pump(tester);
    await tester.tap(find.descendant(of: nav, matching: find.text('首页')));
    await _pump(tester);
    expect(container.read(mobileNavigationProvider).page, MobilePage.home);
    expect(container.read(mobileNavigationProvider).isRoot, isTrue);
    expect(container.read(mobileNavigationProvider).stack, isEmpty);

    await tester.tap(
      find.byKey(const Key('mobile-shortcut-recommended-playlists')),
    );
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-discover-back')));
    await _pump(tester);
    expect(container.read(mobileNavigationProvider).page, MobilePage.home);
    expect(find.byType(MobileHomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mobile playlist overview has creation and both tabs', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('mobile-tool-my-playlists')));
    await _pump(tester);

    expect(find.byKey(const Key('playlists-new-button')), findsOneWidget);
    expect(find.byKey(const Key('playlists-tab-owned')), findsOneWidget);
    expect(find.byKey(const Key('playlists-tab-collections')), findsOneWidget);

    await tester.tap(find.text('收藏歌单'));
    await _pump(tester);
    expect(
      container.read(selectedPlaylistIdProvider),
      overviewCollectionsPlaylistId,
    );
    expect(find.text('收藏歌单示例1'), findsOneWidget);
    expect(find.text('自建歌单示例0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the mine tab opens liked songs directly', (tester) async {
    await _pumpPhoneShell(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RobyneShell)),
    );
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);

    final entry = find.byKey(const Key('mobile-tool-liked'));
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.text('我喜欢')),
      findsOneWidget,
    );
    await tester.tap(entry);
    await _pump(tester);

    expect(container.read(mobileNavigationProvider).page, MobilePage.playlist);
    expect(container.read(selectedPlaylistIdProvider), isNull);
    expect(find.byType(PlaylistsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning home preserves both playlist scroll positions', (
    tester,
  ) async {
    await _pumpPhoneShell(tester);
    final homeList = find.byKey(
      const PageStorageKey<String>('mobile-home'),
      skipOffstage: false,
    );
    final ownedShelf = find.byKey(
      const Key('mobile-playlist-owned-shelf'),
      skipOffstage: false,
    );
    final collectedShelf = find.byKey(
      const Key('mobile-playlist-collected-shelf'),
      skipOffstage: false,
    );
    final ownedController = tester.widget<ListView>(ownedShelf).controller!;
    final collectedController = tester
        .widget<ListView>(collectedShelf)
        .controller!;
    final homeScrollable = find
        .descendant(
          of: homeList,
          matching: find.byType(Scrollable),
          skipOffstage: false,
        )
        .first;
    final homeController = tester
        .state<ScrollableState>(homeScrollable)
        .position;

    ownedController.jumpTo(60);
    collectedController.jumpTo(45);
    homeController.jumpTo(180);
    await tester.pump();
    expect(ownedController.offset, 60);
    expect(collectedController.offset, 45);
    expect(homeController.pixels, greaterThan(0));
    final nav = find.byKey(const Key('shell-nav-bottom'));
    await tester.tap(find.descendant(of: nav, matching: find.text('我的')));
    await _pump(tester);
    expect(find.byType(MobileHomePage, skipOffstage: false), findsOneWidget);
    expect(find.byType(MobileMinePage, skipOffstage: false), findsOneWidget);

    await tester.tap(find.descendant(of: nav, matching: find.text('首页')));
    await _pump(tester);
    expect(find.byType(MobileHomePage), findsOneWidget);
    expect(find.byType(MobileMinePage), findsNothing);
    expect(find.byType(MobileHomePage, skipOffstage: false), findsOneWidget);
    expect(find.byType(MobileMinePage, skipOffstage: false), findsOneWidget);
    expect(
      find.byKey(const ValueKey<RobyneTab>(RobyneTab.discover)),
      findsNothing,
      reason: 'the desktop tab transition must not wrap mobile roots',
    );

    final returnedOwned = tester.widget<ListView>(ownedShelf).controller!;
    final returnedCollected = tester
        .widget<ListView>(collectedShelf)
        .controller!;
    expect(
      identical(returnedOwned, ownedController),
      isTrue,
      reason: 'the owned shelf must keep its scroll controller',
    );
    expect(
      identical(returnedCollected, collectedController),
      isTrue,
      reason: 'the collected shelf must keep its scroll controller',
    );
    expect(
      returnedOwned.offset,
      60,
      reason: 'the owned shelf must not scroll back in from the left',
    );
    expect(
      returnedCollected.offset,
      45,
      reason: 'the collected shelf must not scroll back in from the left',
    );
    expect(
      tester.state<ScrollableState>(homeScrollable).position,
      same(homeController),
      reason: 'the home page must keep its vertical scroll position',
    );
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pump(WidgetTester tester) async {
  // Explicit pumps, not `pumpAndSettle`: the shell owns a repeating animation.
  // A short sequence lets async playlist data settle so the home and mine
  // shelves are both mounted before their reachability assertions run.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpPhoneShell(
  WidgetTester tester, {
  List<Object> overrides = const <Object>[],
}) async {
  tester.view.physicalSize =
      const Size(400, 800) * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Object>[
        baseThemePackageProvider.overrideWithValue(xuanFixture()),
        playlistControllerProvider.overrideWith(_SeededPlaylists.new),
        ...overrides,
      ].cast(),
      child: const MaterialApp(home: RobyneShell()),
    ),
  );
  await _pump(tester);
}

class _SeededDiscover extends DiscoverController {
  @override
  DiscoverState build() => DiscoverState(
    pluginSignature: discoverPluginSignature(const <PluginDefinition>[]),
    hotPlaylistItems: const <OnlineCollectionItem>[
      OnlineCollectionItem(
        id: 'mobile-recommended-1',
        pluginId: 'fixture-plugin-0',
        platform: 'Fixture',
        kind: OnlineCollectionKind.musicSheet,
        title: '推荐歌单示例',
        raw: <String, Object?>{'id': 'mobile-recommended-1'},
      ),
    ],
  );

  @override
  Future<void> syncPlugins(List<PluginDefinition> plugins) async {}

  @override
  Future<void> openCollection(OnlineCollectionItem collection) {
    state = state.copyWith(
      selectedCollection: collection,
      detail: OnlineCollectionDetail(
        collection: collection,
        items: const <MusicItem>[],
        page: 1,
        isEnd: true,
      ),
    );
    return Future<void>.value();
  }
}

class _SeededPlaylists extends PlaylistController {
  @override
  Future<List<MusicPlaylist>> build() async => <MusicPlaylist>[
    const MusicPlaylist(
      id: 'favorites',
      name: '我喜欢',
      isFavorites: true,
      items: <PlaybackItem>[],
    ),
    ...List<MusicPlaylist>.generate(
      30,
      (index) => MusicPlaylist(
        id: index.isEven ? 'playlist:owned-$index' : 'collection:saved-$index',
        name: index.isEven ? '自建歌单示例$index' : '收藏歌单示例$index',
        isFavorites: false,
        items: const <PlaybackItem>[],
      ),
      growable: false,
    ),
  ];
}
