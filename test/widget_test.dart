import 'package:flutter_test/flutter_test.dart';
import 'package:math_showcase/main.dart';

void main() {
  testWidgets('home shows the five chapters', (tester) async {
    await tester.pumpWidget(const FractalApp());
    expect(find.text('fractals'), findsOneWidget);
    expect(find.text('chaos game'), findsOneWidget);
    expect(find.text('newton'), findsOneWidget);
  });
}
