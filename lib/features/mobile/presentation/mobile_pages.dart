import 'dart:ui' as ui;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/navigation.dart';
import '../../../core/debug/ime_trace.dart';
import '../../../core/layout/window_size_class.dart' show RobyneLayoutForm;
import '../../../core/theme/application/theme_providers.dart';
import '../../../core/theme/domain/theme_strings.dart';
import '../../../core/theme/domain/theme_tokens.dart';
import '../../../core/theme/infrastructure/token_resolver.dart';
import '../../../shared/widgets/horizontal_wheel_scroll.dart';
import '../../../shared/widgets/search_field_with_history.dart';
import '../../discover/application/discover_controller.dart';
import '../../discover/domain/online_collection.dart';
import '../../discover/presentation/discover_page.dart';
import '../../downloads/presentation/downloads_page.dart';
import '../../library/presentation/library_page.dart';
import '../../player/presentation/artwork_view.dart';
import '../../player/presentation/queue_page.dart';
import '../../playlists/application/playlist_providers.dart';
import '../../playlists/domain/music_playlist.dart';
import '../../playlists/presentation/playlists_page.dart';
import '../../plugin/application/plugin_controller.dart';
import '../../plugin/domain/plugin_definition.dart';
import '../../plugin/presentation/plugin_page.dart';
import '../../search/application/search_controller.dart' as search_state;
import '../../search/presentation/search_page.dart';
import '../../settings/presentation/settings_page.dart';

/// The bundled project mark. It is a global app asset, not a skin-relative
/// file, so it is rendered directly rather than through the skin resolver.
const String _projectLogoAsset = 'assets/branding/robyne_logo_source.png';

/// The mobile shell's destinations.
///
/// Only [home] and [mine] are persistent bottom tabs. Everything else is a
/// sub-page of one of those roots, with an explicit back affordance.
enum MobilePage {
  home,
  mine,
  recommendedPlaylists,
  rankings,
  discoverDetail,
  history,
  localMusic,
  search,
  playlist,
  downloads,
  plugins,
  settings,
}

/// Maps the legacy shell destination to its two-tab mobile equivalent.
///
/// Keeping [selectedTabProvider] in sync preserves navigation history and lets
/// existing shortcuts and tests still describe the page on screen.
MobilePage mobilePageForTab(RobyneTab tab) => switch (tab) {
  RobyneTab.playlists => MobilePage.mine,
  RobyneTab.search => MobilePage.search,
  RobyneTab.library => MobilePage.localMusic,
  RobyneTab.queue => MobilePage.history,
  RobyneTab.downloads => MobilePage.downloads,
  RobyneTab.plugins => MobilePage.plugins,
  RobyneTab.settings => MobilePage.settings,
  RobyneTab.discover || RobyneTab.nowPlaying => MobilePage.home,
};

/// The shell destination each mobile sub-page belongs to.
const Map<MobilePage, RobyneTab> mobilePageTabs = <MobilePage, RobyneTab>{
  MobilePage.home: RobyneTab.discover,
  MobilePage.mine: RobyneTab.playlists,
  MobilePage.recommendedPlaylists: RobyneTab.discover,
  MobilePage.rankings: RobyneTab.discover,
  MobilePage.discoverDetail: RobyneTab.discover,
  MobilePage.history: RobyneTab.queue,
  MobilePage.localMusic: RobyneTab.library,
  MobilePage.search: RobyneTab.search,
  MobilePage.playlist: RobyneTab.playlists,
  MobilePage.downloads: RobyneTab.downloads,
  MobilePage.plugins: RobyneTab.plugins,
  MobilePage.settings: RobyneTab.settings,
};

/// One level of mobile navigation.
///
/// Besides the page, an entry remembers the selected playlist content when a
/// playlist overview opens a detail. A `null` [playlistId] is meaningful: it
/// is the liked-songs view, so the [hasPlaylistId] flag distinguishes it from
/// an entry with no playlist context at all.
class MobilePageEntry {
  const MobilePageEntry({
    required this.page,
    this.hasPlaylistId = false,
    this.playlistId,
  });

  final MobilePage page;
  final bool hasPlaylistId;
  final String? playlistId;
}

const Object _unset = Object();

class MobileNavigationState {
  const MobileNavigationState({
    this.root = MobilePage.home,
    this.page = MobilePage.home,
    this.hasPlaylistId = false,
    this.playlistId,
    this.stack = const <MobilePageEntry>[],
  });

  final MobilePage root;
  final MobilePage page;
  final bool hasPlaylistId;
  final String? playlistId;

