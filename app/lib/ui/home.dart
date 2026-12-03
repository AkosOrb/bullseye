import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../platform.dart';
import 'new_sheet.dart';
import 'session_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _dragOver = false;

  static const _destinations = [
    (Icons.event_note_outlined, Icons.event_note, 'Edzések'),
    (Icons.insights_outlined, Icons.insights, 'Statisztika'),
    (Icons.settings_outlined, Icons.settings, 'Beállítások'),
  ];

  /// Asztali gépen a képfájlok az ablakba húzhatók: a mai edzéshez kerülnek.
  Future<void> _onDrop(DropDoneDetails d) async {
    setState(() => _dragOver = false);
    final files = d.files.where((f) => isImageFileName(f.name)).toList();
    if (files.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Ezek nem képfájlok. JPG vagy PNG fotót húzz ide.')));
      return;
    }
    final images = [for (final f in files) await f.readAsBytes()];
    if (mounted) await evaluateImages(context, images);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= kWideLayout;
    final pages = [const SessionsPage(), const StatsScreen(), const SettingsScreen()];
    final hasSessions = StoreScope.of(context).sessions.isNotEmpty;
    Widget body = SafeArea(
      bottom: false,
      child: IndexedStack(index: _tab, children: pages),
    );
    if (wide) {
      body = Row(
        children: [
          NavigationRail(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            labelType: NavigationRailLabelType.all,
            groupAlignment: -1,
            leading: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: _tab == 0 && hasSessions
                  ? FloatingActionButton(
                      tooltip: newSheetLabel,
                      elevation: 0,
                      onPressed: () => startNewSheet(context),
                      child: Icon(newSheetIcon),
                    )
                  : const SizedBox(height: 56),
            ),
            destinations: [
              for (final (icon, sel, label) in _destinations)
                NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(sel), label: Text(label)),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: body),
        ],
      );
    }
    if (isDesktop) {
      body = DropTarget(
        onDragEntered: (_) => setState(() => _dragOver = true),
        onDragExited: (_) => setState(() => _dragOver = false),
        onDragDone: _onDrop,
        child: Stack(
          children: [
            body,
            if (_dragOver)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.colorScheme.surface.withValues(alpha: 0.92),
                      border: Border.all(color: kOrange, width: 2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.file_download_outlined, size: 48, color: kOrange),
                        const SizedBox(height: 12),
                        Text('Engedd el a lapok fotóit', style: t.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(
                          'A képeket kiértékelem, és a mai edzéshez adom.',
                          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      floatingActionButton: !wide && _tab == 0 && hasSessions
          ? FloatingActionButton.extended(
              onPressed: () => startNewSheet(context),
              icon: Icon(newSheetIcon),
              label: Text(newSheetLabel),
            )
          : null,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (final (icon, sel, label) in _destinations)
                  NavigationDestination(icon: Icon(icon), selectedIcon: Icon(sel), label: label),
              ],
            ),
    );
  }
}

class SessionsPage extends StatelessWidget {
  const SessionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          title: const Text('Edzések'),
          pinned: true,
          actions: [
            // asztali gépen a fő gomb már a fájlválasztót nyitja
            if (!isDesktop)
              IconButton(
                tooltip: 'Kép választása a galériából',
                icon: const Icon(Icons.photo_library_outlined),
                onPressed: () => startNewSheet(context, source: SheetSource.gallery),
              ),
          ],
        ),
        if (store.sessions.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.track_changes,
              title: 'Még nincs kiértékelt lap',
              body: isDesktop
                  ? 'Nyisd meg vagy húzd ide a lelőtt lap fotóját: az app megkeresi a találatokat, '
                        'kiszámolja a pontszámot, és az edzéseid eredményét itt gyűjti össze.'
                  : 'Fotózd le a lelőtt lapot: az app megkeresi a találatokat, kiszámolja a pontszámot, '
                        'és az edzéseid eredményét itt gyűjti össze.',
              actionLabel: newSheetLabel,
              actionIcon: newSheetIcon,
              onAction: () => startNewSheet(context),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              readableSide(context, inShell: true),
              4,
              readableSide(context, inShell: true),
              96,
            ),
            sliver: SliverList.separated(
              itemCount: store.sessions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _SessionCard(session: store.sessions[i]),
            ),
          ),
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = session;
    final title = s.title.isNotEmpty ? s.title : fmtDate(s.date);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionScreen(session: s))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _Thumbs(sheets: s.sheets),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      '${s.sheets.length} lap · ${s.shotCount} lövés · átlag ${fmtNum(s.averagePerSheet)}/lap',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Panel(
                color: kOrange,
                radius: 16,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${s.total}',
                      style: t.textTheme.headlineSmall?.copyWith(
                        color: kInk,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text('pont', style: t.textTheme.bodySmall?.copyWith(color: kInk)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbs extends StatelessWidget {
  const _Thumbs({required this.sheets});
  final List<Sheet> sheets;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final first = sheets.isEmpty ? null : sheets.last;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 56,
        height: 56,
        color: t.colorScheme.surfaceContainerHighest,
        child: first == null
            ? Icon(Icons.image_outlined, color: t.colorScheme.onSurfaceVariant)
            : SheetImage(sheet: first, cacheWidth: 168),
      ),
    );
  }
}
