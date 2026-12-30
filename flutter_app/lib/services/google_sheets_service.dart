import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/crop.dart';
import '../models/garden_bed.dart';
import '../models/planting_plan.dart';

class SheetsFetchResult {
  const SheetsFetchResult({
    required this.crops,
    required this.plans,
    required this.beds,
    required this.hasBedsTab,
    required this.settings,
    required this.remoteCropCount,
  });

  final List<Crop> crops;
  final List<PlantingPlan> plans;
  final List<GardenBed> beds;
  final bool hasBedsTab;
  final Map<String, String> settings;
  final int remoteCropCount;
}

/// Syncs planting plans, beds, and settings with the deployed Google Apps Script Web App.
class GoogleSheetsService {
  static const defaultGasUrl =
      'https://script.google.com/macros/s/AKfycbyLKecCYPovUPM_n_eVksbdfvhJoUBCCTMOTuB0R_RpRX96R-PragQHUC2Q-h94lFz8eg/exec';

  static Future<SheetsFetchResult> fetchAll({
    required String gasUrl,
    required List<Crop> catalog,
  }) async {
    final uri = Uri.parse(gasUrl.trim());
    final response = await http.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode} from Google Sheets');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['status'] != 'success') {
      throw Exception(decoded['message'] ?? 'Google Sheets returned error');
    }

    final data = decoded['data'] as Map<String, dynamic>? ?? {};
    final rawPlans = (data['plans'] as List<dynamic>?) ?? const [];
    final rawCrops = (data['crops'] as List<dynamic>?) ?? const [];
    final hasBedsTab = data.containsKey('beds');
    final rawBeds = (data['beds'] as List<dynamic>?) ?? const [];
    final rawSettings = (data['settings'] as List<dynamic>?) ?? const [];

    final parsedCrops = <Crop>[];
    for (final item in rawCrops) {
      if (item is Map<String, dynamic>) {
        final crop = Crop.fromSheetRow(item);
        if (crop != null) parsedCrops.add(crop);
      }
    }
    final mergedCatalog = <Crop>[...catalog, ...parsedCrops];

    final parsedPlans = <PlantingPlan>[];
    for (final item in rawPlans) {
      if (item is Map<String, dynamic>) {
        final plan = PlantingPlan.fromSheetRow(item, catalog: mergedCatalog);
        if (plan != null) parsedPlans.add(plan);
      }
    }

    final parsedBeds = <GardenBed>[];
    for (final item in rawBeds) {
      if (item is Map<String, dynamic>) {
        final bed = GardenBed.fromSheetRow(item);
        if (bed.name.isNotEmpty) parsedBeds.add(bed);
      }
    }

    final parsedSettings = <String, String>{};
    for (final item in rawSettings) {
      if (item is Map<String, dynamic>) {
        final key = (item['key'] ?? '').toString().trim();
        final value = (item['value'] ?? '').toString().trim();
        if (key.isNotEmpty && value.isNotEmpty) {
          parsedSettings[key] = value;
        }
      }
    }

    return SheetsFetchResult(
      crops: parsedCrops,
      plans: parsedPlans,
      beds: parsedBeds,
      hasBedsTab: hasBedsTab,
      settings: parsedSettings,
      remoteCropCount: rawCrops.length,
    );
  }

  static Future<void> pushPlans({
    required String gasUrl,
    required List<PlantingPlan> plans,
    List<Crop> crops = const [],
    List<GardenBed> beds = const [],
    Map<String, String> settings = const {},
  }) async {
    final uri = Uri.parse(gasUrl.trim());
    final payload = {
      'action': 'syncBulk',
      if (crops.isNotEmpty)
        'crops': crops.map((c) => c.toSheetJson()).toList(),
      'plans': plans.map((p) => p.toSheetJson()).toList(),
      'beds': beds.map((b) => b.toSheetJson()).toList(),
      if (settings.isNotEmpty) 'settings': settings,
      'logs': const <Map<String, dynamic>>[],
    };

    // Use text/plain to avoid CORS preflight on Google Apps Script Web Apps;
    // GAS still reads the JSON body via e.postData.contents.
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'text/plain; charset=utf-8'},
      body: jsonEncode(payload),
    );

    if (response.statusCode >= 400) {
      throw Exception('HTTP ${response.statusCode} syncing to Google Sheets');
    }
  }
}