  /// Entries underneath the current page, oldest first.
  final List<MobilePageEntry> stack;

  bool get isRoot => page == root;

  MobileNavigationState copyWith({
    MobilePage? root,
    MobilePage? page,
    bool? hasPlaylistId,
    Object? playlistId = _unset,
    List<MobilePageEntry>? stack,
  }) {
    return MobileNavigationState(
      root: root ?? this.root,
      page: page ?? this.page,
      hasPlaylistId: hasPlaylistId ?? this.hasPlaylistId,
      playlistId: identical(playlistId, _unset)
          ? this.playlistId
          : playlistId as String?,
      stack: stack ?? this.stack,
    );
  }
}

final mobileNavigationProvider =
    NotifierProvider<MobileNavigationNotifier, MobileNavigationState>(
      MobileNavigationNotifier.new,
    );

class MobileNavigationNotifier extends Notifier<MobileNavigationState> {
  @override
  MobileNavigationState build() {
    // External navigation (shortcuts, desktop-style tests, tray actions) still
    // writes the shell's selected tab. Reflect those changes in the mobile
    // composition instead of leaving it stranded on its previous root.
    ref.listen<RobyneTab>(selectedTabProvider, (previous, next) {
      if (next == _lastSyncedTab || (previous != null && previous == next)) {
        return;
      }
      final page = mobilePageForTab(next);
      // External navigation starts a fresh path, so no stale sub-page can be
      // revived by the visible back button.
      state = MobileNavigationState(root: _rootFor(page), page: page);
    });
    // Playlist cards and section tabs still own `selectedPlaylistIdProvider`.
    // Watch their transitions here: a section opening a detail is one level,
    // while switching between sections only rewrites the current level.
    ref.listen<String?>(selectedPlaylistIdProvider, _recordPlaylistSelection);
    return const MobileNavigationState();
  }

  RobyneTab? _lastSyncedTab;
  bool _restoringPlaylist = false;

  void selectRoot(MobilePage root) {
    if (root != MobilePage.home && root != MobilePage.mine) {
      throw ArgumentError.value(root, 'root', 'not a mobile tab root');
    }
    final tab = mobilePageTabs[root]!;
    if (state.root == root && state.isRoot && _lastSyncedTab == tab) {
      return;
    }
    // A bottom tab is a root switch, not a back step: discard the other
    // root's return stack instead of resurrecting it on the next back tap.
    state = MobileNavigationState(root: root, page: root);
    _syncShellTab(root);
  }

  void open(MobilePage page, {Object? playlistId = _unset}) {
    final current = state;
    // A sub-page opened from 首页 or 我的 belongs to that visible root. Fixed
    // page-to-tab mappings are only for external `selectedTabProvider` jumps,
    // where no originating root is available.
    final root = current.root;
    final previous = MobilePageEntry(
      page: current.page,
      hasPlaylistId: current.hasPlaylistId,
      playlistId: current.playlistId,
    );
    final nextPlaylistId = identical(playlistId, _unset)
        ? current.playlistId
        : playlistId as String?;
    final nextHasPlaylistId = identical(playlistId, _unset)
        ? current.hasPlaylistId
        : true;
    state = MobileNavigationState(
      root: root,
      page: page,
      hasPlaylistId: nextHasPlaylistId,
      playlistId: nextPlaylistId,
      stack: <MobilePageEntry>[...current.stack, previous],
    );
    if (nextHasPlaylistId && nextPlaylistId != current.playlistId) {
      _restorePlaylistSelection(nextPlaylistId);
    }
    _syncShellTab(page);
  }

  void back() {
    final current = state;
    if (current.stack.isEmpty) {
      state = MobileNavigationState(root: current.root, page: current.root);
      _syncShellTab(current.root);
      return;
    }
    final previous = current.stack.last;
    state = MobileNavigationState(
      root: current.root,
      page: previous.page,
      hasPlaylistId: previous.hasPlaylistId,
      playlistId: previous.playlistId,
      stack: current.stack.sublist(0, current.stack.length - 1),
    );
    if (previous.hasPlaylistId) {
      _restorePlaylistSelection(previous.playlistId);
    }
    _syncShellTab(previous.page);
  }

  void _recordPlaylistSelection(String? previous, String? next) {
    if (_restoringPlaylist || previous == next) {
      return;
    }
    final current = state;
    if (current.page != MobilePage.playlist) {
      return;
    }
    final wasSection = _isPlaylistSection(previous);
    final isSection = _isPlaylistSection(next);
    if (wasSection && !isSection) {
      final entry = MobilePageEntry(
        page: current.page,
        hasPlaylistId: true,
        playlistId: previous,
      );
      state = current.copyWith(
        hasPlaylistId: true,
        playlistId: next,
        stack: <MobilePageEntry>[...current.stack, entry],
      );
    } else {
      state = current.copyWith(
        hasPlaylistId: current.hasPlaylistId || !isSection,
        playlistId: next,
      );
    }
  }

