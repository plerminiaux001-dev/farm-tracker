import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/crop.dart';
import '../models/garden_bed.dart';
import '../models/planting_plan.dart';
import '../services/google_sheets_service.dart';
import '../services/planting_engine.dart';

enum PlanSort {
  startDate('Start Date'),
  harvestDate('Harvest Date'),
  cropName('Crop (A-Z)'),
  bedName('Bed');

  const PlanSort(this.label);
  final String label;
}

/// Central reactive store for Farm Tracker's catalog, beds, plans, and Sheets sync.
class FarmStore extends ChangeNotifier {
  FarmStore({
    DateTime? springFrost,
    DateTime? fallFrost,
    String? gasUrl,
  })  : _springFrost = springFrost ?? DateTime(2027, 5, 15),
        _fallFrost = fallFrost ?? DateTime(2027, 10, 15),
        _gasUrl = gasUrl ?? GoogleSheetsService.defaultGasUrl;

  static const _plansKey = 'ft_flutter_plans_2027';
  static const _bedsKey = 'ft_flutter_beds';
  static const _cropsKey = 'ft_flutter_crops';
  static const _gasUrlKey = 'ft_flutter_gas_url';

  DateTime _springFrost;
  DateTime _fallFrost;
  String _gasUrl;
  List<Crop> _crops = [];
  bool _isLoaded = false;
  bool _isSyncing = false;
  bool _persistenceEnabled = false;
  String? _loadError;

  final List<GardenBed> _beds = [
    const GardenBed(name: 'Bed 1', lengthFt: 50),
    const GardenBed(name: 'Bed 2', lengthFt: 50),
    const GardenBed(name: 'Bed 3', lengthFt: 50),
    const GardenBed(name: 'Bed 4', lengthFt: 50),
    const GardenBed(name: 'Bed 5', lengthFt: 50),
    const GardenBed(name: 'Bed 6', lengthFt: 50),
    const GardenBed(name: 'Bed 7', lengthFt: 50),
    const GardenBed(name: 'Bed 8', lengthFt: 50),
    const GardenBed(name: 'Greenhouse 1', lengthFt: 40),
    const GardenBed(name: 'Greenhouse 2', lengthFt: 40),
    const GardenBed(name: 'Row A', lengthFt: 100),
    const GardenBed(name: 'Row B', lengthFt: 100),
    const GardenBed(name: 'Row C', lengthFt: 100),
  ];

  final List<PlantingPlan> _plans = [];
  PlanSort _sort = PlanSort.startDate;

  DateTime get springFrost => _springFrost;
  DateTime get fallFrost => _fallFrost;
  String get gasUrl => _gasUrl;
  List<Crop> get crops => List.unmodifiable(_crops);
  List<GardenBed> get beds => List.unmodifiable(_beds);
  List<PlantingPlan> get plans => _sortedPlans();
  bool get isLoaded => _isLoaded;
  bool get isSyncing => _isSyncing;
  String? get loadError => _loadError;
  PlanSort get sort => _sort;

  List<String> get categories {
    final cats = _crops.map((c) => c.category).toSet().toList()..sort();
    return ['All', ...cats];
  }

  /// Loads `assets/crops.json`, restores local state, and pulls from Google Sheets.
  Future<void> loadCatalog() async {
    _persistenceEnabled = true;
    try {
      final raw = await rootBundle.loadString('assets/crops.json');
      final decoded = jsonDecode(raw) as List<dynamic>;
      _crops =
          decoded.map((e) => Crop.fromJson(e as Map<String, dynamic>)).toList();

      await _restoreLocal();
      _loadError = null;
      _isLoaded = true;
      notifyListeners();

      // Try pulling latest plans from Google Sheets in the background
      await pullFromSheets(silent: true);
    } catch (e) {
      _loadError = e.toString();
      _isLoaded = true;
      notifyListeners();
    }
  }

  /// Populates crops directly (used in unit/widget tests).
  void loadFromCropsList(List<Crop> loadedCrops) {
    _crops = loadedCrops;
    _loadError = null;
    _isLoaded = true;
    if (_plans.isEmpty && _crops.isNotEmpty) {
      _seedStarterPlans();
    }
    notifyListeners();
  }

