import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('avvisa solo quando la versione sul sito è più alta', () {
    expect(versionePiuAlta('1.5.10', '1.5.9'), isTrue);
    expect(versionePiuAlta('1.6.0', '1.5.10'), isTrue);
    expect(versionePiuAlta('2.0.0', '1.9.9'), isTrue);
    expect(versionePiuAlta('1.5.9', '1.5.10'), isFalse);
    expect(versionePiuAlta('1.5.6', '1.5.6'), isFalse);
  });

  test('una risposta che non è un numero di versione non avvisa', () {
    for (final testo in ['', '9', '9.9', '<html>9.9.9</html>', '9.9.9 beta']) {
      expect(versionePiuAlta(testo, '1.5.6'), isFalse, reason: testo);
    }
  });
}
