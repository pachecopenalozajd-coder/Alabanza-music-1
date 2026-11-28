import 'package:flutter_test/flutter_test.dart';
import 'package:alabanza_music/main.dart';

void main() {
  testWidgets('Alabanza Music opens the home screen', (tester) async {
    await tester.pumpWidget(const AlabanzaApp());

    expect(find.text('La música que une\na la iglesia.'), findsOneWidget);
    expect(find.text('Canciones populares'), findsOneWidget);
    expect(find.text('Buscar'), findsOneWidget);
  });
}
