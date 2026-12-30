import 'dart:ui';

import 'package:flutter_hbb/desktop/casa/forme.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'finto.dart';

void main() {
  setUpAll(preparaFinto);
  // corpo ≈ larghezza dell'ID a corpo 1; caratteri a spaziatura fissa: .64 del corpo
  PezziPassword password(int lettere) =>
      PezziPassword((corpo) => lettere * corpo * .64,
          nuova: 89, matita: true, lungo: 138, corto: 84);

  test('le due metà si incastrano a ogni larghezza, senza toccarsi', () {
    for (var finestra = 440.0; finestra <= 1800; finestra += 5) {
      final w = finestra - (finestra >= 700 ? 48 : 32);
      final m = Meta(w, finestra, 5.75, password(6));
      final sopra = Path.combine(PathOperation.intersect, m.mio, m.altro);
      expect(sopra.getBounds().isEmpty, isTrue, reason: 'finestra $finestra');
      final insieme = m.mio.getBounds().expandToInclude(m.altro.getBounds());
      expect(insieme.width, moreOrLessEquals(w, epsilon: .1));
      expect(insieme.height, moreOrLessEquals(m.altezza, epsilon: .1));
      // l'ID sta nella sua metà
      expect(m.corpoId * 5.75, lessThanOrEqualTo(m.riquadri[0].width - 18));
    }
  });

  test('la riga della password si accorcia, e va a capo solo se non basta', () {
    RigaPassword riga(double posto, int lettere) =>
        rigaPassword(posto, 22, password(lettere)).$1;
    expect(riga(420, 6), RigaPassword.intera);
    expect(riga(330, 6), RigaPassword.senzaNuova);
    expect(riga(290, 6), RigaPassword.invita);
    expect(riga(250, 6), RigaPassword.stretta);
    expect(riga(250, 10), RigaPassword.dueRighe);
  });

  test('una frase si divide in due righe simili, anche dove non ci sono spazi',
      () {
    String due(String t) => aMeta(t, inter(14)).$1;
    expect(
        due('Collegati a un altro computer'), 'Collegati a un\naltro computer');
    expect(due('他のコンピューターに接続'), '他のコンピューターに\n接続');
    expect(due('相手に ID を聞くか、下からコンピューターを選んでください。'),
        '相手に ID を聞くか、下から\nコンピューターを選んでください。');
    expect(due('输入对方电脑的 ID，下次就能在这里找到它。'), '输入对方电脑的 ID，\n下次就能在这里找到它。');
    expect(due('连接其他电脑。'), '连接其他电脑。');
  });

  test('stesso ID, stesso disegno; ID diversi, disegni diversi', () {
    expect(Disegno('613208447'), same(Disegno('613208447')));
    final visti = {
      for (final id in ['613208447', '905771320', '228640915', 'pc-reception'])
        (
          Disegno(id).fondo,
          Disegno(id).a.getBounds(),
          Disegno(id).b.getBounds()
        )
    };
    expect(visti, hasLength(4));
  });
}
