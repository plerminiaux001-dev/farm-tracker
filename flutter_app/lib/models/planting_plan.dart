import 'crop.dart';

enum PlanStatus {
  planned('Planned'),
  sown('Sown Indoors'),
  planted('In Ground'),
  harvesting('Harvesting'),
  finished('Finished');

  const PlanStatus(this.label);
  final String label;
}

/// A scheduled crop planting assigned to a garden bed.
class PlantingPlan {
  const PlantingPlan({
    required this.id,
    required this.crop,
    required this.bedName,
    required this.sowType,
    required this.quantity,
    required this.status,
    required this.plantDate,
    required this.harvestStart,
    required this.harvestEnd,
    this.indoorSowDate,
    this.actualSowDate,
    this.actualPlantDate,
    this.firstHarvestDate,
    this.notes = '',
  });

  final String id;
  final Crop crop;
  final String bedName;
  final String sowType; // 'indoor' or 'direct'
  final int quantity;
  final PlanStatus status;
  final DateTime? indoorSowDate;
  final DateTime plantDate;
  final DateTime harvestStart;
  final DateTime harvestEnd;
  final DateTime? actualSowDate;
  final DateTime? actualPlantDate;
  final DateTime? firstHarvestDate;
  final String notes;

  DateTime get earliestStartDate => indoorSowDate ?? plantDate;

  PlantingPlan copyWith({
    String? bedName,
    int? quantity,
    PlanStatus? status,
    DateTime? indoorSowDate,
    DateTime? plantDate,
    DateTime? harvestStart,
    DateTime? harvestEnd,
    DateTime? actualSowDate,
    DateTime? actualPlantDate,
    DateTime? firstHarvestDate,
    String? notes,
  }) {
    return PlantingPlan(
      id: id,
      crop: crop,
      bedName: bedName ?? this.bedName,
      sowType: sowType,
      quantity: quantity ?? this.quantity,
      status: status ?? this.status,
      indoorSowDate: indoorSowDate ?? this.indoorSowDate,
      plantDate: plantDate ?? this.plantDate,
      harvestStart: harvestStart ?? this.harvestStart,
      harvestEnd: harvestEnd ?? this.harvestEnd,
      actualSowDate: actualSowDate ?? this.actualSowDate,
      actualPlantDate: actualPlantDate ?? this.actualPlantDate,
      firstHarvestDate: firstHarvestDate ?? this.firstHarvestDate,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'crop_id': crop.id,
      'crop_name': crop.name,
      'bed_name': bedName,
      'sow_type': sowType,
      'quantity': quantity,
      'status': status.name,
      'indoor_sow_date': _isoOrNull(indoorSowDate),
      'plant_date': _iso(plantDate),
      'harvest_start': _iso(harvestStart),
      'harvest_end': _iso(harvestEnd),
      'actual_sow_date': _isoOrNull(actualSowDate),
      'actual_plant_date': _isoOrNull(actualPlantDate),
      'first_harvest_date': _isoOrNull(firstHarvestDate),
      'notes': notes,
    };
  }

  Map<String, dynamic> toSheetJson() {
    return {
      'id': id,
      'crop_id': crop.id,
      'category': crop.category,
      'vegetable': crop.vegetable,
      'variety': crop.variety,
      'sow_type': sowType,
      'indoor_sow_date': _isoOrNull(indoorSowDate) ?? '',
      'plant_date': _iso(plantDate),
      'harvest_start': _iso(harvestStart),
      'harvest_end': _iso(harvestEnd),
      'actual_sow_date': _isoOrNull(actualSowDate) ?? '',
      'actual_plant_date': _isoOrNull(actualPlantDate) ?? '',
      'first_harvest_date': _isoOrNull(firstHarvestDate) ?? '',
      'row_bed': bedName,
      'target_quantity': quantity,
      'status': status.name,
      'notes': notes,
    };
  }

