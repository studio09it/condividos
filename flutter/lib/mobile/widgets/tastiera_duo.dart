// CondividOS: la tastiera dell'iPhone Duo piegato a portatile. Il desktop remoto sta sopra la
// piega, questa occupa la metà sotto: è la tastiera di un computer, con i modificatori da
// tenere premuti insieme agli altri tasti e le app rapide nella prima fila.
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/input_model.dart';
import 'barra_app.dart';

/// Le quattro file di tasti per lingua. Ogni tasto: carattere, con Maiusc, con AltGr;
/// nelle lettere a-z la maiuscola è sottintesa.
const disposizioni = <String, List<String>>{
  'it': [
    r'\| 1! 2" 3£ 4$ 5%€ 6& 7/{ 8([ 9)] 0=} ' "'?` ì^~",
    'q w e€ r t y u i o p èé[ +*]',
    'a s d f g h j k l òç@ à°# ù§',
    '<> z x c v b n m ,; .: -_',
  ],
  'en': [
    r'`~ 1! 2@ 3# 4$ 5% 6^ 7& 8* 9( 0) -_ =+',
    'q w e r t y u i o p [{ ]}',
    r'a s d f g h j k l ;: ' "'\"" r' \|',
    'z x c v b n m ,< .> /?',
  ],
  'de': [
    r'^° 1! 2"² 3§³ 4$ 5% 6& 7/{ 8([ 9)] 0=} ß?\ ´`',
    'q@ w e€ r t z u i o p üÜ +*~',
    "a s d f g h j k l öÖ äÄ #'",
    '<>| y x c v b n m ,; .: -_',
  ],
  'fr': [
    r'² &1 é2~ "3# ' "'4{ (5[ -6| è7` " r'_8\ ç9^ à0@ )°] =+}',
    r'a z e€ r t y u i o p ^¨ $£¤',
    'q s d f g h j k l m ù% *µ',
    '<> w x c v b n ,? ;. :/ !§',
  ],
  'es': [
    r'ºª\ 1!| 2"@ 3·# 4$~ 5%€ 6&¬ 7/ 8( 9) 0= ' "'? ¡¿",
    'q w e€ r t y u i o p `^[ +*]',
    'a s d f g h j k l ñÑ ´¨{ çÇ}',
    '<> z x c v b n m ,; .: -_',
  ],
};

/// Il carattere scritto da un tasto di [disposizioni]; null se con AltGr non ne ha uno.
String? carattere(String tasto,
    {bool maiusc = false, bool blocco = false, bool altGr = false}) {
  final base = tasto[0];
  final livelli = 'a'.compareTo(base) <= 0 && base.compareTo('z') <= 0
      ? base + base.toUpperCase() + tasto.substring(1)
      : tasto;
  if (altGr) return livelli.length > 2 ? livelli[2] : null;
  final su = livelli.length > 1 ? livelli[1] : base;
  if (!blocco) return maiusc ? su : base;
  // Il blocco maiuscole vale per le lettere, anche per la È che con Maiusc sarebbe é
  final maiuscola = base.toUpperCase();
  if (maiusc) return su == maiuscola ? base : su;
  return maiuscola.length == 1 ? maiuscola : base; // ß diventerebbe SS
}

/// Material non ha ⇧: è la freccia di "inoltra", che [_Tasto] gira verso l'alto
const _iconaMaiusc = Icons.forward_outlined;

class TastieraDuo extends StatefulWidget {
  final VoidCallback onChiudi;
  final VoidCallback onFineDialogo;
  final VoidCallback onTastieraDiSistema;

  const TastieraDuo(
      {super.key,
      required this.onChiudi,
      required this.onFineDialogo,
      required this.onTastieraDiSistema});

  @override
  State<TastieraDuo> createState() => _TastieraDuoState();
}

class _TastieraDuoState extends State<TastieraDuo> {
  static const _spazio = 14.5; // larghezza di una fila, in tasti

  final _file = (disposizioni[PlatformDispatcher.instance.locale.languageCode] ??
          disposizioni['en']!)
      .map((fila) => fila.split(' '))
      .toList();
  final _mac = gFFI.ffiModel.pi.platform == kPeerPlatformMacOS;
  bool _fn = false, _altGr = false, _blocco = false;

  InputModel get _input => gFFI.inputModel;

  /// Leggere e cambiare ogni modificatore. Quelli che ha anche il computer remoto stanno in
  /// InputModel, così valgono pure per i clic sul desktop.
  late final _modificatori = <String, (bool Function(), void Function(bool))>{
    'shift': (() => _input.shift, (v) => _input.shift = v),
    'ctrl': (() => _input.ctrl, (v) => _input.ctrl = v),
    'alt': (() => _input.alt, (v) => _input.alt = v),
    'command': (() => _input.command, (v) => _input.command = v),
    'altGr': (() => _altGr, (v) => _altGr = v),
    'fn': (() => _fn, (v) => _fn = v),
  };

  /// I modificatori con il dito sopra, e se alzandolo vanno spenti. Toccato e basta, un
  /// modificatore vale per il tasto dopo; toccato di nuovo si annulla.
  final _tenuti = <String, bool>{};

