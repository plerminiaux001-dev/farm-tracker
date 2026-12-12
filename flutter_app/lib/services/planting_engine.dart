import '../models/crop.dart';

/// Calculated milestone dates for a crop planting.
class CalculatedDates {
  const CalculatedDates({
    required this.method,
    required this.plantDate,
    required this.harvestStart,
    required this.harvestEnd,
    this.indoorSowDate,
  });

  final String method; // 'indoor' or 'direct'
  final DateTime? indoorSowDate;
  final DateTime plantDate;
  final DateTime harvestStart;
  final DateTime harvestEnd;
}

/// Calculates indoor sow, plant-out, and harvest dates relative to frost dates.
class PlantingEngine {
  static CalculatedDates calculateDates({
    required Crop crop,
    required DateTime springFrost,
    String? overrideMethod,
  }) {
    final method = overrideMethod ??
        (crop.sowMethod == 'direct'
            ? 'direct'
            : (crop.defaultsToIndoor ? 'indoor' : 'direct'));

    final dtm = crop.dtm > 0 ? crop.dtm : 60;

    DateTime? indoorSowDate;
    late final DateTime plantDate;

    if (method == 'indoor') {
      final transplantOffsetDays = (crop.transplantWeeks ?? 0) * 7;
      plantDate = springFrost.add(Duration(days: transplantOffsetDays));

      final indoorLeadDays = (crop.indoorWeeks ?? 6) * 7;
      indoorSowDate = plantDate.subtract(Duration(days: indoorLeadDays));
    } else {
      final directOffsetDays =
          (crop.directSowWeeks ?? crop.transplantWeeks ?? 0) * 7;
      plantDate = springFrost.add(Duration(days: directOffsetDays));
      indoorSowDate = null;
    }

    final harvestStart = plantDate.add(Duration(days: dtm));
    final harvestEnd = harvestStart.add(const Duration(days: 21));

    return CalculatedDates(
      method: method,
      indoorSowDate: indoorSowDate,
      plantDate: plantDate,
      harvestStart: harvestStart,
      harvestEnd: harvestEnd,
    );
  }

  /// Calculates indoor sow and harvest dates from a user-chosen plant-out date.
  static CalculatedDates calculateFromPlantDate({
    required Crop crop,
    required DateTime plantDate,
    required String method,
  }) {
    final dtm = crop.dtm > 0 ? crop.dtm : 60;
    final indoorSowDate = method == 'indoor'
        ? plantDate.subtract(Duration(days: (crop.indoorWeeks ?? 6) * 7))
        : null;
    final harvestStart = plantDate.add(Duration(days: dtm));
    final harvestEnd = harvestStart.add(const Duration(days: 21));

    return CalculatedDates(
      method: method,
      indoorSowDate: indoorSowDate,
      plantDate: plantDate,
      harvestStart: harvestStart,
      harvestEnd: harvestEnd,
    );
  }

  /// Calculates plant-out and harvest dates from a user-chosen sow date.
  static CalculatedDates calculateFromSowDate({
    required Crop crop,
    required DateTime sowDate,
    required String method,
  }) {
    final dtm = crop.dtm > 0 ? crop.dtm : 60;
    final DateTime? indoorSowDate = method == 'indoor' ? sowDate : null;
    final DateTime plantDate = method == 'indoor'
        ? sowDate.add(Duration(days: (crop.indoorWeeks ?? 6) * 7))
        : sowDate;
    final harvestStart = plantDate.add(Duration(days: dtm));
    final harvestEnd = harvestStart.add(const Duration(days: 21));

    return CalculatedDates(
      method: method,
      indoorSowDate: indoorSowDate,
      plantDate: plantDate,
      harvestStart: harvestStart,
      harvestEnd: harvestEnd,
    );
  }
}