  static PlantingPlan? fromJson(
    Map<String, dynamic> json, {
    required List<Crop> catalog,
  }) {
    final cropId = (json['crop_id'] ?? '').toString();
    final cropName = (json['crop_name'] ?? '').toString();
    final crop = catalog.cast<Crop?>().firstWhere(
          (c) => c!.id == cropId || c.name == cropName,
          orElse: () => null,
        );
    if (crop == null) return null;

    final plantDate = DateTime.tryParse((json['plant_date'] ?? '').toString());
    final harvestStart =
        DateTime.tryParse((json['harvest_start'] ?? '').toString());
    final harvestEnd =
        DateTime.tryParse((json['harvest_end'] ?? '').toString());
    if (plantDate == null || harvestStart == null || harvestEnd == null) {
      return null;
    }

    return PlantingPlan(
      id: (json['id'] ?? '').toString(),
      crop: crop,
      bedName: (json['bed_name'] ?? 'Bed 1').toString(),
      sowType: (json['sow_type'] ?? 'direct').toString(),
      quantity: (json['quantity'] as num?)?.toInt() ?? 20,
      status: _parseStatus((json['status'] ?? 'planned').toString()),
      indoorSowDate:
          DateTime.tryParse((json['indoor_sow_date'] ?? '').toString()),
      plantDate: plantDate,
      harvestStart: harvestStart,
      harvestEnd: harvestEnd,
      actualSowDate:
          DateTime.tryParse((json['actual_sow_date'] ?? '').toString()),
      actualPlantDate:
          DateTime.tryParse((json['actual_plant_date'] ?? '').toString()),
      firstHarvestDate:
          DateTime.tryParse((json['first_harvest_date'] ?? '').toString()),
      notes: (json['notes'] ?? '').toString(),
    );
  }

  /// Parses a row returned from Google Apps Script `Planting Plans` sheet.
  static PlantingPlan? fromSheetRow(
    Map<String, dynamic> row, {
    required List<Crop> catalog,
  }) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = row[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      return '';
    }

    final cropId = pick(['Crop ID', 'crop_id']);
    final category = pick(['Category', 'category']);
    final vegetable = pick(['Vegetable', 'vegetable']);
    final variety = pick(['Variety', 'variety']);

    final crop = catalog.cast<Crop?>().firstWhere(
          (c) =>
              (cropId.isNotEmpty && c!.id == cropId) ||
              (c!.category.toLowerCase() == category.toLowerCase() &&
                  c.variety.toLowerCase() == variety.toLowerCase()) ||
              (category.isNotEmpty &&
                  c.category.toLowerCase() == category.toLowerCase() &&
                  c.vegetable.toLowerCase() == vegetable.toLowerCase()),
          orElse: () => null,
        );
    if (crop == null) return null;

    final plantDate = DateTime.tryParse(
          pick(['Projected Plant Date', 'Planned Plant Date', 'plant_date']),
        ) ??
        DateTime(2026, 5, 15);
    final harvestStart = DateTime.tryParse(
          pick([
            'Projected Harvest Start',
            'Planned Harvest Start',
            'harvest_start',
          ]),
        ) ??
        plantDate.add(Duration(days: crop.dtm));
    final harvestEnd = DateTime.tryParse(pick(['Harvest End', 'harvest_end'])) ??
        harvestStart.add(const Duration(days: 21));

    return PlantingPlan(
      id: pick(['Plan ID', 'id']).isNotEmpty
          ? pick(['Plan ID', 'id'])
          : '${DateTime.now().microsecondsSinceEpoch}',
      crop: crop,
      bedName: pick(['Bed/Row', 'row_bed']).isNotEmpty
          ? pick(['Bed/Row', 'row_bed'])
          : 'Bed 1',
      sowType: pick(['Sow Type', 'sow_type']).isNotEmpty
          ? pick(['Sow Type', 'sow_type'])
          : 'direct',
      quantity: int.tryParse(pick(['Target Qty', 'target_quantity'])) ?? 20,
      status: _parseStatus(pick(['Status', 'status'])),
      indoorSowDate: DateTime.tryParse(
        pick(['Projected Indoor Sow', 'Planned Indoor Sow', 'indoor_sow_date']),
      ),
      plantDate: plantDate,
      harvestStart: harvestStart,
      harvestEnd: harvestEnd,
      actualSowDate: DateTime.tryParse(pick(['Actual Sow Date'])),
      actualPlantDate: DateTime.tryParse(pick(['Actual Plant Date'])),
      firstHarvestDate: DateTime.tryParse(pick(['First Harvest Date'])),
      notes: pick(['Notes', 'notes']),
    );
  }

  static PlanStatus _parseStatus(String raw) {
    final normalized = raw.trim().toLowerCase();
    return PlanStatus.values.firstWhere(
      (s) => s.name == normalized || s.label.toLowerCase() == normalized,
      orElse: () => PlanStatus.planned,
    );
  }

  static String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String? _isoOrNull(DateTime? d) => d == null ? null : _iso(d);
}
