import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'screens/beds_screen.dart';
import 'screens/catalog_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/schedule_screen.dart';
import 'screens/settings_screen.dart';
import 'services/update_service.dart';
import 'state/farm_store.dart';
import 'theme/lov_theme.dart';
import 'widgets/lov_barn_quilt.dart';

void main() {
  runApp(const FarmTrackerApp());
}

class FarmTrackerApp extends StatefulWidget {
  const FarmTrackerApp({super.key, this.store});

  /// Optional pre-configured store (useful for testing).
  final FarmStore? store;

  @override
  State<FarmTrackerApp> createState() => _FarmTrackerAppState();
}

class _FarmTrackerAppState extends State<FarmTrackerApp> {
  late final FarmStore _store;
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? FarmStore();
    if (!_store.isLoaded) {
      _store.loadCatalog();
    }
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LOV FARMS',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: LovTheme.light(),
      darkTheme: LovTheme.dark(),
      home: FarmHomeShell(
        store: _store,
        isDarkMode: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class FarmHomeShell extends StatefulWidget {
  const FarmHomeShell({
    super.key,
    required this.store,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  final FarmStore store;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  @override
  State<FarmHomeShell> createState() => _FarmHomeShellState();
}

class _FarmHomeShellState extends State<FarmHomeShell> {
  int _selectedIndex = 0;
  String? _preselectedBed;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && UpdateService.currentBuild > 0) {
      _checkForUpdateSilently();
    }
  }

  Future<void> _checkForUpdateSilently() async {
    try {
      final info = await UpdateService.checkForUpdate();
      if (info.hasUpdate && mounted) {
        await UpdateService.showUpdateDialog(context, info);
      }
    } catch (_) {
      // Ignore network errors during silent startup check.
    }
  }

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: 'Dashboard',
    ),
    NavigationDestination(
      icon: Icon(Icons.event_note_outlined),
      selectedIcon: Icon(Icons.event_note),
      label: 'Schedule',
    ),
    NavigationDestination(
      icon: Icon(Icons.spa_outlined),
      selectedIcon: Icon(Icons.spa),
      label: 'Crops',
    ),
    NavigationDestination(
      icon: Icon(Icons.grid_view_outlined),
      selectedIcon: Icon(Icons.grid_view_rounded),
      label: 'Beds',
    ),
  ];

  void _goToCatalog({String? bedName}) {
    setState(() {
      _preselectedBed = bedName;
      _selectedIndex = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final isWide = MediaQuery.sizeOf(context).width >= 800;

        final body = !widget.store.isLoaded
            ? const Center(child: CircularProgressIndicator())
            : widget.store.loadError != null
                ? Center(
                    child: Text('Error loading crops: ${widget.store.loadError}'),
                  )
                : IndexedStack(
                    index: _selectedIndex,
                    children: [
                      DashboardScreen(
                        store: widget.store,
                        onOpenSchedule: () =>
                            setState(() => _selectedIndex = 1),
                        onOpenCrops: () => _goToCatalog(),
                        onOpenBeds: () => setState(() => _selectedIndex = 3),
                        onPlantInBed: (bed) => _goToCatalog(bedName: bed),
                      ),
                      ScheduleScreen(
                        store: widget.store,
                        onAddPlantingPressed: () => _goToCatalog(),
                      ),
                      CatalogScreen(
                        store: widget.store,
                        initialBedName: _preselectedBed,
                      ),
                      BedsScreen(
                        store: widget.store,
                        onPlantInBed: (bed) => _goToCatalog(bedName: bed),
                      ),
                    ],
                  );

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const LovBarnQuiltMark(size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LOV FARMS',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        'ESTD. 2015 · ${widget.store.planningYear} PLANNER',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.1,
                          color: LovColors.goldAccent(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: widget.isDarkMode
                    ? 'Switch to Sunlit Light'
                    : 'Switch to Barn Night',
                icon: Icon(
                  widget.isDarkMode
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
                onPressed: widget.onToggleTheme,
              ),
              if (widget.store.isSyncing)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                PopupMenuButton<String>(
                  tooltip: 'Google Sheets Sync',
                  icon: const Icon(Icons.cloud_sync_outlined),
                  onSelected: (action) => _handleSyncAction(context, action),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'pull',
                      child: ListTile(
                        leading: Icon(Icons.cloud_download_outlined),
                        title: Text('Pull from Google Sheets'),
                        dense: true,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'push',
                      child: ListTile(
                        leading: Icon(Icons.cloud_upload_outlined),
                        title: Text('Push to Google Sheets'),
                        dense: true,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'url',
                      child: ListTile(
                        leading: Icon(Icons.link),
                        title: Text('Sheets Web App URL'),
                        dense: true,
                      ),
                    ),
                  ],
                ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(store: widget.store),
                    ),
                  );
                },
              ),
            ],
          ),
          body: Row(
            children: [
              if (isWide)
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedIndex = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: _destinations
                      .map(
                        (d) => NavigationRailDestination(
                          icon: d.icon,
                          selectedIcon: d.selectedIcon,
                          label: Text(d.label),
                        ),
                      )
                      .toList(),
                ),
              if (isWide) const VerticalDivider(width: 1),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: body,
                  ),
                ),
              ),
            ],
          ),
          floatingActionButton: (_selectedIndex == 0 || _selectedIndex == 1)
              ? FloatingActionButton.extended(
                  onPressed: () => _goToCatalog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Plant Crop'),
                )
              : null,
          bottomNavigationBar: isWide
              ? null
              : NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedIndex = i),
                  destinations: _destinations,
                ),
        );
      },
    );
  }

  Future<void> _handleSyncAction(BuildContext context, String action) async {
    final messenger = ScaffoldMessenger.of(context);
    if (action == 'url') {
      final controller = TextEditingController(text: widget.store.gasUrl);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Google Apps Script URL'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Web App URL',
              hintText: 'https://script.google.com/macros/s/.../exec',
            ),
            maxLines: 2,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                widget.store.setGasUrl(controller.text);
                Navigator.of(dialogContext).pop();
                messenger.showSnackBar(
                  const SnackBar(content: Text('Sheets URL saved')),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
      return;
    }

    try {
      final message = action == 'pull'
          ? await widget.store.pullFromSheets()
          : await widget.store.pushToSheets();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Sync failed: $e')));
    }
  }
}