  void _restorePlaylistSelection(String? selected) {
    _restoringPlaylist = true;
    try {
      final notifier = ref.read(selectedPlaylistIdProvider.notifier);
      if (selected == null) {
        notifier.showLiked();
      } else if (selected == overviewPlaylistId) {
        notifier.showOverview();
      } else if (selected == overviewCollectionsPlaylistId) {
        notifier.showCollections();
      } else {
        notifier.select(selected);
      }
    } finally {
      _restoringPlaylist = false;
    }
  }

  bool _isPlaylistSection(String? selected) =>
      selected == overviewPlaylistId ||
      selected == overviewCollectionsPlaylistId;

  /// Fixed page-to-tab mapping for an external shell-tab jump. In-app
  /// `open()` calls keep the visible root they came from; both roots can open
  /// history, local music and playlists.
  MobilePage _rootFor(MobilePage page) {
    if (page == MobilePage.mine ||
        page == MobilePage.downloads ||
        page == MobilePage.plugins ||
        page == MobilePage.settings) {
      return MobilePage.mine;
    }
    return MobilePage.home;
  }

  void _syncShellTab(MobilePage page) {
    final tab = mobilePageTabs[page] ?? RobyneTab.discover;
    if (page == MobilePage.home && tab == RobyneTab.discover) {
      ref.read(discoverControllerProvider.notifier).closeDetail();
    }
    _lastSyncedTab = tab;
    ref.read(selectedTabProvider.notifier).select(tab);
  }
}

/// Owns the shared two-tab mobile composition.
///
/// The shell mounts this only for [RobyneLayoutForm.phonePortrait] and
/// [RobyneLayoutForm.tablet]. Placement of the two tabs is the shell's only
/// difference between those forms; every page below is identical.
class MobilePages extends ConsumerWidget {
  const MobilePages({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final navigation = ref.watch(mobileNavigationProvider);
    final colors = RobyneTheme.of(context).tokens.color;
    // Persistent roots stay mounted so their vertical page offsets and the two
    // horizontal shelves' controllers survive a 首页 → 我的 → 首页 round trip.
    // An offstage root is laid out but neither painted nor hit-tested.
    final roots = <Widget>[
      _MobileRoot(
        active: navigation.root == MobilePage.home,
        child: const MobileHomePage(),
      ),
      _MobileRoot(
        active: navigation.root == MobilePage.mine,
        child: const MobileMinePage(),
      ),
    ];
    final rootStack = Stack(fit: StackFit.expand, children: roots);
    final isRoot =
        navigation.page == MobilePage.home ||
        navigation.page == MobilePage.mine;
    final subPage = switch (navigation.page) {
      MobilePage.home || MobilePage.mine => const SizedBox.shrink(),
      MobilePage.recommendedPlaylists => const MobileDiscoverBrowser(
        section: MobileDiscoverSection.recommendedPlaylists,
      ),
      MobilePage.rankings => const MobileDiscoverBrowser(
        section: MobileDiscoverSection.rankings,
      ),
      MobilePage.discoverDetail => const MobileDiscoverDetail(),
      MobilePage.history => const MobileHistoryPage(),
      MobilePage.localMusic => _MobileSubPage(
        labelKey: ThemeStringKey.mobileLocalMusic,
        child: const LibraryPage(),
      ),
      MobilePage.search => _MobileSubPage(
        labelKey: ThemeStringKey.searchPageTitle,
        child: const SearchPage(),
      ),
      MobilePage.playlist => _MobileSubPage(
        labelKey: ThemeStringKey.mobileMyPlaylists,
        child: const PlaylistsPage(),
      ),
      MobilePage.downloads => _MobileSubPage(
        labelKey: ThemeStringKey.navDownloads,
        child: const DownloadsPage(),
      ),
      MobilePage.plugins => _MobileSubPage(
        labelKey: ThemeStringKey.navPlugins,
        child: const PluginPage(),
      ),
      MobilePage.settings => _MobileSubPage(
        labelKey: ThemeStringKey.navSettings,
        child: const SettingsPage(),
      ),
    };
    return ColoredBox(
      color: colors.backgroundBase,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Offstage(offstage: !isRoot, child: rootStack),
          Offstage(offstage: isRoot, child: subPage),
        ],
      ),
    );
  }
}