  Future<void> _restoreLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_gasUrlKey);
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      _gasUrl = savedUrl.trim();
    }

    final savedCrops = prefs.getString(_cropsKey);
    if (savedCrops != null) {
      final decoded = jsonDecode(savedCrops) as List<dynamic>;
      if (decoded.isNotEmpty) {
        _crops = decoded
            .map((e) => Crop.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    }

    final savedBeds = prefs.getString(_bedsKey);
    if (savedBeds != null) {
      final decoded = jsonDecode(savedBeds) as List<dynamic>;
      if (decoded.isNotEmpty) {
        _beds
          ..clear()
          ..addAll(
            decoded.map((e) => GardenBed.fromJson(e as Map<String, dynamic>)),
          );
      }
    }

    final savedPlans = prefs.getString(_plansKey);
    if (savedPlans != null) {
      final decoded = jsonDecode(savedPlans) as List<dynamic>;
      _plans.clear();
      for (final item in decoded) {
        final plan = PlantingPlan.fromJson(
          item as Map<String, dynamic>,
          catalog: _crops,
        );
        if (plan != null) _plans.add(plan);
      }
    }

    if (_plans.isEmpty && _crops.isNotEmpty) {
      _seedStarterPlans();
      await _saveLocal();
    }
  }

  Future<void> _saveLocal() async {
    if (!_persistenceEnabled) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gasUrlKey, _gasUrl);
    await prefs.setString(
      _cropsKey,
      jsonEncode(_crops.map((c) => c.toJson()).toList()),
    );
    await prefs.setString(
      _bedsKey,
      jsonEncode(_beds.map((b) => b.toJson()).toList()),
    );
    await prefs.setString(
      _plansKey,
      jsonEncode(_plans.map((p) => p.toJson()).toList()),
    );
  }

  Future<String> pullFromSheets({bool silent = false}) async {
    if (_gasUrl.trim().isEmpty) return 'Google Sheets URL is empty';
    _isSyncing = true;
    notifyListeners();
    try {
      final result = await GoogleSheetsService.fetchAll(
        gasUrl: _gasUrl,
        catalog: _crops,
      );
      if (result.plans.isNotEmpty) {
        _plans
          ..clear()
          ..addAll(result.plans);
        // Ensure any bed referenced in the sheet exists locally
        for (final p in _plans) {
          if (!_beds.any((b) => b.name == p.bedName)) {
            _beds.add(GardenBed(name: p.bedName));
          }
        }
        await _saveLocal();
      }
      return 'Pulled ${result.plans.length} plans from Google Sheets';
    } catch (e) {
      if (!silent) rethrow;
      return 'Sheets pull skipped: $e';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<String> pushToSheets() async {
    if (_gasUrl.trim().isEmpty) {
      throw Exception('Google Sheets URL is empty');
    }
    _isSyncing = true;
    notifyListeners();
    try {
      await GoogleSheetsService.pushPlans(
        gasUrl: _gasUrl,
        plans: _plans,
        crops: _crops,
      );
      return 'Synced ${_plans.length} plans & ${_crops.length} crops to Google Sheets';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> setGasUrl(String url) async {
    _gasUrl = url.trim();
    await _saveLocal();
    notifyListeners();
  }

  void _seedStarterPlans() {
    final samples = <String, String>{
      'Tomato': 'Bed 1',
      'Lettuce': 'Greenhouse 1',
      'Carrots': 'Bed 2',
      'Peppers': 'Bed 3',
    };
    for (final entry in samples.entries) {
      final match = _crops.where(
        (c) => c.category.toLowerCase() == entry.key.toLowerCase(),
      );
      if (match.isNotEmpty) {
        addPlan(crop: match.first, bedName: entry.value, notify: false);
      }
    }
  }

  void setSort(PlanSort sort) {
    _sort = sort;
    notifyListeners();
  }

  void updateFrostDates({
    required DateTime springFrost,
    required DateTime fallFrost,
    bool recalculatePlanned = true,
  }) {
    _springFrost = springFrost;
    _fallFrost = fallFrost;

    if (recalculatePlanned) {
      for (var i = 0; i < _plans.length; i++) {
        final plan = _plans[i];
        if (plan.status == PlanStatus.planned) {
          final dates = PlantingEngine.calculateDates(
            crop: plan.crop,
            springFrost: _springFrost,
            overrideMethod: plan.sowType,
          );
          _plans[i] = plan.copyWith(
            indoorSowDate: dates.indoorSowDate,
            plantDate: dates.plantDate,
            harvestStart: dates.harvestStart,
            harvestEnd: dates.harvestEnd,
          );
        }
      }
    }
    _saveLocal();
    notifyListeners();
  }

  void addPlan({
    required Crop crop,
    required String bedName,
    String? overrideMethod,
    DateTime? customSowDate,
    DateTime? customPlantDate,
    int? quantity,
    bool notify = true,
  }) {
    final method = overrideMethod ??
        (crop.sowMethod == 'direct'
            ? 'direct'
            : (crop.defaultsToIndoor ? 'indoor' : 'direct'));

    final dates = customSowDate != null
        ? PlantingEngine.calculateFromSowDate(
            crop: crop,
            sowDate: customSowDate,
            method: method,
          )
        : customPlantDate != null
            ? PlantingEngine.calculateFromPlantDate(
                crop: crop,
                plantDate: customPlantDate,
                method: method,
              )
            : PlantingEngine.calculateDates(
                crop: crop,
                springFrost: _springFrost,
                overrideMethod: method,
              );

    final bed = _beds.firstWhere(
      (b) => b.name == bedName,
      orElse: () => GardenBed(name: bedName),
    );
    final defaultQty = bed.maxPlants(
      spacingIn: crop.spacingIn,
      rowsPerBed: crop.defaultRowsPerBed,
    );

    final plan = PlantingPlan(
      id: '${DateTime.now().microsecondsSinceEpoch}_${_plans.length}',
      crop: crop,
      bedName: bedName,
      sowType: dates.method,
      quantity: quantity ?? (defaultQty > 0 ? defaultQty : 20),
      status: PlanStatus.planned,
      indoorSowDate: dates.indoorSowDate,
      plantDate: dates.plantDate,
      harvestStart: dates.harvestStart,
      harvestEnd: dates.harvestEnd,
    );

    _plans.add(plan);
    _saveLocal();
    if (notify) notifyListeners();
  }

  void advancePlanStatus(String planId) {
    final index = _plans.indexWhere((p) => p.id == planId);
    if (index == -1) return;
    final plan = _plans[index];
    final now = DateTime.now();

    final PlanStatus nextStatus;
    switch (plan.status) {
      case PlanStatus.planned:
        nextStatus =
            plan.sowType == 'indoor' ? PlanStatus.sown : PlanStatus.planted;
      case PlanStatus.sown:
        nextStatus = PlanStatus.planted;
      case PlanStatus.planted:
        nextStatus = PlanStatus.harvesting;
      case PlanStatus.harvesting:
        nextStatus = PlanStatus.finished;
      case PlanStatus.finished:
        return;
    }

    _plans[index] = plan.copyWith(
      status: nextStatus,
      actualSowDate: nextStatus == PlanStatus.sown ? now : plan.actualSowDate,
      actualPlantDate:
          nextStatus == PlanStatus.planted ? now : plan.actualPlantDate,
      firstHarvestDate:
          nextStatus == PlanStatus.harvesting ? now : plan.firstHarvestDate,
    );
    _saveLocal();
    notifyListeners();
  }

  void removePlan(String planId) {
    _plans.removeWhere((p) => p.id == planId);
    _saveLocal();
    notifyListeners();
  }

  void updatePlan(PlantingPlan updated) {
    final index = _plans.indexWhere((p) => p.id == updated.id);
    if (index == -1) return;
    _plans[index] = updated;
    _saveLocal();
    notifyListeners();
  }

  void addCrop(Crop crop) {
    _crops.insert(0, crop);
    _saveLocal();
    notifyListeners();
  }

  void updateCrop(Crop updated) {
    final index = _crops.indexWhere((c) => c.id == updated.id);
    if (index == -1) return;
    _crops[index] = updated;
    _saveLocal();
    notifyListeners();
  }

  void deleteCrop(String cropId) {
    _crops.removeWhere((c) => c.id == cropId);
    _saveLocal();
    notifyListeners();
  }

  void addBed(String name, {int lengthFt = 50}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (_beds.any((b) => b.name.toLowerCase() == trimmed.toLowerCase())) return;
    _beds.add(GardenBed(name: trimmed, lengthFt: lengthFt));
    _saveLocal();
    notifyListeners();
  }

  void updateBed({
    required String oldName,
    required String newName,
    required int lengthFt,
  }) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final index = _beds.indexWhere((b) => b.name == oldName);
    if (index == -1) return;

    _beds[index] = GardenBed(name: trimmed, lengthFt: lengthFt);
    if (oldName != trimmed) {
      for (var i = 0; i < _plans.length; i++) {
        if (_plans[i].bedName == oldName) {
          _plans[i] = _plans[i].copyWith(bedName: trimmed);
        }
      }
    }
    _saveLocal();
    notifyListeners();
  }

  void removeBed(String name) {
    _beds.removeWhere((b) => b.name == name);
    _saveLocal();
    notifyListeners();
  }

  List<PlantingPlan> plansForBed(String bedName) {
    return _plans.where((p) => p.bedName == bedName).toList();
  }

  List<PlantingPlan> _sortedPlans() {
    final copy = List<PlantingPlan>.from(_plans);
    copy.sort((a, b) {
      switch (_sort) {
        case PlanSort.startDate:
          return a.earliestStartDate.compareTo(b.earliestStartDate);
        case PlanSort.harvestDate:
          return a.harvestStart.compareTo(b.harvestStart);
        case PlanSort.cropName:
          return a.crop.name.compareTo(b.crop.name);
        case PlanSort.bedName:
          return a.bedName.compareTo(b.bedName);
      }
    });
    return List.unmodifiable(copy);
  }
}
