import 'dart:async';
import 'dart:math';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart'
    show ToolbarState;
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import 'comandi_sessione.dart';
import 'menu.dart';
import 'menu_sessione.dart';
import 'pezzi.dart';
import 'scorciatoie.dart';
import 'stile.dart';

/// Dove sta la barra di un collegamento: in basso, e a che punto da sinistra.
/// La barra si rifà (con il mouse per i giochi, con la prima immagine): qui
/// ritrova il suo posto senza saltare. Lo stesso per l'inizio di una
/// registrazione.
final _posti = Expando<(bool, double)>();
final _inizi = Expando<DateTime>();

/// Se la barra di un collegamento sta in basso: chi sta in fondo le fa posto.
RxBool barraInBasso(FFI? ffi) =>
    ffi == null ? _mai : _inFondo[ffi] ??= false.obs;
final _inFondo = Expando<RxBool>();
final _mai = false.obs;

/// La barra dei comandi sopra lo schermo dell'altro computer o la sua
/// telecamera. Riempie lo spazio che le si dà ma prende i clic solo dov'è lei.
class BarraSessione extends StatefulWidget {
  const BarraSessione(
      {Key? key,
      required this.id,
      required this.ffi,
      required this.stato,
      required this.ascolta,
      required this.smetti})
      : super(key: key);
  final String id;
  final FFI ffi;

  /// Fissata, chiusa, nascosta: è della pagina, la barra può andare e venire.
  final ToolbarState stato;

  /// La pagina avvisa quando il puntatore entra ed esce dall'immagine. Il
  /// numero dice quale barra ascolta: per un momento può essercene una vecchia.
  final void Function(int, Function(bool)) ascolta;
  final void Function(int) smetti;

  @override
  State<BarraSessione> createState() => _BarraSessioneState();
}

class _BarraSessioneState extends State<BarraSessione> {
  late final s = ComandiSessione(context, widget.id, widget.ffi);
  final _questa = GlobalKey();

  FFI get ffi => widget.ffi;
  ToolbarState get stato => widget.stato;

  /// Quante cose non ci stanno e sono finite altrove: vedi [_pezzi].
  int _livello = 0;

  @override
  void initState() {
    super.initState();
    double limite(String nome, double altrimenti) {
      final v = double.tryParse(bind.mainGetLocalOption(key: nome));
      // lo scrive perché chi prepara l'app per altri lo trovi da cambiare
      if (v == null) bind.mainSetLocalOption(key: nome, value: '$altrimenti');
      return v ?? altrimenti;
    }

    final a = limite(kOptionRemoteMenubarDragLeft, 0);
    final b = limite(kOptionRemoteMenubarDragRight, 1);
    _da = min(a, b);
    _a = max(a, b);

    ffi.recordingModel.addListener(_registrazione);
    _registrazione();
    widget.ascolta(identityHashCode(this), (dentro) {
      _sopraImmagine = dentro;
      if (dentro) _conta();
    });
    _aperture = stato.collapse.listen((chiusa) {
      if (!chiusa) _conta();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _leggiPosto();
      await stato.init(ffi.sessionId);
      if (mounted) _conta();
    });
  }

  @override
  void didUpdateWidget(BarraSessione prima) {
    super.didUpdateWidget(prima);
    // cambiato nelle impostazioni mentre si è collegati
    if (_ancheInBasso !=
        mainGetLocalBoolOptionSync(kOptionAllowMultiEdgeToolbarDock)) {
      _leggiPosto();
    }
  }