/// Keeps one two-tab root alive while the other root is on screen.
class _MobileRoot extends StatelessWidget {
  const _MobileRoot({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !active,
      child: TickerMode(enabled: active, child: child),
    );
  }
}

/// A standard sub-page frame: one back affordance and the real page below it.
class _MobileSubPage extends ConsumerWidget {
  const _MobileSubPage({required this.labelKey, required this.child});

  final ThemeStringKey labelKey;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 44,
            child: Row(
              children: <Widget>[
                IconButton(
                  key: const Key('mobile-subpage-back'),
                  tooltip: strings.resolve(ThemeStringKey.playerBack),
                  icon: const Icon(Icons.arrow_back),
                  color: colors.textSecondary,
                  onPressed: () =>
                      ref.read(mobileNavigationProvider.notifier).back(),
                ),
                Expanded(
                  child: Text(
                    strings.resolve(labelKey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// The phone's first tab: title, one search field, four shortcuts and a cover
/// shelf of the user's playlists.
class MobileHomePage extends ConsumerStatefulWidget {
  const MobileHomePage({super.key});

  @override
  ConsumerState<MobileHomePage> createState() => _MobileHomePageState();
}

class _MobileHomePageState extends ConsumerState<MobileHomePage> {
  late final TextEditingController _keyword;
  late final FocusNode _keywordFocus;

  @override
  void initState() {
    super.initState();
    _keyword = TextEditingController(
      text:
          ref.read(search_state.searchControllerProvider).value?.keyword ?? '',
    );
    _keywordFocus = FocusNode();
    attachImeTextControllerTrace(_keyword, 'mobile-home.keyword');
    // The search results page owns another field. The controller's state is
    // the single source of truth, so a search started there is reflected here.
    ref.listenManual(search_state.searchControllerProvider, (_, next) {
      final keyword = next.value?.keyword;
      if (keyword == null ||
          keyword == _keyword.text ||
          !mounted ||
          _keywordFocus.hasFocus) {
        return;
      }
      _keyword.text = keyword;
      _keyword.selection = TextSelection.collapsed(offset: keyword.length);
    });
  }

  @override
  void dispose() {
    _keywordFocus.dispose();
    _keyword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    // The badge being replaced was a 34dp square; the project logo keeps that
    // exact footprint from the skin's content metrics.
    final logoSize = ref.watch(activeThemeContentMetricsProvider).logoSize;
    final playlistsValue = ref.watch(playlistControllerProvider);
    final playlists = playlistsValue.value ?? const <MusicPlaylist>[];
    final plugins = ref.watch(orderedEnabledPluginsProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        key: const PageStorageKey<String>('mobile-home'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                strings.resolve(ThemeStringKey.mobileHomeTitle),
                style: TextStyle(
                  fontSize: tokens.typography.resolvedPageTitleSize + 4,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.brandBase,
                  borderRadius: BorderRadius.circular(tokens.radius.full),
                ),
              ),
              const Spacer(),
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radius.sm),
                child: SizedBox(
                  key: const Key('mobile-home-logo'),
                  width: logoSize,
                  height: logoSize,
                  child: Image.asset(
                    _projectLogoAsset,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: colors.brandBase,
                      child: Icon(
                        Icons.graphic_eq,
                        size: logoSize * 0.55,
                        color: colors.onBrand,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 44,
            child: SearchFieldWithHistory(
              controller: _keyword,
              focusNode: _keywordFocus,
              onSubmit: (keyword) => _search(plugins, keyword),
              fillColor: colors.textPrimary.withValues(alpha: 0.055),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              // No trailing action: the old 听歌识曲 affordance had no
              // implementation and must not be presented as a control.
              prefix: Padding(
                padding: const EdgeInsets.only(left: 2, right: 6),
                child: Icon(Icons.search, size: 20, color: colors.textMuted),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              for (final action in _MobileShortcut.values) ...<Widget>[
                if (action != _MobileShortcut.values.first)
                  const SizedBox(width: 8),
                Expanded(
                  child: _MobileShortcutTile(
                    key: Key(action.keyName),
                    shortcut: action,
                    label: strings.resolve(action.labelKey),
                    onTap: () => ref
                        .read(mobileNavigationProvider.notifier)
                        .open(action.page),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 28),
          _MobilePlaylistGroups(
            playlistsValue: playlistsValue,
            playlists: playlists,
          ),
        ],
      ),
    );
  }

  void _search(List<PluginDefinition> plugins, String keyword) {
    ref.read(mobileNavigationProvider.notifier).open(MobilePage.search);
    final controller = ref.read(search_state.searchControllerProvider.notifier);
    controller.updateKeyword(keyword);
    unawaited(controller.search(plugins));
  }
}

/// The phone's second tab: the same playlist shelf and the app's tools.
class MobileMinePage extends ConsumerWidget {
  const MobileMinePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    return SafeArea(
      bottom: false,
      child: ListView(
        key: const PageStorageKey<String>('mobile-mine'),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        children: <Widget>[
          Text(
            strings.resolve(ThemeStringKey.tabMine),
            style: TextStyle(
              fontSize: tokens.typography.resolvedPageTitleSize + 4,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 24),
          for (final tool in _MobileTool.values)
            _MobileToolRow(
              key: Key(tool.keyName),
              tool: tool,
              label: strings.resolve(tool.labelKey),
              onTap: () {
                final playlistId = switch (tool) {
                  _MobileTool.liked => null,
                  _MobileTool.myPlaylists => overviewPlaylistId,
                  _ => _unset,
                };
                ref
                    .read(mobileNavigationProvider.notifier)
                    .open(tool.page, playlistId: playlistId);
              },
            ),
        ],
      ),
    );
  }
}

enum _MobilePlaylistGroup { owned, collected }

class _MobilePlaylistGroups extends ConsumerWidget {
  const _MobilePlaylistGroups({
    required this.playlistsValue,
    required this.playlists,
  });

  final AsyncValue<List<MusicPlaylist>> playlistsValue;
  final List<MusicPlaylist> playlists;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    if (playlistsValue.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (playlistsValue.hasError) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          playlistsValue.error.toString(),
          style: TextStyle(fontSize: 12, color: colors.danger),
        ),
      );
    }
    // 我喜欢 is a permanent fixture of the owned shelf: its repository row
    // always leads the snapshot, and the UI pins it independently of updates.
    // It never belongs to the collected shelf.
    final owned = <MusicPlaylist>[
      for (final playlist in playlists)
        if (playlist.isFavorites) playlist,
      for (final playlist in playlists)
        if (!playlist.isFavorites && !isCollectionPlaylistId(playlist.id))
          playlist,
    ];
    final collected = playlists
        .where(
          (playlist) =>
              !playlist.isFavorites && isCollectionPlaylistId(playlist.id),
        )
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _MobilePlaylistGroupSection(
          group: _MobilePlaylistGroup.owned,
          label: strings.resolve(ThemeStringKey.playlistsOwnedTab),
          playlists: owned,
        ),
        const SizedBox(height: 24),
        _MobilePlaylistGroupSection(
          group: _MobilePlaylistGroup.collected,
          label: strings.resolve(ThemeStringKey.playlistsCollectionsTab),
          playlists: collected,
        ),
      ],
    );
  }
}

class _MobilePlaylistGroupSection extends ConsumerWidget {
  const _MobilePlaylistGroupSection({
    required this.group,
    required this.label,
    required this.playlists,
  });

  final _MobilePlaylistGroup group;
  final String label;
  final List<MusicPlaylist> playlists;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    final groupName = switch (group) {
      _MobilePlaylistGroup.owned => 'owned',
      _MobilePlaylistGroup.collected => 'collected',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 3,
              height: 18,
              decoration: BoxDecoration(
                color: colors.accentBase,
                borderRadius: BorderRadius.circular(tokens.radius.full),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: tokens.typography.resolvedSectionTitleSize + 2,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (playlists.isEmpty)
          Text(
            strings.resolve(ThemeStringKey.navPlaylistsEmpty),
            style: TextStyle(
              fontSize: tokens.typography.resolvedListSecondarySize,
              color: colors.textMuted,
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth =
                  (constraints.maxWidth - tokens.spacing.md * 2) / 3.0;
              final coverWidth = cardWidth.clamp(112.0, 156.0).toDouble();
              const rowCount = 2;
              final columnCount = (playlists.length / rowCount).ceil();
              final cardHeight = coverWidth + 52;
              final gridHeight =
                  cardHeight * rowCount + tokens.spacing.sm * (rowCount - 1);
              return SizedBox(
                height: gridHeight,
                child: HorizontalWheelScroll(
                  translateVerticalWheel: false,
                  builder: (context, scrollController) => ListView.separated(
                    key: Key('mobile-playlist-$groupName-shelf'),
                    controller: scrollController,
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.only(right: tokens.spacing.lg),
                    itemCount: columnCount,
                    separatorBuilder: (context, index) =>
                        SizedBox(width: tokens.spacing.md),
                    itemBuilder: (context, columnIndex) {
                      final start = columnIndex * rowCount;
                      final column = playlists
                          .skip(start)
                          .take(rowCount)
                          .toList(growable: false);
                      return SizedBox(
                        width: coverWidth,
                        child: Column(
                          children: <Widget>[
                            for (final playlist in column) ...<Widget>[
                              Expanded(
                                child: _MobilePlaylistCoverCard(
                                  key: ValueKey<String>(
                                    'mobile-playlist-${playlist.id}',
                                  ),
                                  playlist: playlist,
                                  onTap: () => _openPlaylist(ref, playlist),
                                ),
                              ),
                              if (playlist != column.last)
                                SizedBox(height: tokens.spacing.sm),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

void _openPlaylist(WidgetRef ref, MusicPlaylist playlist) {
  ref
      .read(mobileNavigationProvider.notifier)
      .open(
        MobilePage.playlist,
        playlistId: playlist.isFavorites ? null : playlist.id,
      );
}

enum _MobileShortcut {
  recommendedPlaylists(
    'mobile-shortcut-recommended-playlists',
    ThemeStringKey.mobileRecommendedPlaylists,
    Icons.queue_music_outlined,
    MobilePage.recommendedPlaylists,
  ),
  rankings(
    'mobile-shortcut-rankings',
    ThemeStringKey.mobileRankings,
    Icons.leaderboard_outlined,
    MobilePage.rankings,
  ),
  history(
    'mobile-shortcut-history',
    ThemeStringKey.mobileHistory,
    Icons.history,
    MobilePage.history,
  ),
  localMusic(
    'mobile-shortcut-local-music',
    ThemeStringKey.mobileLocalMusic,
    Icons.library_music_outlined,
    MobilePage.localMusic,
  );

  const _MobileShortcut(this.keyName, this.labelKey, this.icon, this.page);

  final String keyName;
  final ThemeStringKey labelKey;
  final IconData icon;
  final MobilePage page;
}

class _MobileShortcutTile extends StatelessWidget {
  const _MobileShortcutTile({
    super.key,
    required this.shortcut,
    required this.label,
    required this.onTap,
  });

  final _MobileShortcut shortcut;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.brandBase.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(tokens.radius.md),
              ),
              child: Icon(shortcut.icon, size: 24, color: colors.brandBase),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobilePlaylistCoverCard extends ConsumerWidget {
  const _MobilePlaylistCoverCard({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final MusicPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    final countLabel = strings
        .resolve(ThemeStringKey.playlistsTrackCount)
        .replaceAll('{count}', '${playlist.items.length}');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radius.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: _CoverArt(
                playlist: playlist,
                countLabel: countLabel,
                tokens: tokens,
                colors: colors,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            key: ValueKey<String>('mobile-playlist-name-${playlist.id}'),
            playlist.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: tokens.typography.resolvedSectionTitleSize,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverArt extends StatelessWidget {
  const _CoverArt({
    required this.playlist,
    required this.countLabel,
    required this.tokens,
    required this.colors,
  });

  final MusicPlaylist playlist;
  final String countLabel;
  final ThemeTokens tokens;
  final ThemeColors colors;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radius.md),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          playlist.resolvedCoverUrl == null
              ? ColoredBox(
                  color: colors.surfaceBase,
                  child: Icon(
                    Icons.queue_music,
                    size: 32,
                    color: colors.textMuted,
                  ),
                )
              : ArtworkView(
                  artworkUrl: playlist.resolvedCoverUrl,
                  expand: true,
                ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              heightFactor: 1,
              child: _MobilePlaylistBadge(
                key: ValueKey<String>('mobile-playlist-count-${playlist.id}'),
                label: countLabel,
                colors: colors,
                tokens: tokens,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobilePlaylistBadge extends StatelessWidget {
  const _MobilePlaylistBadge({
    super.key,
    required this.label,
    required this.colors,
    required this.tokens,
  });

  final String label;
  final ThemeColors colors;
  final ThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.only(
      topRight: Radius.circular(tokens.radius.full),
      bottomRight: Radius.circular(tokens.radius.full),
    );
    return Padding(
      padding: EdgeInsets.all(tokens.spacing.sm * 0.75),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: tokens.effects.blur * 0.25,
            sigmaY: tokens.effects.blur * 0.25,
            tileMode: TileMode.decal,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(5, 3, 7, 3),
            decoration: BoxDecoration(
              color: colors.backgroundBase.withValues(
                alpha: tokens.effects.glassOpacity * 0.3,
              ),
              borderRadius: radius,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.play_arrow_rounded,
                  size: 12,
                  color: colors.textPrimary,
                ),
                const SizedBox(width: 2),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: tokens.typography.resolvedLabelSize,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _MobileTool {
  liked(
    'mobile-tool-liked',
    ThemeStringKey.playlistsLikedTitle,
    Icons.favorite_border,
    MobilePage.playlist,
  ),
  myPlaylists(
    'mobile-tool-my-playlists',
    ThemeStringKey.mobileMyPlaylists,
    Icons.queue_music_outlined,
    MobilePage.playlist,
  ),
  history(
    'mobile-tool-history',
    ThemeStringKey.mobileHistory,
    Icons.history,
    MobilePage.history,
  ),
  localMusic(
    'mobile-tool-local-music',
    ThemeStringKey.mobileLocalMusic,
    Icons.library_music_outlined,
    MobilePage.localMusic,
  ),
  downloads(
    'mobile-tool-downloads',
    ThemeStringKey.navDownloads,
    Icons.download_outlined,
    MobilePage.downloads,
  ),
  plugins(
    'mobile-tool-plugins',
    ThemeStringKey.navPlugins,
    Icons.extension_outlined,
    MobilePage.plugins,
  ),
  settings(
    'mobile-tool-settings',
    ThemeStringKey.navSettings,
    Icons.settings_outlined,
    MobilePage.settings,
  );

  const _MobileTool(this.keyName, this.labelKey, this.icon, this.page);

  final String keyName;
  final ThemeStringKey labelKey;
  final IconData icon;
  final MobilePage page;
}

class _MobileToolRow extends StatelessWidget {
  const _MobileToolRow({
    super.key,
    required this.tool,
    required this.label,
    required this.onTap,
  });

  final _MobileTool tool;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens.radius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: <Widget>[
              Icon(tool.icon, size: 21, color: colors.textSecondary),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, color: colors.textPrimary),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: colors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// The playback-history shortcut is a pure history surface: no queue tabs,
/// playback-mode picker, or clear-list controls are brought along.
class MobileHistoryPage extends StatelessWidget {
  const MobileHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _MobileSubPage(
      labelKey: ThemeStringKey.mobileHistory,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: PlaybackHistoryList(showClear: false),
      ),
    );
  }
}

enum MobileDiscoverSection { recommendedPlaylists, rankings }

/// The two online shelves from the home shortcuts.
///
/// The section pills choose 推荐歌单 / 榜单; the horizontal source strip is the
/// set of tabs for every enabled plugin. Both read the same discovery state
/// already used by the desktop catalogue.
class MobileDiscoverBrowser extends ConsumerStatefulWidget {
  const MobileDiscoverBrowser({super.key, required this.section});

  final MobileDiscoverSection section;

  @override
  ConsumerState<MobileDiscoverBrowser> createState() =>
      _MobileDiscoverBrowserState();
}

class _MobileDiscoverBrowserState extends ConsumerState<MobileDiscoverBrowser> {
  late MobileDiscoverSection _section;

  @override
  void initState() {
    super.initState();
    _section = widget.section;
  }

  @override
  void didUpdateWidget(covariant MobileDiscoverBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) {
      _section = widget.section;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    final plugins = ref.watch(orderedEnabledPluginsProvider);
    final state = ref.watch(discoverControllerProvider);
    final controller = ref.read(discoverControllerProvider.notifier);
    final signature = discoverPluginSignature(plugins);
    if (state.pluginSignature != signature) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(controller.syncPlugins(plugins));
      });
    }
    final recommended = _section == MobileDiscoverSection.recommendedPlaylists;
    final items = recommended
        ? state.hotPlaylistItems
        : state.topListGroups
              .expand((group) => group.items)
              .toList(growable: false);
    final loading = recommended
        ? state.isLoadingHotPlaylists && items.isEmpty
        : state.isLoadingTopLists && items.isEmpty;
    final Object? error = recommended
        ? state.hotPlaylistsError
        : state.topListsError;
    final heading = recommended
        ? strings.resolve(ThemeStringKey.mobileRecommendedPlaylists)
        : strings.resolve(ThemeStringKey.mobileRankings);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  key: const Key('mobile-discover-back'),
                  tooltip: strings.resolve(ThemeStringKey.playerBack),
                  icon: const Icon(Icons.arrow_back),
                  color: colors.textSecondary,
                  onPressed: () =>
                      ref.read(mobileNavigationProvider.notifier).back(),
                ),
                Expanded(
                  child: Text(
                    heading,
                    style: TextStyle(
                      fontSize: tokens.typography.resolvedSectionTitleSize,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('mobile-discover-refresh'),
                  tooltip: strings.resolve(ThemeStringKey.discoverRefresh),
                  icon: const Icon(Icons.refresh),
                  color: colors.textSecondary,
                  onPressed: () => unawaited(
                    recommended
                        ? controller.reloadHotPlaylists()
                        : controller.reloadRankings(),
                  ),
                ),
              ],
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: _MobileDiscoverSectionPill(
                    key: const Key('mobile-discover-section-recommended'),
                    label: strings.resolve(
                      ThemeStringKey.mobileRecommendedPlaylists,
                    ),
                    selected: recommended,
                    onTap: () => setState(
                      () =>
                          _section = MobileDiscoverSection.recommendedPlaylists,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MobileDiscoverSectionPill(
                    key: const Key('mobile-discover-section-rankings'),
                    label: strings.resolve(ThemeStringKey.mobileRankings),
                    selected: !recommended,
                    onTap: () => setState(
                      () => _section = MobileDiscoverSection.rankings,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (plugins.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  strings.resolve(ThemeStringKey.discoverEnablePlugin),
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              )
            else
              SizedBox(
                height: 36,
                child: HorizontalWheelScroll(
                  builder: (context, scrollController) => ListView.separated(
                    controller: scrollController,
                    scrollDirection: Axis.horizontal,
                    itemCount: plugins.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final plugin = plugins[index];
                      final selected = plugin.id == state.selectedPluginId;
                      return _MobilePluginTab(
                        key: Key('mobile-discover-plugin-${plugin.id}'),
                        label: plugin.platform,
                        selected: selected,
                        onTap: () =>
                            unawaited(controller.selectPlugin(plugin.id)),
                      );
                    },
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null && items.isEmpty
                  ? _MobileDiscoverError(
                      error: error.toString(),
                      onRetry: () => unawaited(
                        recommended
                            ? controller.reloadHotPlaylists()
                            : controller.reloadRankings(),
                      ),
                    )
                  : items.isEmpty
                  ? Center(
                      child: Text(
                        recommended
                            ? strings.resolve(
                                ThemeStringKey.discoverEmptyPlaylists,
                              )
                            : strings.resolve(
                                ThemeStringKey.discoverEmptyRankings,
                              ),
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    )
                  : GridView.builder(
                      padding: EdgeInsets.zero,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.72,
                          ),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _MobileCollectionCard(
                          key: ValueKey<String>(
                            'mobile-collection-${item.uniqueKey}',
                          ),
                          item: item,
                          onTap: () {
                            unawaited(controller.openCollection(item));
                            ref
                                .read(mobileNavigationProvider.notifier)
                                .open(MobilePage.discoverDetail);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileDiscoverSectionPill extends StatelessWidget {
  const _MobileDiscoverSectionPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final comp = tokens.components.navBar;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radius.full),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? comp.selectedIndicatorFill : colors.surfaceBase,
          borderRadius: BorderRadius.circular(tokens.radius.full),
          border: Border.all(
            color: selected ? comp.selectedIndicator : colors.borderDefault,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? comp.selectedItem : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MobilePluginTab extends StatelessWidget {
  const _MobilePluginTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final comp = tokens.components.navBar;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radius.full),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? comp.selectedIndicatorFill : colors.surfaceBase,
          borderRadius: BorderRadius.circular(tokens.radius.full),
          border: Border.all(
            color: selected ? comp.selectedIndicator : colors.borderDefault,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? comp.selectedItem : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MobileDiscoverError extends ConsumerWidget {
  const _MobileDiscoverError({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = RobyneTheme.of(context).tokens.color;
    final strings = ref.watch(activeThemeStringsProvider);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(error, style: TextStyle(fontSize: 12, color: colors.danger)),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: onRetry,
            child: Text(strings.resolve(ThemeStringKey.discoverRetry)),
          ),
        ],
      ),
    );
  }
}

class _MobileCollectionCard extends StatelessWidget {
  const _MobileCollectionCard({
    super.key,
    required this.item,
    required this.onTap,
  });

  final OnlineCollectionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radius.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radius.md),
              child: SizedBox.expand(
                child: item.artworkUrl == null
                    ? ColoredBox(
                        color: colors.surfaceBase,
                        child: Icon(Icons.queue_music, color: colors.textMuted),
                      )
                    : ArtworkView(artworkUrl: item.artworkUrl),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class MobileDiscoverDetail extends ConsumerWidget {
  const MobileDiscoverDetail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DiscoverPage(
      onBack: () {
        ref.read(discoverControllerProvider.notifier).closeDetail();
        ref.read(mobileNavigationProvider.notifier).back();
      },
    );
  }
}
