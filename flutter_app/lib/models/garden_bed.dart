/// Represents a garden bed or field row with optional length metadata.
class GardenBed {
  const GardenBed({
    required this.name,
    this.lengthFt = 50,
  });

  final String name;
  final int lengthFt;

  GardenBed copyWith({String? name, int? lengthFt}) {
    return GardenBed(
      name: name ?? this.name,
      lengthFt: lengthFt ?? this.lengthFt,
    );
  }

  Map<String, dynamic> toJson() => {'name': name, 'lengthFt': lengthFt};

  Map<String, dynamic> toSheetJson() => {'name': name, 'length_ft': lengthFt};

  factory GardenBed.fromJson(Map<String, dynamic> json) {
    return GardenBed(
      name: (json['name'] ?? '').toString(),
      lengthFt: (json['lengthFt'] as num?)?.toInt() ?? 50,
    );
  }

  factory GardenBed.fromSheetRow(Map<String, dynamic> row) {
    final rawLen =
        row['length__ft_'] ?? row['length_ft'] ?? row['length'] ?? 50;
    final parsedLen =
        rawLen is num ? rawLen.toInt() : int.tryParse(rawLen.toString()) ?? 50;
    return GardenBed(
      name: (row['name'] ?? row['bed_name'] ?? '').toString().trim(),
      lengthFt: parsedLen > 0 ? parsedLen : 50,
    );
  }

  /// Calculates maximum plants for this bed given spacing and rows per bed.
  int maxPlants({required int spacingIn, required int rowsPerBed}) {
    if (lengthFt <= 0) return 0;
    final safeSpacing = spacingIn < 1 ? 12 : spacingIn;
    final safeRows = rowsPerBed < 1 ? 1 : rowsPerBed;
    final plantsPerRow = (lengthFt * 12) ~/ safeSpacing;
    return plantsPerRow * safeRows;
  }
}
