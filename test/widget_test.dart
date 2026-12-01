import 'package:flutter_test/flutter_test.dart';
import 'package:stra/main.dart';

void main() {
  testWidgets('STRA shows private sign-in screen', (tester) async {
    await tester.pumpWidget(const AlabanzaApp());

    expect(find.text('STRA'), findsOneWidget);
    expect(find.text('Tu biblioteca privada de canciones, acordes y repertorios.'), findsOneWidget);
    expect(find.text('Entrar a mi biblioteca'), findsOneWidget);
  });
}
