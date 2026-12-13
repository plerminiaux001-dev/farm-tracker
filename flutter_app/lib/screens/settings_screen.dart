import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../services/update_service.dart';
import '../state/farm_store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});

  final FarmStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _gasUrlController;
  late final TextEditingController _bedLengthController;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _gasUrlController = TextEditingController(text: widget.store.gasUrl);
    _bedLengthController =
        TextEditingController(text: '${widget.store.defaultBedLengthFt}');
  }

  @override
  void dispose() {
    _gasUrlController.dispose();
    _bedLengthController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final store = widget.store;
          final seasonDays =
              store.fallFrost.difference(store.springFrost).inDays;

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Planning Year & Frost Dates',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Frost-free window: $seasonDays days. Changing the year or frost dates automatically recalculates planned plantings.',
                        style: const TextStyle(
                            color: Color(0xFF94A3B8), fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.calendar_today_outlined,
                            color: Color(0xFFF59E0B)),
                        title: const Text('Planning Year'),
                        trailing: DropdownButton<int>(
                          value: store.planningYear,
                          items: [
                            for (var y = 2025; y <= 2032; y++)
                              DropdownMenuItem(value: y, child: Text('$y')),
                          ],
                          onChanged: (year) {
                            if (year != null) {
                              store.setPlanningYear(year);
                            }
                          },
                        ),
                      ),
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.wb_sunny_outlined,
                            color: Color(0xFF22C55E)),
                        title: const Text('Spring Last Frost'),
                        subtitle: Text(_iso(store.springFrost)),
                        trailing: FilledButton.tonal(
                          onPressed: () => _pickDate(
                            context,
                            initial: store.springFrost,
                            onPicked: (d) => store.updateFrostDates(
                              springFrost: d,
                              fallFrost: store.fallFrost,
                            ),
                          ),
                          child: const Text('Change'),
                        ),
                      ),
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.ac_unit_outlined,
                            color: Color(0xFF38BDF8)),
                        title: const Text('Fall First Frost'),
                        subtitle: Text(_iso(store.fallFrost)),
                        trailing: FilledButton.tonal(
                          onPressed: () => _pickDate(
                            context,
                            initial: store.fallFrost,
                            onPicked: (d) => store.updateFrostDates(
                              springFrost: store.springFrost,
                              fallFrost: d,
                            ),
                          ),
                          child: const Text('Change'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Garden Bed Defaults',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _bedLengthController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Default Bed Length (ft)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.tonal(
                            onPressed: () {
                              final parsed =
                                  int.tryParse(_bedLengthController.text.trim());
                              if (parsed != null && parsed > 0) {
                                store.setDefaultBedLengthFt(parsed);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'Default bed length set to $parsed ft'),
                                  ),
                                );
                              }
                            },
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Google Sheets Sync',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _gasUrlController,
                        decoration: const InputDecoration(
                          labelText: 'Apps Script Web App URL',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: () async {
                              await store.setGasUrl(_gasUrlController.text);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Sheets URL saved')),
                              );
                            },
                            child: const Text('Save URL'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: store.isSyncing
                                ? null
                                : () => _runSync(context, pull: true),
                            icon: const Icon(Icons.cloud_download_outlined,
                                size: 18),
                            label: const Text('Pull from Sheets'),
                          ),
                          FilledButton.icon(
                            onPressed: store.isSyncing
                                ? null
                                : () => _runSync(context, pull: false),
                            icon: const Icon(Icons.cloud_upload_outlined,
                                size: 18),
                            label: const Text('Push to Sheets'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (!kIsWeb) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'App Updates',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          UpdateService.currentBuild > 0
                              ? 'Installed build: #${UpdateService.currentBuild}'
                              : 'Installed build: Local dev build',
                          style: const TextStyle(
                              color: Color(0xFF94A3B8), fontSize: 13),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: _checkingUpdate
                              ? null
                              : () => _checkForUpdates(context),
                          icon: const Icon(Icons.system_update_outlined,
                              size: 18),
                          label: Text(
                            _checkingUpdate
                                ? 'Checking...'
                                : 'Check for Updates',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catalog & Data Summary',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text('Crop varieties: ${store.crops.length}'),
                      Text('Configured garden beds: ${store.beds.length}'),
                      Text('Active planting plans: ${store.plans.length}'),
                    ],
                  ),
                ),
              ),
            ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _checkForUpdates(BuildContext context) async {
    setState(() => _checkingUpdate = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final info = await UpdateService.checkForUpdate();
      if (!context.mounted) return;
      if (info.hasUpdate ||
          (UpdateService.currentBuild == 0 && info.latestBuild > 0)) {
        await UpdateService.showUpdateDialog(context, info);
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'You are on the latest version (build #${info.latestBuild})',
            ),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Update check failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
      }
    }
  }

  Future<void> _runSync(BuildContext context, {required bool pull}) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final msg = pull
          ? await widget.store.pullFromSheets()
          : await widget.store.pushToSheets();
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Sync failed: $e')));
    }
  }

  Future<void> _pickDate(
    BuildContext context, {
    required DateTime initial,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      onPicked(picked);
    }
  }
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
