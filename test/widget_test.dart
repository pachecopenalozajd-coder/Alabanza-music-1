import 'package:flutter_test/flutter_test.dart';
import 'package:stra/main.dart';

void main() {
  testWidgets('STRA shows private sign-in screen', (tester) async {
    await tester.pumpWidget(const AlabanzaApp());

    expect(find.text('STRA'), findsOneWidget);
    expect(find.text('Tu biblioteca privada de canciones, acordes y repertorios.'), findsOneWidget);
    expect(find.text('Entrar a mi biblioteca'), findsOneWidget);
  });

  group('hasIntegratedChordSheet', () {
    test('accepts lyrics with inline chords', () {
      expect(hasIntegratedChordSheet('[G]Amazing grace, how [D]sweet the sound'), isTrue);
    });

    test('rejects chord progression without lyrics', () {
      expect(hasIntegratedChordSheet('[G] [D] [Em] [C]'), isFalse);
    });

    test('accepts chord-only lines placed above lyrics', () {
      expect(
        hasIntegratedChordSheet('G  D  Em  C\\nAmazing grace, how sweet the sound'),
        isTrue,
      );
    });

    test('rejects lyrics without chord markers', () {
      expect(hasIntegratedChordSheet('Amazing grace, how sweet the sound'), isFalse);
    });

    test('rejects empty input', () {
      expect(hasIntegratedChordSheet(''), isFalse);
    });
  });
}
