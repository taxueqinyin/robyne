import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/theme/application/theme_providers.dart';
import '../../../core/theme/domain/theme_strings.dart';
import '../../../core/theme/domain/theme_tokens.dart';
import '../../../core/theme/infrastructure/token_resolver.dart';
import '../../../shared/widgets/song_actions_menu.dart';
import '../application/player_providers.dart';
import '../domain/playback_item.dart';
import 'artwork_view.dart';

class QueuePage extends ConsumerStatefulWidget {
  const QueuePage({super.key});

  @override
  ConsumerState<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends ConsumerState<QueuePage> {
  int _mobileTab = 0;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(activeThemeStringsProvider);
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final metrics = ref.watch(activeThemeContentMetricsProvider);
    final state =
        ref.watch(playerControllerProvider).value ??
        const PlayerControllerState();
    final layoutForm = RobyneLayoutForms.of(context);
    final splitPanes = layoutForm.isDesktop;
    final compactWidth = layoutForm.isMobile;
    final padding = metrics.gutterFor(compact: compactWidth);

    final queueList = _QueueList(state: state);
    final historyList = _HistoryList(state: state);
    final pane = splitPanes
        ? Row(
            children: <Widget>[
              Expanded(child: queueList),
              const VerticalDivider(width: 32),
              Expanded(child: historyList),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _MobileQueueTextTab(
                    key: const Key('queue-tab-current'),
                    label: strings.resolve(ThemeStringKey.queueTitle),
                    selected: _mobileTab == 0,
                    onTap: () => setState(() => _mobileTab = 0),
                  ),
                  const SizedBox(width: 20),
                  _MobileQueueTextTab(
                    key: const Key('queue-tab-history'),
                    label: strings.resolve(ThemeStringKey.queueTabHistory),
                    selected: _mobileTab == 1,
                    onTap: () => setState(() => _mobileTab = 1),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  SizedBox(
                    height: 36,
                    child: _mobileTab == 0
                        ? _QueueModeButton(
                            state: state,
                            strings: strings,
                            colors: colors,
                            tokens: tokens,
                          )
                        : null,
                  ),
                  const Spacer(),
                  _QueueClearButton(
                    key: const Key('clear-list-button'),
                    enabled: _mobileTab == 0
                        ? state.queue.isNotEmpty
                        : state.history.isNotEmpty,
                    tooltip: strings.resolve(
                      _mobileTab == 0
                          ? ThemeStringKey.queueClear
                          : ThemeStringKey.queueClearHistory,
                    ),
                    colors: colors,
                    history: _mobileTab == 1,
                  ),
                ],
              ),
              const Divider(height: 1),
              Expanded(child: _mobileTab == 0 ? queueList : historyList),
            ],
          );

    return Padding(
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!compactWidth)
            Text(
              strings.resolve(ThemeStringKey.queuePageTitle),
              style: TextStyle(
                fontSize: tokens.typography.resolvedPageTitleSize,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          if (!compactWidth) const SizedBox(height: 14),
          Expanded(child: pane),
        ],
      ),
    );
  }
}

