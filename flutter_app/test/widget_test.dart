import 'package:farm_tracker/main.dart';
import 'package:farm_tracker/models/crop.dart';
import 'package:farm_tracker/services/planting_engine.dart';
import 'package:farm_tracker/state/farm_store.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
