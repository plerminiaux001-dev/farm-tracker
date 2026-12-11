/// Represents a crop variety with agronomic defaults from `assets/crops.json`.
class Crop {
  const Crop({
    required this.id,
    required this.category,
    required this.vegetable,
    required this.variety,
    required this.name,
    required this.shortName,
    required this.sowMethod,
    required this.dtm,
    required this.spacingIn,
    required this.rowSpacingIn,
    required this.frostHardy,
    this.indoorWeeks,
    this.transplantWeeks,
    this.directSowWeeks,
  });

  final String id;
  final String category;
  final String vegetable;
  final String variety;
  final String name;
  final String shortName;
  final String sowMethod; // 'indoor', 'direct', 'both', 'perennial'
  final int? indoorWeeks;
  final int? transplantWeeks;
  final int? directSowWeeks;
  final int dtm;
  final int spacingIn;
  final int rowSpacingIn;
  final bool frostHardy;

  factory Crop.fromJson(Map<String, dynamic> json) {
    return Crop(
      id: (json['id'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      vegetable: (json['vegetable'] ?? '').toString(),
      variety: (json['variety'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      shortName: (json['short_name'] ?? '').toString(),
      sowMethod: (json['sow_method'] ?? 'direct').toString(),
      indoorWeeks: (json['indoor_weeks'] as num?)?.toInt(),
      transplantWeeks: (json['transplant_weeks'] as num?)?.toInt(),
      directSowWeeks: (json['direct_sow_weeks'] as num?)?.toInt(),
      dtm: (json['dtm'] as num?)?.toInt() ?? 60,
      spacingIn: (json['spacing_in'] as num?)?.toInt() ?? 12,
      rowSpacingIn: (json['row_spacing_in'] as num?)?.toInt() ?? 18,
      frostHardy: json['frost_hardy'] == true,
    );
  }

  /// Default rows per bed based on in-row spacing (mirrors web app logic).
  int get defaultRowsPerBed {
    if (spacingIn <= 4) return 3;
    if (spacingIn <= 14) return 2;
    return 1;
  }

  /// Returns whether this crop defaults to indoor sowing.
  bool get defaultsToIndoor =>
      sowMethod == 'indoor' || (sowMethod == 'both' && indoorWeeks != null);

  Crop copyWith({
    String? id,
    String? category,
    String? vegetable,
    String? variety,
    String? name,
    String? shortName,
    String? sowMethod,
    int? indoorWeeks,
    int? transplantWeeks,
    int? directSowWeeks,
    int? dtm,
    int? spacingIn,
    int? rowSpacingIn,
    bool? frostHardy,
  }) {
    return Crop(
      id: id ?? this.id,
      category: category ?? this.category,
      vegetable: vegetable ?? this.vegetable,
      variety: variety ?? this.variety,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      sowMethod: sowMethod ?? this.sowMethod,
      indoorWeeks: indoorWeeks ?? this.indoorWeeks,
      transplantWeeks: transplantWeeks ?? this.transplantWeeks,
      directSowWeeks: directSowWeeks ?? this.directSowWeeks,
      dtm: dtm ?? this.dtm,
      spacingIn: spacingIn ?? this.spacingIn,
      rowSpacingIn: rowSpacingIn ?? this.rowSpacingIn,
      frostHardy: frostHardy ?? this.frostHardy,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'category': category,
      'vegetable': vegetable,
      'variety': variety,
      'name': name,
      'short_name': shortName,
      'sow_method': sowMethod,
      'indoor_weeks': indoorWeeks,
      'transplant_weeks': transplantWeeks,
      'direct_sow_weeks': directSowWeeks,
      'dtm': dtm,
      'spacing_in': spacingIn,
      'row_spacing_in': rowSpacingIn,
      'frost_hardy': frostHardy,
    };
  }

  Map<String, dynamic> toSheetJson() {
    return {
      'id': id,
      'category': category,
      'vegetable': vegetable,
      'variety': variety,
      'pos_description': variety,
      'sow_method': sowMethod,
      'dtm': dtm,
      'spacing_in': spacingIn,
    };
  }
}
