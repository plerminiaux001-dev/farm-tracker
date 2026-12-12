import 'package:material_ui/material_ui.dart';

import '../state/farm_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final FarmStore store;

  @override
  Widget build(BuildContext context) {
    final seasonDays =
        store.fallFrost.difference(store.springFrost).inDays;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Frost Dates & Growing Season',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Frost-free window: $seasonDays days. Changing frost dates automatically recalculates planned plantings.',
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                ),
                const SizedBox(height: 16),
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
                  'Catalog & Data Summary',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                Text('Pre-seeded crop varieties: ${store.crops.length}'),
                Text('Configured garden beds: ${store.beds.length}'),
                Text('Active planting plans: ${store.plans.length}'),
              ],
            ),
          ),
        ),
      ],
    );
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
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      onPicked(picked);
    }
  }
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
