import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/mobile/widgets/barra_app.dart';
import 'package:flutter_hbb/mobile/widgets/tastiera_duo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ogni disposizione riempie le file e scrive tutti i caratteri ASCII', () {
    final ascii = {for (var c = 0x21; c < 0x7f; c++) String.fromCharCode(c)};
    disposizioni.forEach((lingua, file) {
      final tasti = file.map((f) => f.split(' ')).toList();
      expect(tasti.take(3).map((f) => f.length), [13, 12, 12], reason: lingua);
      expect(tasti[3].length, anyOf(10, 11), reason: lingua);

      final scritti = <String>{};
      final senzaAltGr = <String>[];
      for (final tasto in tasti.expand((f) => f)) {
        final base = carattere(tasto)!;
        final su = carattere(tasto, maiusc: true)!;
        senzaAltGr.addAll({base, su});
        scritti.addAll({base, su, carattere(tasto, altGr: true) ?? base});
      }
      expect(ascii.difference(scritti), isEmpty, reason: lingua);
      expect(senzaAltGr.toSet().length, senzaAltGr.length,
          reason: '$lingua: un carattere è su due tasti');
    });
  });

  test('Maiusc, blocco maiuscole e AltGr', () {
    expect(carattere('q@', maiusc: true), 'Q');
    expect(carattere('q@', altGr: true), '@');
    expect(carattere('q', altGr: true), isNull);
    expect(carattere('q', blocco: true), 'Q');
    expect(carattere('q', blocco: true, maiusc: true), 'q');
    expect(carattere('èé[', maiusc: true), 'é');
    expect(carattere('èé[', blocco: true), 'È');
    expect(carattere('8([', blocco: true), '8');
    expect(carattere('8([', blocco: true, maiusc: true), '(');
    expect(carattere(r'ß?\', blocco: true), 'ß');
  });

  test('le app si aprono con la ricerca del computer remoto', () {
    expect(comeSiApre(kPeerPlatformMacOS, 'Safari'), ('VK_SPACE', true, 'Safari'));
    expect(comeSiApre(kPeerPlatformWindows, 'Settings'),
        ('VK_R', true, 'ms-settings:'));
    expect(comeSiApre(kPeerPlatformWindows, 'Word'), ('Meta', false, 'Word'));
    expect(comeSiApre(kPeerPlatformLinux, 'Firefox'), ('Meta', false, 'Firefox'));
  });
}