class _MobileQueueTextTab extends StatelessWidget {
  const _MobileQueueTextTab({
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.all(Radius.circular(tokens.radius.sm)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: tokens.typography.resolvedSectionTitleSize,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? colors.textPrimary : colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _QueueModeButton extends ConsumerWidget {
  const _QueueModeButton({
    required this.state,
    required this.strings,
    required this.colors,
    required this.tokens,
  });

  final PlayerControllerState state;
  final ThemeStrings strings;
  final ThemeColors colors;
  final ThemeTokens tokens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modeName = queueModeLabel(strings, state.playbackMode);
    final label = strings
        .resolve(ThemeStringKey.queueModeCount)
        .replaceAll('{mode}', modeName)
        .replaceAll('{count}', '${state.queue.length}');
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: InkWell(
          key: const Key('queue-mode-button'),
          borderRadius: BorderRadius.all(Radius.circular(tokens.radius.sm)),
          onTap: () => ref
              .read(playerControllerProvider.notifier)
              .setPlaybackMode(_nextMode(state.playbackMode)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                _modeIcon(state.playbackMode),
                color: colors.textSecondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: tokens.typography.resolvedLabelSize,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _modeIcon(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => Icons.playlist_play,
    PlaybackMode.random => Icons.shuffle,
    PlaybackMode.allLoop => Icons.repeat,
    PlaybackMode.singleLoop => Icons.repeat_one,
  };

  static PlaybackMode _nextMode(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => PlaybackMode.random,
    PlaybackMode.random => PlaybackMode.allLoop,
    PlaybackMode.allLoop => PlaybackMode.singleLoop,
    PlaybackMode.singleLoop => PlaybackMode.sequence,
  };
}

class _QueueClearButton extends ConsumerWidget {
  const _QueueClearButton({
    super.key,
    required this.enabled,
    required this.tooltip,
    required this.colors,
    this.history = false,
  });

  final bool enabled;
  final String tooltip;
  final ThemeColors colors;
  final bool history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(Icons.delete_outline, color: colors.textSecondary),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      iconSize: 20,
      onPressed: enabled
          ? () {
              final notifier = ref.read(playerControllerProvider.notifier);
              if (history) {
                notifier.clearHistory();
              } else {
                notifier.clearQueue();
              }
            }
          : null,
    );
  }
}

/// Shared mode-name resolver for the mobile icon-only button's tooltip.
String queueModeLabel(ThemeStrings strings, PlaybackMode mode) =>
    strings.resolve(switch (mode) {
      PlaybackMode.sequence => ThemeStringKey.modeSequence,
      PlaybackMode.random => ThemeStringKey.modeRandom,
      PlaybackMode.allLoop => ThemeStringKey.modeAllLoop,
      PlaybackMode.singleLoop => ThemeStringKey.modeSingleLoop,
    });

class _QueueList extends ConsumerWidget {
  const _QueueList({required this.state});

  final PlayerControllerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    if (state.queue.isEmpty) {
      return Center(
        child: Text(
          strings.resolve(ThemeStringKey.queueEmpty),
          style: TextStyle(color: colors.textMuted),
        ),
      );
    }
    return ListView.separated(
      itemCount: state.queue.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = state.queue[index];
        final selected = item.id == state.currentItem?.id;
        return SongContextMenuRegion(
          item: item,
          inQueue: true,
          child: _QueueItemRow(
            item: item,
            active: selected,
            removeLabel: strings.resolve(ThemeStringKey.actionRemove),
            onTap: () =>
                ref.read(playerControllerProvider.notifier).playItem(item),
            onRemove: () => ref
                .read(playerControllerProvider.notifier)
                .removeFromQueue(item.id),
          ),
        );
      },
    );
  }
}

/// One queue or history entry, in the design's stable row shape.
class _QueueItemRow extends StatelessWidget {
  const _QueueItemRow({
    required this.item,
    required this.active,
    required this.removeLabel,
    required this.onTap,
    required this.onRemove,
    this.trailing,
  });

  final PlaybackItem item;
  final bool active;
  final String removeLabel;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = RobyneTheme.of(context).tokens;
    final colors = tokens.color;
    final comp = tokens.components;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: active ? comp.list.itemSelected : null,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: <Widget>[
            if (active)
              SizedBox(
                width: 32,
                child: Icon(Icons.equalizer, size: 16, color: colors.brandBase),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radius.sm),
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: ArtworkView(artworkUrl: item.artworkUrl),
                ),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: tokens.typography.resolvedListPrimarySize,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.artist ?? item.platform ?? item.localPath ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                ],
              ),
            ),
            ?trailing,
            SizedBox(
              width: 28,
              height: 28,
              child: IconButton(
                padding: EdgeInsets.zero,
                iconSize: 16,
                tooltip: removeLabel,
                onPressed: onRemove,
                icon: Icon(Icons.close, color: colors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryList extends ConsumerWidget {
  const _HistoryList({required this.state});

  final PlayerControllerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    final colors = RobyneTheme.of(context).tokens.color;
    if (state.history.isEmpty) {
      return Center(
        child: Text(
          strings.resolve(ThemeStringKey.queueHistoryEmpty),
          style: TextStyle(color: colors.textMuted),
        ),
      );
    }
    return ListView.separated(
      itemCount: state.history.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = state.history[state.history.length - index - 1];
        return _QueueItemRow(
          item: entry.item,
          active: false,
          removeLabel: strings.resolve(ThemeStringKey.actionRemove),
          onTap: () =>
              ref.read(playerControllerProvider.notifier).playItem(entry.item),
          onRemove: () => ref
              .read(playerControllerProvider.notifier)
              .removeHistoryEntry(entry),
          trailing: Text(
            _formatPlayedAt(entry.playedAt.toLocal()),
            style: TextStyle(fontSize: 11, color: colors.textMuted),
          ),
        );
      },
    );
  }

  static String _formatPlayedAt(DateTime time) {
    final month = time.month.toString().padLeft(2, '0');
    final day = time.day.toString().padLeft(2, '0');
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

/// A pure playback-history list, without queue chrome.
///
/// `showClear` exists for the queue page, where clearing history belongs to
/// the player controls. The mobile 播放历史 shortcut renders only the list.
class PlaybackHistoryList extends ConsumerWidget {
  const PlaybackHistoryList({super.key, this.showClear = true});

  final bool showClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(activeThemeStringsProvider);
    final colors = RobyneTheme.of(context).tokens.color;
    final state =
        ref.watch(playerControllerProvider).value ??
        const PlayerControllerState();
    if (state.history.isEmpty) {
      return Center(
        child: Text(
          strings.resolve(ThemeStringKey.queueHistoryEmpty),
          style: TextStyle(color: colors.textMuted),
        ),
      );
    }
    return Column(
      children: <Widget>[
        if (showClear)
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: const Key('clear-history-button'),
              onPressed: () =>
                  ref.read(playerControllerProvider.notifier).clearHistory(),
              icon: const Icon(Icons.delete_outline),
              label: Text(strings.resolve(ThemeStringKey.queueClearHistory)),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.textSecondary,
                side: BorderSide(color: colors.borderDefault),
              ),
            ),
          ),
        if (showClear) const SizedBox(height: 8),
        Expanded(child: _HistoryList(state: state)),
      ],
    );
  }
}
