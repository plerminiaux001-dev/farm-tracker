import 'dart:convert';

import 'package:farm_tracker/main.dart';
import 'package:farm_tracker/models/crop.dart';
import 'package:farm_tracker/models/garden_bed.dart';
import 'package:farm_tracker/services/planting_engine.dart';
import 'package:farm_tracker/services/update_service.dart';
import 'package:farm_tracker/state/farm_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('PlantingEngine calculates indoor sow and harvest dates', () {
    const tomato = Crop(
      id: 't1',
      category: 'Tomato',
      vegetable: 'Heirloom',
      variety: 'Cherokee Purple',
      name: 'Tomato - Heirloom (Cherokee Purple)',
      shortName: 'Heirloom (Cherokee Purple)',
      sowMethod: 'indoor',
      indoorWeeks: 6,
      transplantWeeks: 1,
      dtm: 80,
      spacingIn: 24,
      rowSpacingIn: 48,
      frostHardy: false,
    );

    final springFrost = DateTime(2027, 5, 15);
    final dates = PlantingEngine.calculateDates(
      crop: tomato,
      springFrost: springFrost,
    );

    expect(dates.method, 'indoor');
    expect(dates.indoorSowDate, DateTime(2027, 4, 10));
    expect(dates.plantDate, DateTime(2027, 5, 22));
    expect(dates.harvestStart, DateTime(2027, 8, 10));
    expect(dates.harvestEnd, DateTime(2027, 8, 31));
  });

  testWidgets('FarmTrackerApp renders Dashboard, Schedule, Gantt, and Crops',
      (tester) async {
    final store = FarmStore();
    const tomato = Crop(
      id: '1',
      category: 'Tomato',
      vegetable: 'Cherry',
      variety: 'Sungold',
      name: 'Tomato - Cherry (Sungold)',
      shortName: 'Cherry (Sungold)',
      sowMethod: 'indoor',
      indoorWeeks: 6,
      transplantWeeks: 1,
      dtm: 65,
      spacingIn: 24,
      rowSpacingIn: 48,
      frostHardy: false,
    );
    store.loadFromCropsList(const [tomato]);
    store.addPlan(crop: tomato, bedName: 'Bed 1');

    await tester.pumpWidget(FarmTrackerApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('LOV FARMS'), findsOneWidget);
    expect(find.text('Up Next'), findsOneWidget);

    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Tomato - Cherry (Sungold)'), findsOneWidget);

    await tester.tap(find.text('12-Mo Gantt'));
    await tester.pumpAndSettle();
    expect(find.text('Indoor Sow'), findsOneWidget);

    await tester.tap(find.text('Crops'));
    await tester.pumpAndSettle();
    expect(find.text('Plant'), findsOneWidget);
  });

  testWidgets('Planting a crop from Crops tab adds it to Schedule on phone size',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = FarmStore();
    const tomato = Crop(
      id: '1',
      category: 'Tomatoes',
      vegetable: 'Cherry',
      variety: 'Sungold',
      name: 'Tomato - Cherry (Sungold)',
      shortName: 'Cherry (Sungold)',
      sowMethod: 'indoor',
      indoorWeeks: 6,
      transplantWeeks: 1,
      dtm: 65,
      spacingIn: 24,
      rowSpacingIn: 48,
      frostHardy: false,
    );
    store.loadFromCropsList(const [tomato]);

    await tester.pumpWidget(FarmTrackerApp(store: store));
    await tester.pumpAndSettle();

    // Tap "Plan First Crop" on empty dashboard
    await tester.tap(find.text('Plan First Crop'));
    await tester.pumpAndSettle();

    // Tap "Plant" on the crop tile
    await tester.tap(find.text('Plant'));
    await tester.pumpAndSettle();

    // Tap "Add to Schedule" in the dialog
    await tester.tap(find.text('Add to Schedule'));
    await tester.pumpAndSettle();

    expect(store.plans.length, 1);
    expect(find.text('Added Cherry (Sungold) to Bed 1'), findsOneWidget);
  });

  testWidgets('Settings gear icon opens Settings and updates planning year',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = FarmStore();
    store.loadFromCropsList(const []);

    await tester.pumpWidget(FarmTrackerApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('ESTD. 2015 · 2027 PLANNER'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Planning Year & Frost Dates'), findsOneWidget);
    expect(find.text('Garden Bed Defaults'), findsOneWidget);

    await tester.tap(find.text('2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2028').last);
    await tester.pumpAndSettle();

    expect(store.planningYear, 2028);
    expect(store.springFrost.year, 2028);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('ESTD. 2015 · 2028 PLANNER'), findsOneWidget);
  });

  test('GardenBed.fromSheetRow parses sheet columns', () {
    final bed = GardenBed.fromSheetRow({
      'name': 'High Tunnel 1',
      'length__ft_': 96,
    });
    expect(bed.name, 'High Tunnel 1');
    expect(bed.lengthFt, 96);
  });

  test('UpdateService detects newer and up-to-date builds', () async {
    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'build': 15,
          'apkUrl': 'https://example.com/LOV-FARMS-Tracker.apk',
        }),
        200,
      );
    });

    final updateAvailable = await UpdateService.checkForUpdate(
      client: mockClient,
      overrideCurrentBuild: 12,
    );
    expect(updateAvailable.hasUpdate, isTrue);
    expect(updateAvailable.latestBuild, 15);
    expect(
      updateAvailable.apkUrl,
      'https://example.com/LOV-FARMS-Tracker.apk',
    );

    final upToDate = await UpdateService.checkForUpdate(
      client: mockClient,
      overrideCurrentBuild: 15,
    );
    expect(upToDate.hasUpdate, isFalse);
  });
}
