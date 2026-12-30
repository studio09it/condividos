import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/finestra_entrata.dart';
import 'package:flutter_test/flutter_test.dart' hide isWindows;

import 'finto.dart';

/// Riduce la finestra di chi riceve a una striscia e la ringrandisce due volte:
/// ogni volta posto e misura cambiano insieme, sul suo schermo. In due mosse la
/// finestra passerebbe per lo schermo accanto, che può avere un'altra scala.
/// La striscia lascia liberi i pulsanti delle finestre a tutto schermo.
Future<void> avantiEIndietro(
  WidgetTester tester, {
  required double scala,
  required List<double> schermo,
  required List<double> area,
  required Rect prima,
  required Rect striscia,
  required Rect grande,
}) async {
  final messenger = tester.binding.defaultBinaryMessenger;
  const canale = MethodChannel('flutter/windowsize');
  Map<String, Object> dati(Rect r) => {
        'frame': [r.left, r.top, r.width, r.height],
        'scaleFactor': scala,
        'screen': {
          'frame': schermo,
          'visibleFrame': area,
          'scaleFactor': scala,
        },
      };
  var ora = prima;
  var mosse = 0;
  messenger.setMockMethodCallHandler(canale, (call) async {
    switch (call.method) {
      case 'getWindowInfo':
        return dati(ora);
      case 'getScreenList':
        return [dati(ora)['screen']];
      case 'setWindowFrame':
        final r = (call.arguments as List).cast<double>();
        ora = Rect.fromLTWH(r[0], r[1], r[2], r[3]);
        mosse++;
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(canale, null));

  for (var i = 0; i < 2; i++) {
    for (final (misura, libero, attesa) in [
      (kConnectionManagerStripSize, 44.0, striscia),
      (kConnectionManagerWindowSize, 0.0, grande)
    ]) {
      mosse = 0;
      await misuraCm(misura, libero: libero);
      await tester.pump();
      expect(mosse, 1);
      expect(ora, attesa);
    }
  }
}

void main() {
  setUpAll(preparaFinto);

  testWidgets('resta contro il bordo destro di uno schermo al 100%',
      (tester) async {
    await avantiEIndietro(
      tester,
      scala: 1.0,
      schermo: [0.0, 0.0, 1920.0, 1080.0],
      area: [0.0, 0.0, 1920.0, 1040.0],
      prima: const Rect.fromLTWH(1540, 0, 380, 640),
      striscia: const Rect.fromLTWH(1480, 44, 440, 72),
      grande: const Rect.fromLTWH(1540, 44, 380, 640),
    );
  });

  testWidgets('tiene la sua misura sul secondo schermo, al 150%',
      (tester) async {
    // solo Windows conta in pixel veri
    final s = isWindows ? 1.5 : 1.0;
    await avantiEIndietro(
      tester,
      scala: 1.5,
      schermo: [1920.0, 0.0, 1920.0, 1080.0],
      area: [1920.0, 0.0, 1920.0, 1008.0],
      prima: Rect.fromLTWH(3840 - 380 * s, 0, 380 * s, 640 * s),
      striscia: Rect.fromLTWH(3840 - 440 * s, 44 * s, 440 * s, 72 * s),
      // al 150% lo schermo è alto 672 punti
      grande:
          Rect.fromLTWH(3840 - 380 * s, isWindows ? 48 : 44, 380 * s, 640 * s),
    );
  });

  testWidgets('non esce da uno schermo basso', (tester) async {
    await avantiEIndietro(
      tester,
      scala: 1.0,
      schermo: [0.0, 0.0, 1280.0, 600.0],
      area: [0.0, 24.0, 1280.0, 536.0],
      prima: const Rect.fromLTWH(900, 24, 380, 512),
      striscia: const Rect.fromLTWH(840, 68, 440, 72),
      grande: const Rect.fromLTWH(900, 48, 380, 512),
    );
  });

  testWidgets('spostata altrove, resta dove è stata messa', (tester) async {
    await avantiEIndietro(
      tester,
      scala: 1.0,
      schermo: [0.0, 0.0, 1920.0, 1080.0],
      area: [0.0, 0.0, 1920.0, 1040.0],
      prima: const Rect.fromLTWH(600, 0, 380, 640),
      striscia: const Rect.fromLTWH(540, 0, 440, 72),
      grande: const Rect.fromLTWH(600, 0, 380, 640),
    );
  });
}
