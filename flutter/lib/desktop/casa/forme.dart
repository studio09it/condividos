import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

// CondividOS: le forme della finestra principale. Qui ci sono solo conti (niente
// widget), così si provano da soli in test/forme_test.dart.

/// Poligono con gli angoli arrotondati.
Path poligono(List<Offset> punti, double raggio) {
  final p = Path();
  for (var i = 0; i < punti.length; i++) {
    final qui = punti[i];
    Offset verso(Offset q) {
      final d = q - qui;
      return d.distance == 0
          ? qui
          : qui + d * (min(raggio, d.distance / 2) / d.distance);
    }

    final a = verso(punti[(i + punti.length - 1) % punti.length]);
    final b = verso(punti[(i + 1) % punti.length]);
    i == 0 ? p.moveTo(a.dx, a.dy) : p.lineTo(a.dx, a.dy);
    p.quadraticBezierTo(qui.dx, qui.dy, b.dx, b.dy);
  }
  return p..close();
}

/// Come sta la riga della password nel posto che c'è, dalla più larga alla più
/// stretta: tutta; senza la parola «Nuova»; con «Invita» al posto di «Copia
/// invito»; tutto più vicino; con i pulsanti a capo.
enum RigaPassword { intera, senzaNuova, invita, stretta, dueRighe }

/// Quello che deve starci nella riga, misurato: così regge password lunghe e
/// parole più lunghe delle italiane.
class PezziPassword {
  /// Larghezza del testo (password o frase) per ogni corpo.
  final double Function(double corpo) testo;

  /// Una frase, già misurata su due righe, invece di etichetta e password.
  final bool frase;

  /// Larghezza di «Nuova» con l'icona; 0 se non c'è.
  final double nuova;
  final bool matita;

  /// Larghezza del pulsante scuro, intero e accorciato (uguali se non si accorcia).
  final double lungo, corto;

  const PezziPassword(this.testo,
      {this.frase = false,
      this.nuova = 0,
      this.matita = false,
      required this.lungo,
      required this.corto});
}

/// La riga si accorcia un passo alla volta: prima le parole, poi il carattere.
(RigaPassword, double) rigaPassword(
    double posto, double base, PezziPassword p) {
  const passi = [
    (RigaPassword.intera, 22.0),
    (RigaPassword.intera, 20.0),
    (RigaPassword.senzaNuova, 22.0),
    (RigaPassword.senzaNuova, 20.0),
    (RigaPassword.invita, 22.0),
    (RigaPassword.invita, 20.0),
    (RigaPassword.stretta, 20.0),
    (RigaPassword.stretta, 18.0)
  ];
  final quanti = (p.nuova > 0 ? 1 : 0) + (p.matita ? 1 : 0);
  for (final (riga, corpo) in passi) {
    final larga = riga.index < RigaPassword.invita.index;
    if (corpo > base || (corpo == 20 && base == 22 && larga)) continue;
    final stretta = riga == RigaPassword.stretta;
    var usato = (stretta ? 4 : 8) + (larga ? p.lungo : p.corto);
    if (p.nuova > 0) {
      usato += riga == RigaPassword.intera ? p.nuova : (stretta ? 34 : 38);
    }
    if (p.matita) usato += 34;
    if (!stretta) usato += 4 * (quanti + 1);
    final agio = p.frase ? 1 : (stretta ? 7 : 10);
    if (posto - usato >= p.testo(corpo) + agio) {
      return (riga, corpo);
    }
  }
  return (RigaPassword.dueRighe, base);
}

