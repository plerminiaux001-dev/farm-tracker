import 'package:material_ui/material_ui.dart';

import '../models/planting_plan.dart';
import '../state/farm_store.dart';
import '../widgets/lov_barn_quilt.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
    super.key,
    required this.store,
    required this.onAddPlantingPressed,
  });

  final FarmStore store;
  final VoidCallback onAddPlantingPressed;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  bool _showGantt = false;

  @override
  Widget build(BuildContext context) {
    final plans = widget.store.plans;

    return Column(
      children: [
        _buildSummaryStrip(context, plans),
        _buildToolbar(context, plans.length),
        Expanded(
          child: plans.isEmpty
              ? _buildEmptyState(context)
              : _showGantt
                  ? _GanttChartView(
                      plans: plans,
                      springFrost: widget.store.springFrost,
                      fallFrost: widget.store.fallFrost,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                      itemCount: plans.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        return _MilestoneCard(
                          plan: plans[index],
                          onAdvance: () =>
                              widget.store.advancePlanStatus(plans[index].id),
                          onEdit: () =>
                              _openEditPlanDialog(context, plans[index]),
                          onDelete: () =>
                              widget.store.removePlan(plans[index].id),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Future<void> _openEditPlanDialog(
    BuildContext context,
    PlantingPlan plan,
  ) async {
    final beds = widget.store.beds;
    var selectedBed = beds.any((b) => b.name == plan.bedName)
        ? plan.bedName
        : (beds.isNotEmpty ? beds.first.name : plan.bedName);
    var selectedStatus = plan.status;
    final qtyController = TextEditingController(text: '${plan.quantity}');
    final notesController = TextEditingController(text: plan.notes);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Edit ${plan.crop.shortName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (beds.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedBed,
                    decoration: const InputDecoration(labelText: 'Garden Bed'),
                    items: beds
                        .map(
                          (b) => DropdownMenuItem(
                            value: b.name,
                            child: Text('${b.name} (${b.lengthFt} ft)'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedBed = val);
                    },
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyController,
                  decoration: const InputDecoration(labelText: 'Quantity (plants)'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<PlanStatus>(
                  initialValue: selectedStatus,
                  decoration: const InputDecoration(labelText: 'Stage'),
                  items: PlanStatus.values
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.label),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedStatus = val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(labelText: 'Notes'),
                  maxLines: 2,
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
                final qty = int.tryParse(qtyController.text.trim()) ??
                    plan.quantity;
                widget.store.updatePlan(
                  plan.copyWith(
                    bedName: selectedBed,
                    quantity: qty > 0 ? qty : plan.quantity,
                    status: selectedStatus,
                    notes: notesController.text.trim(),
                  ),
                );
                Navigator.of(dialogContext).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStrip(BuildContext context, List<PlantingPlan> plans) {
    final activeGrowing = plans
        .where(
          (p) =>
              p.status == PlanStatus.planted ||
              p.status == PlanStatus.harvesting,
        )
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: _StatPill(
              icon: Icons.event_available,
              color: LovColors.greenAccent(context),
              label: 'Active Plans',
              value: '${plans.length}',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatPill(
              icon: Icons.grass,
              color: LovColors.skyAccent(context),
              label: 'In Ground',
              value: '$activeGrowing',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatPill(
              icon: Icons.spa_outlined,
              color: LovColors.goldAccent(context),
              label: 'Varieties',
              value: '${widget.store.crops.length}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.view_agenda_outlined, size: 18),
                label: Text('Cards'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.calendar_view_month_outlined, size: 18),
                label: Text('12-Mo Gantt'),
              ),
            ],
            selected: {_showGantt},
            onSelectionChanged: (selection) {
              setState(() => _showGantt = selection.first);
            },
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$count active',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: LovColors.mutedText(context),
                    ),
              ),
              const SizedBox(width: 8),
              DropdownButton<PlanSort>(
                value: widget.store.sort,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(12),
                items: PlanSort.values
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text('Sort: ${s.label}'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) widget.store.setSort(value);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.eco_outlined, size: 56, color: Color(0xFF22C55E)),
            const SizedBox(height: 12),
            Text(
              'No plantings scheduled yet',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Pick a variety from the 104-crop catalog to calculate sow and harvest dates.',
              textAlign: TextAlign.center,
              style: TextStyle(color: LovColors.mutedText(context)),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: widget.onAddPlantingPressed,
              icon: const Icon(Icons.add),
              label: const Text('Browse Crops'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: LovColors.mutedText(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MilestoneCard extends StatelessWidget {
  const _MilestoneCard({
    required this.plan,
    required this.onAdvance,
    required this.onEdit,
    required this.onDelete,
  });

  final PlantingPlan plan;
  final VoidCallback onAdvance;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (plan.status) {
      PlanStatus.planned => LovColors.mutedText(context),
      PlanStatus.sown => LovColors.skyAccent(context),
      PlanStatus.planted => LovColors.greenAccent(context),
      PlanStatus.harvesting => LovColors.goldAccent(context),
      PlanStatus.finished => const Color(0xFF9333EA),
    };

    final nextLabel = switch (plan.status) {
      PlanStatus.planned =>
        plan.sowType == 'indoor' ? 'Mark Sown' : 'Mark Planted',
      PlanStatus.sown => 'Mark Planted',
      PlanStatus.planted => 'Start Harvest',
      PlanStatus.harvesting => 'Finish',
      PlanStatus.finished => null,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.crop.name,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _ChipBadge(
                            icon: Icons.grid_view_rounded,
                            label: plan.bedName,
                          ),
                          _ChipBadge(
                            icon: Icons.format_list_numbered,
                            label: '${plan.quantity} plants',
                          ),
                          _ChipBadge(
                            icon: Icons.schedule,
                            label: '${plan.crop.dtm}d DTM',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    plan.status.label,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (plan.indoorSowDate != null)
                  Expanded(
                    child: _MilestoneNode(
                      title: 'Indoor Sow',
                      date: _fmt(plan.indoorSowDate!),
                      color: LovColors.skyAccent(context),
                      done: plan.status.index >= PlanStatus.sown.index,
                    ),
                  ),
                Expanded(
                  child: _MilestoneNode(
                    title: plan.sowType == 'indoor'
                        ? 'Transplant'
                        : 'Direct Sow',
                    date: _fmt(plan.plantDate),
                    color: LovColors.greenAccent(context),
                    done: plan.status.index >= PlanStatus.planted.index,
                  ),
                ),
                Expanded(
                  child: _MilestoneNode(
                    title: 'Harvest',
                    date: '${_fmt(plan.harvestStart)}–${_fmt(plan.harvestEnd)}',
                    color: LovColors.goldAccent(context),
                    done: plan.status.index >= PlanStatus.harvesting.index,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                  style: TextButton.styleFrom(
                    foregroundColor: LovColors.mutedText(context),
                  ),
                ),
                TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Remove'),
                  style: TextButton.styleFrom(
                    foregroundColor: LovColors.mutedText(context),
                  ),
                ),
                if (nextLabel != null) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: onAdvance,
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: Text(nextLabel),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MilestoneNode extends StatelessWidget {
  const _MilestoneNode({
    required this.title,
    required this.date,
    required this.color,
    required this.done,
  });

  final String title;
  final String date;
  final Color color;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: done
            ? color.withValues(alpha: 0.14)
            : theme.scaffoldBackgroundColor.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: done ? color.withValues(alpha: 0.5) : theme.colorScheme.outline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            date,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ChipBadge extends StatelessWidget {
  const _ChipBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: LovColors.mutedText(context)),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: LovColors.mutedText(context)),
        ),
      ],
    );
  }
}

class _GanttChartView extends StatelessWidget {
  const _GanttChartView({
    required this.plans,
    required this.springFrost,
    required this.fallFrost,
  });

  final List<PlantingPlan> plans;
  final DateTime springFrost;
  final DateTime fallFrost;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final year = plans.isNotEmpty ? plans.first.plantDate.year : springFrost.year;
    final yearStart = DateTime(year, 1, 1);
    final totalDays = DateTime(year + 1, 1, 1).difference(yearStart).inDays;

    double fractionFor(DateTime d) {
      final diff = d.difference(yearStart).inDays;
      return (diff / totalDays).clamp(0.0, 1.0);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '$year Season',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  _LegendDot(color: const Color(0xFF38BDF8), label: 'Indoor Sow'),
                  _LegendDot(color: const Color(0xFF22C55E), label: 'In Ground'),
                  _LegendDot(color: const Color(0xFFF59E0B), label: 'Harvest'),
                ],
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: 820,
                  child: Column(
                    children: [
                      // Month header
                      Row(
                        children: [
                          const SizedBox(width: 180),
                          Expanded(
                            child: Row(
                              children: _months
                                  .map(
                                    (m) => Expanded(
                                      child: Text(
                                        m,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF94A3B8),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      ...plans.map((plan) {
                        final indoorStart = plan.indoorSowDate != null
                            ? fractionFor(plan.indoorSowDate!)
                            : null;
                        final plantStart = fractionFor(plan.plantDate);
                        final harvestStart = fractionFor(plan.harvestStart);
                        final harvestEnd = fractionFor(plan.harvestEnd);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 180,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      plan.crop.shortName.isNotEmpty
                                          ? plan.crop.shortName
                                          : plan.crop.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      plan.bedName,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final w = constraints.maxWidth;
                                    return Container(
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .scaffoldBackgroundColor,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Stack(
                                        children: [
                                          if (indoorStart != null &&
                                              plantStart > indoorStart)
                                            Positioned(
                                              left: indoorStart * w,
                                              width: (plantStart - indoorStart) * w,
                                              top: 4,
                                              bottom: 4,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF38BDF8),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                              ),
                                            ),
                                          if (harvestStart > plantStart)
                                            Positioned(
                                              left: plantStart * w,
                                              width:
                                                  (harvestStart - plantStart) * w,
                                              top: 4,
                                              bottom: 4,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF22C55E),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                              ),
                                            ),
                                          if (harvestEnd > harvestStart)
                                            Positioned(
                                              left: harvestStart * w,
                                              width: (harvestEnd - harvestStart) * w,
                                              top: 4,
                                              bottom: 4,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFF59E0B),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        ),
      ],
    );
  }
}

String _fmt(DateTime d) {
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${m[d.month - 1]} ${d.day}';
}
