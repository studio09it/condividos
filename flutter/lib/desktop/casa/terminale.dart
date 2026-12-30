import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:xterm/xterm.dart';

import 'pezzi.dart';
import 'stile.dart';

// CondividOS: l'aspetto del terminale, e quello che gli sta sopra e sotto.

/// Scuro anche con il tema chiaro: i programmi scelgono i loro colori pensando
/// a un fondo scuro. Rosso, blu e viola sono a metà strada: si leggono sul nero
/// e fanno da fondo alle scritte chiare. Cursore e selezione vanno sopra le
/// lettere, per questo sono trasparenti. Tema e caratteri sono oggetti fissi:
/// se cambiano, il terminale rimisura tutto.
const temaTerminale = TerminalTheme(
    background: Color(0xFF06070B),
    foreground: Color(0xFFD9D6CF),
    cursor: Color(0xB351ED6A),
    selection: Color(0x5551ED6A),
    black: Color(0xFF3A3D49),
    red: Color(0xFFDE3E44),
    green: Color(0xFF51ED6A),
    yellow: Color(0xFFFFB547),
    blue: Color(0xFF3B78E0),
    magenta: Color(0xFFAE56CE),
    cyan: Color(0xFF45CDD3),
    white: Color(0xFFD9D6CF),
    brightBlack: Color(0xFF8E8B98),
    brightRed: Color(0xFFFF7A78),
    brightGreen: Color(0xFF9AF5A8),
    brightYellow: Color(0xFFFFD592),
    brightBlue: Color(0xFF7FB0FF),
    brightMagenta: Color(0xFFDDA3F7),
    brightCyan: Color(0xFF8DE9EC),
    brightWhite: Color(0xFFFFFFFF),
    searchHitBackground: Color(0xFFFFD592),
    searchHitBackgroundCurrent: Color(0xFF51ED6A),
    searchHitForeground: Color(0xFF06070B));

/// Righe alte quanto le linee verticali dei riquadri (Menlo 17 punti, i
/// caratteri di Windows e Linux 16): di più, e tabelle e programmi a tutto
/// schermo si spezzano fra una riga e l'altra. Un numero intero, perché il
/// terminale arrotonda la misura e [margineTerminale] non tornerebbe.
final caratteriTerminale =
    TerminalStyle(fontSize: 13.5, height: (isMacOS ? 17 : 16) / 13.5);

/// Lo spazio intorno al testo in un terminale alto [alto]. Sopra e sotto si
/// divide quello che avanza da un numero intero di righe alte [riga]: nessuna
/// resta tagliata. Se il posto è poco si stringe, per lasciarlo alle righe. Ai
/// lati quello di [TieniAperto], che sta in una finestra larga [largo].
EdgeInsets margineTerminale(double largo, double alto, double? riga) {
  var sopra = 20.0;
  if (alto.isFinite && alto > 0) {
    sopra = min(sopra, alto / 20);
    final righe = riga != null && riga.isFinite && riga > 0
        ? (alto - 2 * sopra) ~/ riga
        : 0;
    if (righe > 0) sopra = (alto - righe * riga!) / 2;
  }
  return EdgeInsets.symmetric(horizontal: _lati(largo), vertical: sopra);
}

double _lati(double largo) => largo < 760 ? 16 : 24;

/// Un programma nel terminale vuole scrivere negli appunti di questo computer.
/// Con [sempre] la scelta si salva e vale per tutti; senza, si copia solo questo
/// testo, perché il permesso c'è già ma stavolta serviva un clic.
class AvvisoAppunti extends StatelessWidget {
  const AvvisoAppunti(
      {Key? key, required this.sempre, required this.si, required this.no})
      : super(key: key);
  final bool sempre;
  final VoidCallback? si, no;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Striscia(
          icona: 'appunti',
          testo: translate('A program wants to copy text to your clipboard.'),
          sotto: sempre
              ? translate(
                  'This applies to all terminals, you can change it later in the settings.')
              : '',
          ambra: true,
          pulsante: translate(sempre ? 'Allow' : 'Copy'),
          vai: si,
          altro: (translate('No'), no)));
}

/// Sotto il terminale: tenerlo aperto, sull'altro computer, quando ci si
/// scollega.
class TieniAperto extends StatelessWidget {
  const TieniAperto(this.acceso, {Key? key, required this.vai})
      : super(key: key);
  final bool acceso;
  final VoidCallback? vai;

  @override
  Widget build(BuildContext context) {
    final nome = translate('Keep terminal sessions on disconnect');
    final lati = _lati(MediaQuery.of(context).size.width);
    return Padding(
        padding: EdgeInsets.fromLTRB(lati, 12, lati, lati < 24 ? 14 : 16),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Row(children: [
              Expanded(
                  child: ExcludeSemantics(
                      child: Text(nome,
                          style: inter(14.5,
                              peso: w600, colore: Colori.di(context).t)))),
              const SizedBox(width: 18),
              Interruttore(acceso, dire: nome, vai: vai)
            ])));
  }
}