  Timer? _ripetizione;
  int? _ditoRipetizione;

  @override
  void dispose() {
    _ripetizione?.cancel();
    _input.resetModifiers();
    super.dispose();
  }

  /// Manda [tasto]; se è [solo] senza modificatori, perché il carattere ne tiene già conto.
  void _manda(String tasto, {bool solo = false}) {
    final (shift, ctrl, alt, command) =
        (_input.shift, _input.ctrl, _input.alt, _input.command);
    if (solo) {
      _input.resetModifiers();
    } else if (_altGr) {
      _input.alt = true;
    }
    _input.inputKey(tasto);
    _input
      ..shift = shift
      ..ctrl = ctrl
      ..alt = alt
      ..command = command;
  }

  void _scrivi(String tasto) {
    // Sul Mac entrambi gli ⌥ danno il terzo carattere, altrove Alt apre i menu
    final terzo = _altGr || (_mac && _input.alt);
    if (!_input.ctrl && !_input.command && (terzo || !_input.alt)) {
      final c = carattere(tasto,
          maiusc: _input.shift, blocco: _blocco, altGr: terzo);
      if (c != null) return _manda(c, solo: true);
    }
    _manda(tasto[0]);
  }

  void _giu(int dito, VoidCallback azione) {
    void premi() {
      azione();
      _tenuti.updateAll((_, __) => true);
      final accesi = _modificatori.entries
          .where((m) => m.value.$1() && !_tenuti.containsKey(m.key));
      if (accesi.isNotEmpty) {
        setState(() {
          for (final m in accesi.toList()) {
            m.value.$2(false);
          }
        });
      }
    }

    premi();
    _ripetizione?.cancel();
    _ditoRipetizione = dito;
    _ripetizione = Timer(const Duration(milliseconds: 400), () {
      _ripetizione =
          Timer.periodic(const Duration(milliseconds: 50), (_) => premi());
    });
  }

  void _su(int dito) {
    if (dito == _ditoRipetizione) _ripetizione?.cancel();
  }

  Widget _tasto(String nome, VoidCallback azione,
          {String? sopra, IconData? icona, double largo = 1}) =>
      _Tasto(
        nome: nome,
        sopra: sopra,
        icona: icona,
        largo: largo,
        speciale: nome.length > 1 || icona != null,
        giu: (dito) => _giu(dito, azione),
        su: _su,
      );

  Widget _tastoCarattere(String tasto) {
    final c = carattere(tasto,
        maiusc: _input.shift,
        blocco: _blocco,
        altGr: _altGr || (_mac && _input.alt));
    final su = carattere(tasto, maiusc: true);
    final lettera = tasto[0].toUpperCase() == su;
    // Come sui tasti veri: le lettere maiuscole, i simboli con sopra quello di Maiusc
    final fermo = !_input.shift && c == tasto[0];
    return _tasto(
        lettera && fermo ? su! : c ?? '', () => _scrivi(tasto),
        sopra: !lettera && fermo && su != c ? su : null);
  }

  Widget _tastoModificatore(String quale, String nome,
      {IconData? icona, double largo = 1}) {
    final (acceso, imposta) = _modificatori[quale]!;
    return _Tasto(
      nome: nome,
      icona: icona,
      largo: largo,
      speciale: true,
      acceso: acceso(),
      giu: (_) => setState(() {
        _tenuti[quale] = acceso();
        imposta(true);
      }),
      su: (_) {
        if (_tenuti.remove(quale) == true) setState(() => imposta(false));
      },
    );
  }

  Widget _fila(List<Widget> tasti) => Expanded(child: Row(children: tasti));