/// Misure delle due metà: l'ID va da un margine all'altro della sua, e da lì
/// vengono le altezze e il punto in cui le due metà si incastrano.
class Meta {
  /// [w] larghezza della sezione, [finestra] larghezza della finestra, [idUno]
  /// larghezza dell'ID a corpo 1.
  factory Meta(double w, double finestra, double idUno, PezziPassword pezzi) {
    const g = 8.0, d = 40.0;
    final grande = finestra >= 900, media = finestra >= 700;
    final xs = grande ? w * .46 : w * .5;
    final id = min(
        media ? 96.0 : 118.0,
        ((media ? xs + d : w) - (grande ? 54 : (media ? 46 : 38))) /
            max(idUno, .1));
    final (riga, corpo) = rigaPassword(
        grande ? w * .46 - 81 : (media ? w * .5 - 75 : w * .64 - 28),
        media ? 22 : 20,
        pezzi);
    final r1 = ((grande ? 51 : (media ? 47 : 46)) + id * .86).roundToDouble();
    final r2 = riga == RigaPassword.dueRighe && pezzi.frase
        ? (grande ? 98.0 : (media ? 96.0 : 93.0))
        : (grande ? 86.0 : (media ? 80.0 : 62.0)) +
            (riga == RigaPassword.dueRighe ? 48 : 0);
    final r3 = media ? 0.0 : 80.0;
    final h = r1 + r2 + r3;
    final List<Offset> mio, altro;
    if (media) {
      mio = [
        Offset.zero,
        Offset(xs + d, 0),
        Offset(xs + d, r1),
        Offset(xs - d, r1),
        Offset(xs - d, h),
        Offset(0, h)
      ];
      altro = [
        Offset(xs + d + g, 0),
        Offset(w, 0),
        Offset(w, h),
        Offset(xs - d + g, h),
        Offset(xs - d + g, r1 + g),
        Offset(xs + d + g, r1 + g)
      ];
    } else {
      final x = w * .64, y = r1 + r2;
      mio = [
        Offset.zero,
        Offset(w, 0),
        Offset(w, r1),
        Offset(x, r1),
        Offset(x, y),
        Offset(0, y)
      ];
      altro = [
        Offset(x + g, r1 + g),
        Offset(w, r1 + g),
        Offset(w, h),
        Offset(0, h),
        Offset(0, y + g),
        Offset(x + g, y + g)
      ];
    }
    final raggio = media ? 24.0 : 20.0;
    // d1 ID, d2 password, d3 titolo, d4 campo
    final riquadri = media
        ? [
            Rect.fromLTWH(0, 0, xs + d, r1),
            Rect.fromLTWH(0, r1, xs - d, r2),
            Rect.fromLTWH(xs, 0, w - xs, r1),
            Rect.fromLTWH(
                xs - (grande ? 14 : 16), r1, w - xs + (grande ? 14 : 16), r2)
          ]
        : [
            Rect.fromLTWH(0, 0, w, r1),
            Rect.fromLTWH(0, r1, w * .64, r2),
            Rect.fromLTWH(w * .64, r1, w * .36, r2),
            Rect.fromLTWH(0, r1 + r2, w, r3)
          ];
    return Meta._(id, h, riga, corpo, poligono(mio, raggio),
        poligono(altro, raggio), riquadri, grande, media);
  }

  const Meta._(this.corpoId, this.altezza, this.riga, this.corpoPassword,
      this.mio, this.altro, this.riquadri, this.grande, this.media);

  final double corpoId, altezza, corpoPassword;
  final RigaPassword riga;

  /// I due pezzi: quello avorio, di questo computer, e quello scuro.
  final Path mio, altro;
  final List<Rect> riquadri;

  /// Finestra da 900 in su, e da 700 in su (le due metà una accanto all'altra).
  final bool grande, media;
}

/// Il taglio obliquo del simbolo, sulla destra (pulsanti nella metà avorio).
Path taglioDestro(double w) => Path()
  ..moveTo(12, 0)
  ..lineTo(w - 12, 0)
  ..quadraticBezierTo(w, 0, w - 5.2, 10.8)
  ..lineTo(w - 14.8, 31.2)
  ..quadraticBezierTo(w - 20, 42, w - 32, 42)
  ..lineTo(12, 42)
  ..quadraticBezierTo(0, 42, 0, 30)
  ..lineTo(0, 12)
  ..quadraticBezierTo(0, 0, 12, 0)
  ..close();

/// Il taglio obliquo sulla sinistra: il pezzo verde che si incastra nel campo.
Path taglioSinistro(double w) => Path()
  ..moveTo(37, 0)
  ..lineTo(w, 0)
  ..lineTo(w, 54)
  ..lineTo(12, 54)
  ..quadraticBezierTo(0, 54, 5.1, 43.1)
  ..lineTo(18.9, 10.9)
  ..quadraticBezierTo(24, 0, 37, 0)
  ..close();

/// «Connetti» che entra dall'angolo del riquadro.
Path taglioRiquadro(double w) => Path()
  ..lineTo(w - 12, 0)
  ..quadraticBezierTo(w, 0, w - 4.8, 9.6)
  ..lineTo(w - 13.2, 26.4)
  ..quadraticBezierTo(w - 18, 36, w - 30, 36)
  ..lineTo(0, 36)
  ..close();

/// Specchia una forma, per le lingue che si leggono da destra.
Path specchiata(Path p, double w) => p.transform(
    Float64List.fromList([-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, w, 0, 0, 1]));

/// Il disegno di un computer: due pezzi del simbolo ingranditi, girati e
/// colorati a partire dall'ID. Stesso ID, stesso disegno ovunque.
/// Coordinate: 160×100 con l'origine al centro.
class Disegno {
  const Disegno._(this.fondo, this.a, this.coloriA, this.b, this.coloriB);

  final Color fondo;
  final Path a, b;
  final List<Color> coloriA, coloriB;

  static final _fatti = <String, Disegno>{};

  factory Disegno(String id) => _fatti[id] ??= Disegno._fai(id);

