import 'package:material_ui/material_ui.dart';

import '../models/crop.dart';
import '../services/planting_engine.dart';
import '../state/farm_store.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({
    super.key,
    required this.store,
    this.initialBedName,
  });

  final FarmStore store;
  final String? initialBedName;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String _query = '';
  String _selectedCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final categories = widget.store.categories;
    final filtered = widget.store.crops.where((c) {
      final matchesCat =
          _selectedCategory == 'All' || c.category == _selectedCategory;
      final q = _query.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          c.name.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q) ||
          c.variety.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText:
                        'Search ${widget.store.crops.length} crop varieties...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String>(
                  initialValue: categories.contains(_selectedCategory)
                      ? _selectedCategory
                      : 'All',
                  isExpanded: true,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  items: categories
                      .map(
                        (cat) => DropdownMenuItem(
                          value: cat,
                          child: Text(
                            cat,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedCategory = value);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _openCropEditorDialog(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final crop = filtered[index];
              return _CropTile(
                crop: crop,
                onPlant: () => _openPlantDialog(context, crop),
                onEdit: () => _openCropEditorDialog(context, existing: crop),
                onDelete: () => _confirmDeleteCrop(context, crop),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openPlantDialog(BuildContext context, Crop crop) async {
    final beds = widget.store.beds;
    if (beds.isEmpty) {
      ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(content: Text('Add a garden bed first')),
      );
      return;
    }

    var selectedBed = (widget.initialBedName != null &&
            beds.any((b) => b.name == widget.initialBedName))
        ? widget.initialBedName!
        : beds.first.name;
    var selectedMethod = crop.defaultsToIndoor ? 'indoor' : 'direct';
    DateTime? customSowDate;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final preview = customSowDate != null
                ? PlantingEngine.calculateFromSowDate(
                    crop: crop,
                    sowDate: customSowDate!,
                    method: selectedMethod,
                  )
                : PlantingEngine.calculateDates(
                    crop: crop,
                    springFrost: widget.store.springFrost,
                    overrideMethod: selectedMethod,
                  );

            final currentSowDate = preview.indoorSowDate ?? preview.plantDate;

            return AlertDialog(
              title: Text(crop.name),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedBed,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Garden Bed'),
                    items: beds
                        .map(
                          (b) => DropdownMenuItem(
                            value: b.name,
                            child: Text('${b.name} (${b.lengthFt} ft)'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedBed = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'indoor', label: Text('Indoor Sow')),
                      ButtonSegment(value: 'direct', label: Text('Direct Sow')),
                    ],
                    selected: {selectedMethod},
                    onSelectionChanged: (s) {
                      setDialogState(() {
                        selectedMethod = s.first;
                        customSowDate = null;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${widget.store.planningYear} Suggested Dates',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: currentSowDate,
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2035, 12, 31),
                          );
                          if (picked != null) {
                            setDialogState(() => customSowDate = picked);
                          }
                        },
                        icon: const Icon(Icons.edit_calendar, size: 16),
                        label: const Text('Change Sow Date'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (preview.indoorSowDate != null) ...[
                    Text('Suggested Indoor Sow: ${_iso(preview.indoorSowDate!)}'),
                    Text('Plant Out: ${_iso(preview.plantDate)}'),
                  ] else
                    Text('Suggested Direct Sow: ${_iso(preview.plantDate)}'),
                  Text(
                    'Expected Harvest: ${_iso(preview.harvestStart)} – ${_iso(preview.harvestEnd)}',
                  ),
                ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    widget.store.addPlan(
                      crop: crop,
                      bedName: selectedBed,
                      overrideMethod: selectedMethod,
                      customSowDate: customSowDate,
                    );
                    Navigator.of(dialogContext).pop();
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(
                        content: Text('Added ${crop.shortName} to $selectedBed'),
                      ),
                    );
                  },
                  child: const Text('Add to Schedule'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openCropEditorDialog(
    BuildContext context, {
    Crop? existing,
  }) async {
    final isEdit = existing != null;
    final categoryCtrl = TextEditingController(text: existing?.category ?? '');
    final vegetableCtrl =
        TextEditingController(text: existing?.vegetable ?? '');
    final varietyCtrl = TextEditingController(text: existing?.variety ?? '');
    final dtmCtrl =
        TextEditingController(text: (existing?.dtm ?? 65).toString());
    final spacingCtrl =
        TextEditingController(text: (existing?.spacingIn ?? 12).toString());
    final indoorWeeksCtrl = TextEditingController(
      text: existing?.indoorWeeks?.toString() ?? '',
    );

    var sowMethod = existing?.sowMethod ?? 'indoor';
    var frostHardy = existing?.frostHardy ?? false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Edit Crop' : 'New Crop Variety'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: categoryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Category (e.g. Tomato, Lettuce)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: vegetableCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Type / Vegetable (e.g. Heirloom)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: varietyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Variety (e.g. Cherokee Purple)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: sowMethod,
                  decoration: const InputDecoration(labelText: 'Sow Method'),
                  items: const [
                    DropdownMenuItem(value: 'indoor', child: Text('Indoor')),
                    DropdownMenuItem(value: 'direct', child: Text('Direct')),
                    DropdownMenuItem(value: 'both', child: Text('Both')),
                    DropdownMenuItem(
                      value: 'perennial',
                      child: Text('Perennial'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => sowMethod = val);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dtmCtrl,
                        decoration: const InputDecoration(labelText: 'DTM (days)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: spacingCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Spacing (in)'),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: indoorWeeksCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Indoor Lead Weeks (optional)',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Frost Hardy'),
                  value: frostHardy,
                  onChanged: (v) => setDialogState(() => frostHardy = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final cat = categoryCtrl.text.trim();
                final veg = vegetableCtrl.text.trim();
                final varName = varietyCtrl.text.trim();
                if (cat.isEmpty) return;

                final short = [veg, if (varName.isNotEmpty) '($varName)']
                    .where((s) => s.isNotEmpty)
                    .join(' ');
                final fullName = short.isNotEmpty ? '$cat - $short' : cat;

                final crop = Crop(
                  id: existing?.id ??
                      'custom_${DateTime.now().microsecondsSinceEpoch}',
                  category: cat,
                  vegetable: veg,
                  variety: varName,
                  name: fullName,
                  shortName: short.isNotEmpty ? short : cat,
                  sowMethod: sowMethod,
                  indoorWeeks: int.tryParse(indoorWeeksCtrl.text.trim()),
                  transplantWeeks: existing?.transplantWeeks,
                  directSowWeeks: existing?.directSowWeeks,
                  dtm: int.tryParse(dtmCtrl.text.trim()) ?? 65,
                  spacingIn: int.tryParse(spacingCtrl.text.trim()) ?? 12,
                  rowSpacingIn: existing?.rowSpacingIn ?? 18,
                  frostHardy: frostHardy,
                );

                if (isEdit) {
                  widget.store.updateCrop(crop);
                } else {
                  widget.store.addCrop(crop);
                }
                Navigator.of(dialogContext).pop();
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isEdit ? 'Updated ${crop.name}' : 'Added ${crop.name}',
                    ),
                  ),
                );
              },
              child: Text(isEdit ? 'Save' : 'Add Crop'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteCrop(BuildContext context, Crop crop) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Crop?'),
        content: Text('Remove "${crop.name}" from your crop catalog?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.store.deleteCrop(crop.id);
    }
  }
}

class _CropTile extends StatelessWidget {
  const _CropTile({
    required this.crop,
    required this.onPlant,
    required this.onEdit,
    required this.onDelete,
  });

  final Crop crop;
  final VoidCallback onPlant;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        title: Text(
          crop.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _Tag(label: crop.sowMethod.toUpperCase()),
              _Tag(label: '${crop.dtm}d DTM'),
              _Tag(label: '${crop.spacingIn}" spacing'),
              if (crop.frostHardy) const _Tag(label: 'Frost Hardy'),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Edit crop',
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: onEdit,
            ),
            IconButton(
              tooltip: 'Delete crop',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: onDelete,
            ),
            const SizedBox(width: 4),
            FilledButton.tonalIcon(
              onPressed: onPlant,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Plant'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface.withValues(alpha: 0.7)),
      ),
    );
  }
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
