import 'package:material_ui/material_ui.dart';

import '../models/garden_bed.dart';
import '../state/farm_store.dart';
import '../widgets/lov_barn_quilt.dart';

class BedsScreen extends StatelessWidget {
  const BedsScreen({
    super.key,
    required this.store,
    required this.onPlantInBed,
  });

  final FarmStore store;
  final ValueChanged<String> onPlantInBed;

  @override
  Widget build(BuildContext context) {
    final beds = store.beds;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${beds.length} Garden Beds & Rows',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              FilledButton.tonalIcon(
                onPressed: () => _openAddBedDialog(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Bed'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
            itemCount: beds.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final bed = beds[index];
              final bedPlans = store.plansForBed(bed.name);

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.grid_view_rounded,
                            color: LovColors.greenAccent(context),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              bed.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '${bed.lengthFt} ft',
                            style: TextStyle(color: LovColors.mutedText(context)),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Edit bed',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () =>
                                _openAddBedDialog(context, existing: bed),
                          ),
                          IconButton(
                            tooltip: 'Delete bed',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => store.removeBed(bed.name),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (bedPlans.isEmpty)
                        Text(
                          'Empty — ready for planting',
                          style: TextStyle(
                            color: LovColors.mutedText(context),
                            fontSize: 13,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: bedPlans
                              .map(
                                (p) => Chip(
                                  label: Text(
                                    '${p.crop.shortName} (${p.quantity})',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () => onPlantInBed(bed.name),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Plant into Bed'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openAddBedDialog(
    BuildContext context, {
    GardenBed? existing,
  }) async {
    final isEdit = existing != null;
    final nameController = TextEditingController(text: existing?.name ?? '');
    final lengthController = TextEditingController(
      text: '${existing?.lengthFt ?? store.defaultBedLengthFt}',
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isEdit ? 'Edit Garden Bed' : 'Add Garden Bed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Bed Name'),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: lengthController,
              decoration: const InputDecoration(labelText: 'Length (ft)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final len = int.tryParse(lengthController.text) ??
                  store.defaultBedLengthFt;
              if (isEdit) {
                store.updateBed(
                  oldName: existing.name,
                  newName: nameController.text,
                  lengthFt: len,
                );
              } else {
                store.addBed(nameController.text, lengthFt: len);
              }
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