  @override
  void dispose() {
    widget.smetti(identityHashCode(this));
    ffi.recordingModel.removeListener(_registrazione);
    _aperture?.cancel();
    _chiude?.cancel();
    _secondi?.cancel();
    _guardia?.call();
    if (_aperto != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _chiudiMenu());
    }
    s.dispose();
    super.dispose();
  }

  // Dove sta

  bool _inBasso = false, _ancheInBasso = false;
  double? _x;
  late double _da, _a;

  /// Mentre si trascina: in che punto della barra la si è presa.
  Offset? _presa;

  Future<void> _leggiPosto() async {
    _ancheInBasso =
        mainGetLocalBoolOptionSync(kOptionAllowMultiEdgeToolbarDock);
    var (basso, x) = _posti[ffi] ?? (false, null);
    if (x == null) {
      Future<String?> leggi(String nome) =>
          bind.sessionGetOption(sessionId: ffi.sessionId, arg: nome);
      final bordo = _ancheInBasso ? await leggi(kOptionRemoteMenubarEdge) : '';
      final sua = await leggi(kOptionRemoteMenubarFraction);
      // le versioni di prima salvavano solo questa
      final vecchia = await leggi('remote-menubar-drag-x');
      basso = bordo == 'bottom';
      // ponytail: ai lati non si mette, le parole sono in orizzontale; chi
      // l'aveva lì la ritrova in alto, in mezzo
      final letta = !_ancheInBasso
          ? vecchia
          : (bordo == 'left' || bordo == 'right'
              ? null
              : (sua?.isNotEmpty == true ? sua : (basso ? null : vecchia)));
      x = double.tryParse(letta ?? '') ?? .5;
    }
    if (!mounted || _presa != null) return;
    _metti(_ancheInBasso && basso, x);
    if (!_ancheInBasso) _salvaPosto();
  }

  void _metti(bool basso, double x) {
    x = x.clamp(_da, _a).toDouble();
    setState(() {
      _inBasso = basso;
      _x = x;
    });
    _posti[ffi] = (basso, x);
    Future.microtask(() => barraInBasso(ffi).value = basso);
    // ponytail: vale per tutta la finestra, anche per le altre schede
    sottoMessaggi = basso ? 78 : 22;
  }

  void _salvaPosto() {
    void scrivi(String nome, String valore) => bind.sessionPeerOption(
        sessionId: ffi.sessionId, name: nome, value: valore);
    scrivi(kOptionRemoteMenubarEdge, _inBasso ? 'bottom' : 'top');
    scrivi(kOptionRemoteMenubarFraction, '$_x');
    if (!_ancheInBasso) scrivi('remote-menubar-drag-x', '$_x');
  }

  RenderBox get _barra =>
      _questa.currentContext!.findRenderObject() as RenderBox;

  void _trascina(Offset puntatore) {
    final area = context.findRenderObject() as RenderBox;
    final qui = area.globalToLocal(puntatore);
    final corsa = area.size.width - _barra.size.width;
    // vicino alla metà non salta avanti e indietro
    final basso =
        _ancheInBasso && qui.dy > area.size.height / 2 + (_inBasso ? -25 : 25);
    _metti(basso, corsa <= 0 ? .5 : (qui.dx - _presa!.dx) / corsa);
  }

  void _sposta(double di) {
    _metti(_inBasso, _x! + di);
    _salvaPosto();
  }

  // Quando si chiude

  bool _sopraImmagine = false;
  Timer? _chiude;
  StreamSubscription? _aperture;

  /// Da sola, dopo cinque secondi con il puntatore sull'immagine.
  void _conta() {
    _chiude?.cancel();
    _chiude = Timer(const Duration(seconds: 5), () {
      if (!stato.pin && _sopraImmagine && _aperto == null && _presa == null) {
        stato.collapse.value = true;
      }
    });
  }

  void _fissa() {
    stato.switchPin();
    dici(translate(stato.pin
        ? 'Now the toolbar stays open'
        : 'Now it closes by itself after 5 seconds'));
    _conta();
  }

  void _intero() {
    final si = stateGlobal.fullscreen.isFalse;
    stateGlobal.setFullscreen(si);
    if (si) {
      dici(translate('To exit, press the button in the toolbar again'));
    }
  }

  void _riduci() =>
      WindowController.fromWindowId(stateGlobal.windowId).minimize();

  /// Con la finestra ridotta dal suo pulsante non serve; su Mac una finestra a
  /// schermo intero non si riduce.
  bool get _conRiduci => stateGlobal.fullscreen.isTrue && !isMacOS;

  // Da quanto registra

  Timer? _secondi;

  void _rifai() {
    if (mounted) setState(() {});
  }

  void _registrazione() {
    final m = ffi.recordingModel;
    if (m.start) {
      _inizi[m] ??= DateTime.now();
      _secondi ??= Timer.periodic(const Duration(seconds: 1), (_) => _rifai());
    } else {
      _inizi[m] = null;
      _secondi?.cancel();
      _secondi = null;
    }
    _rifai();
  }

  String get _tempo {
    final ora = DateTime.now();
    final d = ora.difference(_inizi[ffi.recordingModel] ?? ora).inSeconds;
    String due(int n) => '$n'.padLeft(2, '0');
    return '${d < 3600 ? '' : '${d ~/ 3600}:'}'
        '${due(d ~/ 60 % 60)}:${due(d % 60)}';
  }

  // I menu

  String? _aperto;
  NavigatorState? _nav;

  /// Con un menu aperto: per smettere di guardare quello che gli succede
  /// intorno.
  VoidCallback? _guardia;

  Future<void> _apri(String quale, List<Voce> Function() voci,
      {bool colonne = false}) async {
    _nav = Navigator.of(context, rootNavigator: true);
    s.apre();
    setState(() => _aperto = quale);
    // a menu chiuso il puntatore di là va dov'è quello di qui
    final mouse = GestureBinding.instance.pointerRouter;
    void segue(PointerEvent e) => ffi.inputModel.lastMousePos = e.position;
    mouse.addGlobalRoute(segue);
    // ponytail: un avviso del collegamento si apre sotto ai menu e nessuno dice
    // quando arriva; si guarda ogni tanto
    final avvisi = Timer.periodic(const Duration(milliseconds: 300), (_) {
      if (ffi.dialogManager.aperto || ffi.closed) _chiudiMenu();
    });
    _guardia = () {
      _guardia = null;
      avvisi.cancel();
      mouse.removeGlobalRoute(segue);
    };
    try {
      await apriMenu(context, rettangolo(_questa.currentContext!), voci,
          centro: true,
          inSu: _inBasso,
          largo: colonne ? null : 356,
          colonne: colonne,
          ascolta: s);
    } finally {
      _guardia?.call();
      if (mounted) {
        setState(() => _aperto = null);
        ffi.inputModel.refreshMousePos();
        _conta();
      }
    }
  }

  void _chiudiMenu() {
    if (_nav?.mounted == true) _nav!.popUntil((r) => r is PageRoute);
  }

  /// Quello che in barra non ci sta.
  List<Voce> _vociAltro() => [
        if (s.conModo && _livello >= 3)
          sceltaVoce('Mode', _modi, s.guarda, s.scegliGuarda, sopra: 4),
        if (s.soloGuarda && _livello >= 3)
          Voce(translate('Only watch'), icona: 'occhio', ferma: true),
        if (s.piuSchermi && _livello >= 4)
          sceltaVoce(_nomeSchermi, s.schermi, s.schermo, s.vaiASchermo),
        if (s.conModo)
          Voce(translate('Keyboard'),
              icona: 'tasti',
              fine: translate('Keyboard'),
              altre: () => vociTastiera(s)),
        if (_livello >= 2)
          Voce(translate('Chat'),
              icona: 'chat',
              fine: tastiDi(kShortcutActionToggleChat),
              vai: s.chat,
              coda: _conti.isEmpty
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: _conti)),
        if (s.conRegistra && !ffi.recordingModel.start)
          Voce(translate('Record'),
              icona: 'rec',
              fine: tastiDi(kShortcutActionToggleRecording),
              vai: s.registra),
        Voce(_direPuntina,
            icona: 'puntina',
            fine: tastiDi(kShortcutActionPinToolbar),
            fineIcona: stato.pin ? 'ok' : null,
            vai: _fissa),
        if (_conRiduci) Voce(translate('Minimize'), icona: 'meno', vai: _riduci)
      ];

  String get _direPuntina =>
      translate(stato.pin ? 'The toolbar stays open' : 'Pin Toolbar');

  static List<(bool, String)> get _modi =>
      [(false, translate('Use')), (true, translate('Watch'))];

  String get _nomeSchermi =>
      s.normale ? 'Screens of the other computer' : 'Camera';

  /// Una chiamata in corso e i messaggi da leggere.
  List<Conta> get _conti {
    final messaggi = UnreadChatCountState.find(widget.id).value;
    final chiamata = switch (ffi.chatModel.voiceCallStatus.value) {
      VoiceCallStatus.connected => 'On a call',
      VoiceCallStatus.waitingForResponse => 'Waiting',
      _ => null
    };
    return [
      if (chiamata != null) Conta('', icona: 'tel', dire: translate(chiamata)),
      if (messaggi > 0)
        Conta('$messaggi', dire: traduci('Messages to read: {}', messaggi))
    ];
  }

  // I pezzi della barra: quanto è largo e cos'è.

  static TextStyle get _stile => inter(13.5, peso: w600);
  static final _cifre =
      _stile.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static double _largo(String testo) => larghezza(testo, _stile).ceilToDouble();

  static (double, Widget) _comando(String testo,
      {(double, Widget)? prima,
      String? icona,
      double lato = 19,
      List<Conta> conti = const [],
      required double lati,
      String? dire,
      String? aiuto,
      bool pieno = false,
      bool aperto = false,
      bool diFila = false,
      required VoidCallback vai}) {
    final pezzi = <(double, Widget)>[
      if (prima != null) prima,
      if (icona != null) (lato, Icona(icona, lato: lato)),
      if (testo.isNotEmpty)
        (_largo(testo), Text(testo, maxLines: 1, softWrap: false)),
      for (final n in conti)
        (max(18.0, larghezza(n.testo, inter(12, peso: w700)).ceil() + 6.0), n)
    ];
    return (
      pezzi.fold(lati * 2 + 7 * (pezzi.length - 1), (a, p) => a + p.$1),
      Tocco(
          vai: vai,
          // al posto di quello che c'è scritto, quindi anche i numeri
          dire: dire == null
              ? null
              : [dire, for (final n in conti) n.dire].join(', '),
          aiuto: aiuto,
          raggio: 11,
          diFila: diFila,
          figlio: (context, sopra, _) {
            final c = Colori.di(context);
            return AnimatedContainer(
                duration: durata(context, 150),
                height: 38,
                padding: EdgeInsets.symmetric(horizontal: lati),
                decoration: BoxDecoration(
                    color: pieno
                        ? (sopra ? Color.lerp(c.p3, c.t, .18) : c.p3)
                        : (sopra || aperto ? c.p3 : c.p3.withOpacity(0)),
                    borderRadius: BorderRadius.circular(11)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final (i, p) in pezzi.indexed) ...[
                    if (i > 0) const SizedBox(width: 7),
                    p.$2
                  ]
                ]));
          })
    );
  }

  /// Una cosa da sapere, che non si preme.
  static (double, Widget) _etichetta(
          Colori c, String icona, String testo, double lati) =>
      (
        lati * 2 + 19 + 7 + _largo(testo),
        Padding(
            padding: EdgeInsets.symmetric(horizontal: lati),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icona(icona, lato: 19, colore: c.t2),
              const SizedBox(width: 7),
              Text(testo,
                  maxLines: 1, softWrap: false, style: TextStyle(color: c.t2))
            ]))
      );

  static (double, Widget) _icona(String icona, String dire, VoidCallback vai,
          {bool? scelto, double grande = 19}) =>
      (
        34,
        PulsanteIcona(icona,
            dire: dire, vai: vai, scelto: scelto, grande: grande)
      );

  static (double, Widget) _segmenti<T>(
          String dire, List<(T, String)> voci, T scelto, void Function(T)? vai,
          {required double lati, String Function(T)? esteso}) =>
      (
        Segmenti.serve(voci.map((v) => v.$2), lati: lati),
        Segmenti<T>(voci,
            dire: translate(dire),
            scelto: scelto,
            vai: vai,
            lati: lati,
            esteso: esteso)
      );

  /// Quello che c'è in barra. A ogni livello qualcosa in meno (e si trova in
  /// «Altro») o più stretto, nell'ordine del disegno: 1 registra, tastiera,
  /// puntina, riduci; 2 chat; 3 usa o guarda; 4 schermi; 5 restano le parole,
  /// senza icone; 6 la presa; 7 margini; per le lingue con parole lunghe anche
  /// 8 «Scollega» è una x; 9 restano le icone, senza parole.
  List<(double, Widget)> _pezzi(Colori c, int l) {
    final lati = l >= 7 ? 7.0 : (l >= 1 ? 9.0 : 11.0);
    (double, Widget) menu(
        String testo, String icona, List<Voce> Function() voci,
        {List<Conta> conti = const [], bool colonne = false}) {
      final nome = translate(testo), corto = l >= 9;
      return _comando(corto ? '' : nome,
          icona: l < 5 || corto ? icona : null,
          lati: lati,
          conti: conti,
          dire: corto ? nome : null,
          aiuto: corto ? nome : null,
          aperto: _aperto == testo,
          vai: () => _apri(testo, voci, colonne: colonne));
    }

    (double, Widget) linea(double margine) => (
          margine * 2 + 1,
          Container(
              width: 1,
              height: 22,
              color: c.ln,
              margin: EdgeInsets.symmetric(horizontal: margine))
        );

    final (double, Widget)? modo = l >= 3
        ? null
        : s.conModo
            ? _segmenti('Mode', _modi, s.guarda, s.scegliGuarda,
                lati: l >= 1 ? 10 : 12)
            : s.soloGuarda
                ? _etichetta(c, 'occhio', translate('Only watch'), lati)
                : null;
    final schermi = s.piuSchermi && l < 4;
    final conti = _conti, registra = ffi.recordingModel.start;
    return [
      if (l < 6) (24, _maniglia(c)),
      if (modo != null) modo,
      if (schermi) ..._schermi(modo != null ? 4 : 0),
      if (modo != null || schermi) linea(5),
      menu('Actions', 'fulmine', () => vociAzioni(s), colonne: s.normale),
      menu('Screen', 'vista', () => vociSchermo(s)),
      if (s.conModo && l < 1) menu('Keyboard', 'tasti', () => vociTastiera(s)),
      if (l < 2)
        _comando(translate('Chat'),
            icona: 'chat', lati: lati, conti: conti, vai: s.chat),
      if (registra && s.conRegistra)
        _ferma(l, lati)
      else if (s.conRegistra && l < 1)
        _comando(translate('Record'),
            icona: 'rec', lati: lati, vai: s.registra),
      if (l >= 1)
        menu('More', 'punti', _vociAltro,
            // nella più stretta uno solo: prima i messaggi
            conti: l < 2
                ? const []
                : (l < 5 ? conti : conti.reversed.take(1).toList())),
      linea(l >= 7 ? 3 : 5),
      if (l < 1) _icona('puntina', _direPuntina, _fissa, scelto: stato.pin),
      _icona(
          'pieno',
          translate(
              stateGlobal.fullscreen.isTrue ? 'Exit Fullscreen' : 'Fullscreen'),
          _intero,
          scelto: stateGlobal.fullscreen.isTrue,
          grande: 20),
      if (_conRiduci && l < 1) _icona('meno', translate('Minimize'), _riduci),
      _icona(_inBasso ? 'giu' : 'su', translate('Hide Toolbar'),
          () => stato.switchCollapse(ffi.sessionId)),
      _scollega(l >= 8, lati)
    ];
  }

  List<(double, Widget)> _schermi(double prima) {
    final tutti = s.schermi, adesso = s.schermo;
    void vai(int i) => s.vaiASchermo(i, seguimi: false);
    final (largo, scelta) =
        bind.mainGetUserDefaultOption(key: kKeyShowMonitorsToolbar) == 'Y'
            ? _segmenti(
                _nomeSchermi,
                [
                  for (final (i, nome) in tutti)
                    (i, i == kAllDisplayValue ? nome : '${i + 1}')
                ],
                adesso,
                vai,
                lati: 12,
                esteso: s.nomeSchermo)
            : (
                // il testo, i margini e la freccia
                larghezza(s.nomeSchermo(adesso), inter(14, peso: w600))
                        .ceilToDouble() +
                    48,
                Tendina(tutti,
                    dire: translate(_nomeSchermi),
                    scelto: adesso,
                    alto: 38,
                    vai: vai)
              );
    return [
      (
        prima + largo,
        Padding(
            padding: EdgeInsetsDirectional.only(start: prima), child: scelta)
      ),
      if (mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMainToolbar))
        _dopo(9)
    ];
  }

  /// Un pulsante solo, per chi passa spesso da uno schermo all'altro.
  (double, Widget) _dopo(double lati) {
    final dire =
        '${translate(s.normale ? 'Switch display' : 'Camera')} (${s.quale})';
    return _comando(s.quale,
        icona: 'pc',
        lato: 18,
        lati: lati,
        dire: dire,
        aiuto: dire,
        diFila: true,
        vai: s.schermoDopo);
  }

  Color get _rosso => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFFF4D4F)
      : const Color(0xFFD93A3F);

  /// Mentre registra resta in barra anche quando è strettissima.
  (double, Widget) _ferma(int l, double lati) {
    final dire = translate('Stop recording'), tempo = _tempo;
    final parola = l < 1 ? translate('Stop') : '';
    // largo come se fossero tutti zeri: i numeri cambiano, il resto sta fermo
    final largo =
        larghezza(tempo.replaceAll(RegExp(r'\d'), '0'), _cifre).ceilToDouble();
    final (double, Widget) dentro = l >= 5
        ? (
            11,
            Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                    color: _rosso, borderRadius: BorderRadius.circular(2.5)))
          )
        : (
            16 + largo + (parola.isEmpty ? 0 : 7 + _largo(parola)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Batte(figlio: Pallino(_rosso, lato: 9)),
              const SizedBox(width: 7),
              if (parola.isNotEmpty) ...[
                Text(parola, maxLines: 1, softWrap: false),
                const SizedBox(width: 7)
              ],
              SizedBox(
                  width: largo,
                  child:
                      Text(tempo, maxLines: 1, softWrap: false, style: _cifre))
            ])
          );
    return _comando('',
        prima: dentro,
        lati: l >= 5 ? 13 : lati,
        pieno: true,
        dire: dire,
        aiuto: dire,
        vai: s.registra);
  }

  (double, Widget) _scollega(bool corta, double lati) {
    final testo = translate('Disconnect');
    return (
      corta ? 38 : _largo(testo) + lati * 2,
      Pulsante(corta ? '' : testo,
          tono: Tono.rosso,
          icona: corta ? 'x' : null,
          dire: corta ? testo : null,
          aiuto: corta ? testo : null,
          alto: 38,
          raggio: 11,
          corpo: 13.5,
          lati: EdgeInsets.symmetric(horizontal: corta ? 9 : lati),
          vai: s.scollega)
    );
  }

  /// La presa: si trascina con il mouse, si sposta con le frecce.
  Widget _maniglia(Colori c) {
    String percento(double di) =>
        '${((_x! + di).clamp(_da, _a) * 100).round()}%';
    return GestureDetector(
        onPanDown: (d) =>
            setState(() => _presa = _barra.globalToLocal(d.globalPosition)),
        onPanUpdate: (d) => _trascina(d.globalPosition),
        onPanCancel: () => setState(() => _presa = null),
        onPanEnd: (_) {
          setState(() => _presa = null);
          _salvaPosto();
          _conta();
        },
        child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _sposta(-.05),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _sposta(.05)
            },
            child: MergeSemantics(
                child: Semantics(
                    value: percento(0),
                    increasedValue: percento(.05),
                    decreasedValue: percento(-.05),
                    onIncrease: () => _sposta(.05),
                    onDecrease: () => _sposta(-.05),
                    child: Aiuto(
                        translate('Drag to move the toolbar'),
                        dito: false,
                        Tocco(
                            vai: () {},
                            dire: translate('Move the toolbar'),
                            raggio: 8,
                            preme: false,
                            figlio: (context, _, __) => MouseRegion(
                                cursor: _presa == null
                                    ? SystemMouseCursors.grab
                                    : SystemMouseCursors.grabbing,
                                child: SizedBox(
                                    width: 24,
                                    height: 38,
                                    child: Center(
                                        child: SvgPicture.string(_seiPunti,
                                            width: 10,
                                            height: 18,
                                            excludeFromSemantics: true,
                                            colorFilter: ColorFilter.mode(c.t2,
                                                BlendMode.srcIn)))))))))));
  }

  static const _seiPunti =
      "<svg viewBox='0 0 10 18' fill='none' stroke='#000' stroke-width='2.6' "
      "stroke-linecap='round'><path d='M2 3h.01M8 3h.01M2 9h.01M8 9h.01"
      "M2 15h.01M8 15h.01'/></svg>";

  /// Chiusa: come riaprirla e, se è stato chiesto, lo schermo dopo.
  List<(double, Widget)> get _chiusa => [
        _comando(translate('Show controls'),
            prima: ffi.recordingModel.start
                ? (
                    9,
                    Semantics(
                        label: translate('Recording now'),
                        child: Batte(figlio: Pallino(_rosso, lato: 9)))
                  )
                : null,
            icona: _inBasso ? 'su' : 'giu',
            lato: 18,
            lati: 11,
            vai: () => stato.switchCollapse(ffi.sessionId)),
        if (s.piuSchermi &&
            mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMainToolbar) &&
            mainGetLocalBoolOptionSync(kOptionAllowMonitorSwitchMinToolbar))
          _dopo(11)
      ];

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([s.modello, s]),
      builder: (context, _) => Obx(() {
            final chiusa = stato.collapse.value, x = _x;
            // dentro al LayoutBuilder i cambiamenti non si sentono: quello che
            // lì si guarda si legge anche qui
            [stato.pin, stateGlobal.fullscreen.value, s.schermo, s.piuSchermi];
            _conti;
            if (stato.initialized.isFalse || stato.hide.isTrue || x == null) {
              return const SizedBox();
            }
            return LayoutBuilder(builder: (context, area) {
              final c = Colori.di(context);
              double serve(List<(double, Widget)> l) =>
                  l.fold(14.0 + 2 * (l.length - 1), (a, p) => a + p.$1);
              var pezzi = chiusa ? _chiusa : _pezzi(c, _livello = 0);
              // un po' d'aria ai lati, o sembra tagliata
              while (!chiusa &&
                  _livello < 9 &&
                  serve(pezzi) > area.maxWidth - 24) {
                pezzi = _pezzi(c, ++_livello);
              }
              return Align(
                  alignment: Alignment(x * 2 - 1, _inBasso ? 1 : -1),
                  // se non ci stanno neanche le sole icone, più piccole
                  child: FittedBox(
                      key: _questa,
                      fit: BoxFit.scaleDown,
                      child: _corpo(c, pezzi)));
            });
          }));

  Widget _corpo(Colori c, List<(double, Widget)> pezzi) {
    const tondo = Radius.circular(17);
    return Semantics(
        container: true,
        explicitChildNodes: true,
        label: translate('Session controls'),
        child: FocusTraversalGroup(
            child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                decoration: BoxDecoration(
                    color: c.p1,
                    borderRadius: _inBasso
                        ? const BorderRadius.vertical(top: tondo)
                        : const BorderRadius.vertical(bottom: tondo),
                    boxShadow: [
                      BoxShadow(
                          color: const Color(0x66000000),
                          blurRadius: 34,
                          offset: Offset(0, _inBasso ? -12 : 12))
                    ]),
                child: DefaultTextStyle(
                    style: _stile.copyWith(color: c.t),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final (i, p) in pezzi.indexed) ...[
                        if (i > 0) const SizedBox(width: 2),
                        p.$2
                      ]
                    ])))));
  }
}
