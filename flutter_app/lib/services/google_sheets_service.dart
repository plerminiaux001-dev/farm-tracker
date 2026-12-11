import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/crop.dart';
import '../models/planting_plan.dart';

class SheetsFetchResult {
  const SheetsFetchResult({
    required this.plans,
    required this.remoteCropCount,
  });

  final List<PlantingPlan> plans;
  final int remoteCropCount;
}

/// Syncs planting plans with the deployed Google Apps Script Web App.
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

    final parsedPlans = <PlantingPlan>[];
    for (final item in rawPlans) {
      if (item is Map<String, dynamic>) {
        final plan = PlantingPlan.fromSheetRow(item, catalog: catalog);
        if (plan != null) parsedPlans.add(plan);
      }
    }

    return SheetsFetchResult(
      plans: parsedPlans,
      remoteCropCount: rawCrops.length,
    );
  }

  static Future<void> pushPlans({
    required String gasUrl,
    required List<PlantingPlan> plans,
    List<Crop> crops = const [],
  }) async {
    final uri = Uri.parse(gasUrl.trim());
    final payload = {
      'action': 'syncBulk',
      if (crops.isNotEmpty)
        'crops': crops.map((c) => c.toSheetJson()).toList(),
      'plans': plans.map((p) => p.toSheetJson()).toList(),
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