  @override
  Widget build(BuildContext context) {
    final metrica = MediaQuery.of(context);
    final barra = SizedBox(
      height: 54,
      child: Row(children: [
        SizedBox(
            width: 54,
            child: Row(children: [
              _tasto('esc', () => _manda('VK_ESCAPE')),
            ])),
        Expanded(
          child: BarraApp(
              onChiudi: widget.onChiudi,
              onFineDialogo: widget.onFineDialogo,
              onTastieraDiSistema: widget.onTastieraDiSistema),
        ),
      ]),
    );

    final [numeri, alta, centrale, bassa] = _file;
    return Container(
      height: metrica.size.height / 2,
      color: MyTheme.nero,
      padding: EdgeInsets.fromLTRB(6, 4, 6, metrica.padding.bottom / 2 + 6),
      alignment: Alignment.topCenter,
      // Con la tastiera di sistema aperta iOS lascia libera giusto la fascia della barra
      child: metrica.viewInsets.bottom > 0
          ? barra
          : Column(children: [
              barra,
              _fila([
                for (final (i, t) in numeri.indexed)
                  _fn && i > 0
                      ? _tasto('F$i', () => _manda('VK_F$i'))
                      : _tastoCarattere(t),
                _fn
                    ? _tasto('del', () => _manda('VK_DELETE'), largo: 1.5)
                    : _tasto('backspace', () => _manda('VK_BACK'),
                        icona: Icons.backspace_outlined, largo: 1.5),
              ]),
              // L'Invio è alto due file
              Expanded(
                flex: 2,
                child: Row(children: [
                  Expanded(
                    flex: 1325,
                    child: Column(children: [
                      _fila([
                        _tasto('tab', () => _manda('VK_TAB'),
                            icona: Icons.keyboard_tab, largo: 1.25),
                        for (final t in alta) _tastoCarattere(t),
                      ]),
                      _fila([
                        _Tasto(
                          nome: 'caps lock',
                          icona: Icons.keyboard_capslock,
                          largo: 1.25,
                          speciale: true,
                          acceso: _blocco,
                          giu: (_) => setState(() => _blocco = !_blocco),
                          su: (_) {},
                        ),
                        for (final t in centrale) _tastoCarattere(t),
                      ]),
                    ]),
                  ),
                  _tasto('return', () => _manda('VK_RETURN'),
                      icona: Icons.keyboard_return, largo: 1.25),
                ]),
              ),
              _fila([
                _tastoModificatore('shift', 'shift',
                    icona: _iconaMaiusc, largo: (_spazio - bassa.length) / 2),
                for (final t in bassa) _tastoCarattere(t),
                _tastoModificatore('shift', 'shift',
                    icona: _iconaMaiusc, largo: (_spazio - bassa.length) / 2),
              ]),
              _fila([
                _tastoModificatore('fn', 'fn'),
                _tastoModificatore('ctrl', _mac ? '⌃' : 'Ctrl', largo: 1.2),
                if (!_mac) _tastoModificatore('command', 'Win', largo: 1.2),
                _tastoModificatore('alt', _mac ? '⌥' : 'Alt', largo: 1.2),
                if (_mac) _tastoModificatore('command', '⌘', largo: 1.5),
                _tasto('space', () => _manda('VK_SPACE'),
                    icona: Icons.space_bar, largo: _mac ? 4.4 : 4.7),
                _tastoModificatore('altGr', _mac ? '⌥' : 'AltGr', largo: 1.2),
                _freccia('home', 'VK_HOME', 'VK_LEFT', Icons.arrow_left),
                Expanded(
                  flex: 100,
                  child: Column(children: [
                    _fila([
                      _freccia('pgup', 'VK_PRIOR', 'VK_UP',
                          Icons.arrow_drop_up),
                    ]),
                    _fila([
                      _freccia('pgdn', 'VK_NEXT', 'VK_DOWN',
                          Icons.arrow_drop_down),
                    ]),
                  ]),
                ),
                _freccia('end', 'VK_END', 'VK_RIGHT', Icons.arrow_right),
              ]),
            ]),
    );
  }

  Widget _freccia(String conFn, String tastoFn, String tasto, IconData icona) =>
      _fn
          ? _tasto(conFn, () => _manda(tastoFn))
          : _tasto(tasto.substring(3).toLowerCase(), () => _manda(tasto),
              icona: icona);
}

/// Un tasto: risponde quando il dito tocca, non quando si alza, e segue più dita insieme.
class _Tasto extends StatefulWidget {
  final String nome;
  final String? sopra;
  final IconData? icona;
  final double largo;
  final bool speciale;
  final bool acceso;
  final void Function(int dito) giu;
  final void Function(int dito) su;

  const _Tasto(
      {required this.nome,
      required this.giu,
      required this.su,
      this.sopra,
      this.icona,
      this.largo = 1,
      this.speciale = false,
      this.acceso = false});

  @override
  State<_Tasto> createState() => _TastoState();
}

class _TastoState extends State<_Tasto> {
  bool _premuto = false;

  void _alza(PointerEvent e) {
    setState(() => _premuto = false);
    widget.su(e.pointer);
  }

  @override
  Widget build(BuildContext context) {
    final colore = widget.acceso ? MyTheme.nero : MyTheme.avorio;
    return Expanded(
      flex: (widget.largo * 100).round(),
      child: Semantics(
        button: true,
        label: widget.nome,
        toggled: widget.acceso ? true : null,
        excludeSemantics: true,
        onTap: () {
          widget.giu(-1);
          widget.su(-1);
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            setState(() => _premuto = true);
            widget.giu(e.pointer);
          },
          onPointerUp: _alza,
          onPointerCancel: _alza,
          child: Container(
            margin: const EdgeInsets.all(2.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.acceso
                  ? MyTheme.verde
                  : _premuto
                      ? const Color(0xFF3A3D4A)
                      : widget.speciale
                          ? MyTheme.pannelloScuro
                          : MyTheme.cardScura,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: MyTheme.lineaScura),
            ),
            child: widget.icona != null
                ? RotatedBox(
                    quarterTurns: widget.icona == _iconaMaiusc ? 3 : 0,
                    child: Icon(widget.icona, size: 20, color: colore))
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    if (widget.sopra != null)
                      Text(widget.sopra!,
                          style: const TextStyle(
                              fontSize: 15, color: MyTheme.grigioScuro)),
                    Text(widget.nome,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: widget.nome.length > 1 ? 13 : 19,
                            color: colore)),
                  ]),
          ),
        ),
      ),
    );
  }
}