  factory Disegno._fai(String id) {
    final n = id.padRight(9, '0').codeUnits.map((c) => (c - 48) % 10).toList();
    final (base, ta, tb) = _luci[n[2]];
    final (giro, z, cx, cy) = _inquadrature[n[0]];
    final (sa, sb) = _spessori[n[1] % 5];
    final specchio = n[1] > 4;
    final w = giro * pi / 180, y = -(2 * sa + 2 * sb + 45) / 2;
    // porta un punto del simbolo sul riquadro; il secondo pezzo è il primo girato di 180°
    Offset Function(double, double) porta(int f) => (u, v) {
          final a = f * u - cx, b = f * v - cy;
          return Offset((specchio ? -1 : 1) * z * (a * cos(w) - b * sin(w)),
              z * (a * sin(w) + b * cos(w)));
        };
    return Disegno._(
        base,
        _pezzo(porta(1), z, specchio, y, sa, 2 * sa + sb + 30,
            370.0 + n[3] * 12, 290.0 + n[4] * 12, 16.0 + n[5] * 5),
        ta,
        _pezzo(porta(-1), z, specchio, y, sb, 2 * sb + sa + 30,
            370.0 + n[6] * 12, 290.0 + n[7] * 12, 16.0 + n[8] * 5),
        tb);
  }

  /// Un pezzo del simbolo: braccio lungo a capo tondo, braccio corto tagliato in
  /// obliquo. [m] porta il punto sul riquadro, [z] ingrandisce i raggi.
  static Path _pezzo(Offset Function(double, double) m, double z, bool specchio,
      double y, double t, double alto, double la, double lb, double r) {
    const x0 = -300.0;
    final re = t + r, c = t / 2, s = t * .5, d = t * .3;
    final l = sqrt(s * s + t * t), a = -s / l * d, b = t / l * d;
    final x = x0 + lb, p = y + alto - t, q = y + alto;
    final path = Path();
    void linea(double u, double v) {
      final o = m(u, v);
      path.lineTo(o.dx, o.dy);
    }

    void curva(double u1, double v1, double u, double v) {
      final o1 = m(u1, v1), o = m(u, v);
      path.quadraticBezierTo(o1.dx, o1.dy, o.dx, o.dy);
    }

    void arco(double k, bool orario, double u, double v) =>
        path.arcToPoint(m(u, v),
            radius: Radius.circular(k * z), clockwise: orario != specchio);

    final inizio = m(x0 + re, y);
    path.moveTo(inizio.dx, inizio.dy);
    linea(x0 + la - c, y);
    arco(c, true, x0 + la - c, y + t);
    linea(x0 + re, y + t);
    arco(r, false, x0 + t, y + re);
    linea(x0 + t, p - r);
    arco(r, false, x0 + re, p);
    linea(x - d, p);
    curva(x, p, x + a, p + b);
    linea(x - s - a, q - b);
    curva(x - s, q, x - s - d * 1.3, q);
    linea(x0 + re, q);
    arco(re, true, x0, q - re);
    linea(x0, y + re);
    arco(re, true, x0 + re, y);
    return path..close();
  }
}

const _vermiglio = [Color(0xFFFF9A73), Color(0xFFFF5A2A), Color(0xFFD23A12)];
const _ambra = [Color(0xFFFFE08A), Color(0xFFFFBF2E), Color(0xFFEB9A0A)];
const _rosa = [Color(0xFFFFD3DE), Color(0xFFFF9DB8), Color(0xFFEC6C98)];
const _lilla = [Color(0xFFE0D6FF), Color(0xFFB49BFF), Color(0xFF8C67F0)];
const _cobalto = [Color(0xFF7FA3FF), Color(0xFF3C66FF), Color(0xFF2242DB)];
const _celeste = [Color(0xFFD3ECFF), Color(0xFF8CCBFF), Color(0xFF54A6EE)];
const _notte = Color(0xFF0D1450), _prugna = Color(0xFF2C0A33);
const _viola = Color(0xFF1D0F47), _bordo = Color(0xFF430A1C);
const _petrolio = Color(0xFF052C38);

const _luci = [
  (_notte, _celeste, _vermiglio),
  (_notte, _vermiglio, _celeste),
  (_viola, _lilla, _ambra),
  (_bordo, _rosa, _vermiglio),
  (_petrolio, _ambra, _celeste),
  (_notte, _cobalto, _celeste),
  (_bordo, _ambra, _rosa),
  (_prugna, _vermiglio, _lilla),
  (_prugna, _ambra, _lilla),
  (_notte, _rosa, _cobalto)
];

// giro in gradi, ingrandimento, centro dell'inquadratura
const _inquadrature = <(double, double, double, double)>[
  (0, .3, 0, 0),
  (-30, .36, 10, 0),
  (0, .36, -62, -6),
  (45, .38, 0, 0),
  (180, .3, 0, 0),
  (-45, .36, 0, 0),
  (30, .36, 10, 0),
  (0, .42, 56, 24),
  (-18, .38, 0, 10),
  (18, .4, -10, 0)
];

// spessore dei due pezzi
const _spessori = <(double, double)>[
  (100, 100),
  (126, 74),
  (74, 126),
  (112, 88),
  (88, 112)
];

/// Le due strisce oblique dei computer spenti.
final strisceSpente = [
  poligono(const [
    Offset(18.7, -50),
    Offset(58.6, -50),
    Offset(8.6, 50),
    Offset(-31.3, 50)
  ], 0),
  poligono(const [
    Offset(66, -50),
    Offset(73.3, -50),
    Offset(23.3, 50),
    Offset(16, 50)
  ], 0)
];
