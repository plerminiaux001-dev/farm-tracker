import 'package:material_ui/material_ui.dart';

import '../models/planting_plan.dart';
import '../state/farm_store.dart';
import '../widgets/lov_barn_quilt.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.store,
    required this.onOpenSchedule,
    required this.onOpenCrops,
    required this.onOpenBeds,
    required this.onPlantInBed,
  });

  final FarmStore store;
  final VoidCallback onOpenSchedule;
  final VoidCallback onOpenCrops;
  final VoidCallback onOpenBeds;
  final ValueChanged<String> onPlantInBed;

  @override
  Widget build(BuildContext context) {
    final plans = store.plans;
    final beds = store.beds;

    final indoorCount =
        plans.where((p) => p.status == PlanStatus.sown).length;
    final activeGrowingCount = plans
        .where(
          (p) =>
              p.status == PlanStatus.planted ||
              p.status == PlanStatus.harvesting,
        )
        .length;
    final occupiedBeds =
        beds.where((b) => store.plansForBed(b.name).isNotEmpty).length;

    final upNext = plans
        .where((p) => p.status != PlanStatus.finished)
        .take(5)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _MetricCard(
              icon: Icons.event_note,
              color: LovColors.greenAccent(context),
              label: 'Scheduled Plans',
              value: '${plans.length}',
              onTap: onOpenSchedule,
            ),
            _MetricCard(
              icon: Icons.thermostat,
              color: LovColors.skyAccent(context),
              label: 'Sown Indoors',
              value: '$indoorCount',
              onTap: onOpenSchedule,
            ),
            _MetricCard(
              icon: Icons.grass,
              color: LovColors.goldAccent(context),
              label: 'In Ground / Harvest',
              value: '$activeGrowingCount',
              onTap: onOpenSchedule,
            ),
            _MetricCard(
              icon: Icons.grid_view_rounded,
              color: const Color(0xFFA855F7),
              label: 'Beds Active',
              value: '$occupiedBeds / ${beds.length}',
              onTap: onOpenBeds,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Up Next',
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            TextButton(
              onPressed: onOpenSchedule,
              child: const Text('View Full Schedule'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (upNext.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'No active plantings yet.',
                    style: TextStyle(color: LovColors.mutedText(context)),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: onOpenCrops,
                    icon: const Icon(Icons.add),
                    label: const Text('Plan First Crop'),
                  ),
                ],
              ),
            ),
          )
        else
          ...upNext.map(
            (plan) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _UpNextTile(
                plan: plan,
                onAdvance: () => store.advancePlanStatus(plan.id),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Beds at a Glance',
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            TextButton(
              onPressed: onOpenBeds,
              child: const Text('Manage Beds'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: beds.map((bed) {
            final bedPlans = store.plansForBed(bed.name);
            final hasPlans = bedPlans.isNotEmpty;
            return ActionChip(
              avatar: Icon(
                hasPlans ? Icons.eco : Icons.add_circle_outline,
                size: 16,
                color: hasPlans
                    ? LovColors.greenAccent(context)
                    : LovColors.mutedText(context),
              ),
              label: Text(
                hasPlans
                    ? '${bed.name} (${bedPlans.length})'
                    : '${bed.name} · Empty',
              ),
              onPressed: () => onPlantInBed(bed.name),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(height: 10),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: LovColors.mutedText(context),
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

class _UpNextTile extends StatelessWidget {
  const _UpNextTile({required this.plan, required this.onAdvance});

  final PlantingPlan plan;
  final VoidCallback onAdvance;

  @override
  Widget build(BuildContext context) {
    final nextLabel = switch (plan.status) {
      PlanStatus.planned =>
        plan.sowType == 'indoor' ? 'Mark Sown' : 'Mark Planted',
      PlanStatus.sown => 'Mark Planted',
      PlanStatus.planted => 'Start Harvest',
      PlanStatus.harvesting => 'Finish',
      PlanStatus.finished => null,
    };

    final nextDate = switch (plan.status) {
      PlanStatus.planned => plan.earliestStartDate,
      PlanStatus.sown => plan.plantDate,
      PlanStatus.planted => plan.harvestStart,
      PlanStatus.harvesting => plan.harvestEnd,
      PlanStatus.finished => plan.harvestEnd,
    };

    return Card(
      child: ListTile(
        title: Text(
          plan.crop.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${plan.bedName} · ${plan.status.label} · Target ${_fmt(nextDate)}',
          style: TextStyle(color: LovColors.mutedText(context), fontSize: 12),
        ),
        trailing: nextLabel == null
            ? null
            : FilledButton.tonal(
                onPressed: onAdvance,
                child: Text(nextLabel),
              ),
      ),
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
