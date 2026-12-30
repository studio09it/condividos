import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';

import 'scorciatoie.dart';
import 'stile.dart';

// CondividOS: i menu e i messaggi brevi delle finestre nuove.

/// Come translate, con un valore al posto di {}: va bene anche se il valore
/// contiene delle graffe, che translate prenderebbe per un altro segnaposto.
String traduci(String chiave, Object valore) =>
    translate(chiave.replaceFirst('{}', '{\u0001}'))
        .replaceFirst('\u0001', '$valore');

/// Una riga di menu. Con il solo testo è un titoletto.
class Voce {
  const Voce(this.testo,
      {this.vai,
      this.icona,
      this.scelta,
      this.sotto,
      this.fine,
      this.fineIcona,
      this.rosso = false,
      this.resta = false,
      this.ferma = false,
      this.acceso,
      this.coda,
      this.altre,
      this.accanto})
      : pezzo = null;

  /// Al posto della riga un pezzo qualsiasi: una scelta, un cursore. Riceve
  /// come far rifare il menu dopo un cambiamento.
  const Voce.pezzo(Widget Function(VoidCallback aggiorna) this.pezzo)
      : testo = ' ',
        vai = null,
        icona = null,
        scelta = null,
        sotto = null,
        fine = null,
        fineIcona = null,
        rosso = false,
        resta = false,
        ferma = false,
        acceso = null,
        coda = null,
        altre = null,
        accanto = null;

  static const linea = Voce('');

  final String testo;
  final FutureOr<void> Function()? vai;
  final String? icona;
  final Widget Function(VoidCallback)? pezzo;

  /// Da scegliere fra più: con la spunta davanti, o il suo posto vuoto.
  final bool? scelta;

  /// Spiegazione sotto il testo; testo a fine riga (con [altre] è invece il
  /// titolo di quelle voci); icona verde a fine riga, per le voci accese che
  /// davanti hanno già la loro icona.
  final String? sotto, fine, fineIcona;
  final bool rosso;

  /// Il menu resta aperto: serve alle voci che si accendono e si spengono.
  final bool resta;

  /// C'è, ma ora non si può usare.
  final bool ferma;

  /// Con l'interruttore a fine riga; il menu resta aperto.
  final bool? acceso;

  /// Un pezzo a fine riga: quanti messaggi, cosa c'è dentro.
  final Widget? coda;

  /// Voci che prendono il posto di queste.
  final List<Voce> Function()? altre;

  /// Un secondo pulsante sulla stessa riga: icona, cosa fa, azione.
  final (String, String, VoidCallback)? accanto;

  bool get _titolo =>
      vai == null && altre == null && acceso == null && pezzo == null && !ferma;
}

/// Apre un menu sotto [dove], allineato al suo inizio o alla sua fine; con un
/// rettangolo vuoto si apre in quel punto. L'azione parte a menu chiuso.
///
/// Con [accanto], se sotto non ci sta si mette di fianco a [dove]: salendo
/// coprirebbe quello di cui parla.
///
/// Per i menu della barra di una sessione: [centro] lo mette in mezzo, sempre
/// sotto, o sempre sopra con [inSu]; [largo] ne fissa la larghezza; [colonne]
/// mette i gruppi (ognuno comincia con un titoletto) uno accanto all'altro.
/// Quando [ascolta] avvisa, le voci si rifanno.
Future<void> apriMenu(
    BuildContext context, Rect dove, List<Voce> Function() voci,
    {bool aFine = false,
    bool accanto = false,
    bool centro = false,
    bool inSu = false,
    double? largo,
    bool colonne = false,
    Listenable? ascolta}) async {
  final aDestra = aFine != daDestra(context);
  // dalle misure della finestra a quelle del livello dei menu (su Linux c'è la cornice)
  final livello =
      Navigator.of(context).overlay!.context.findRenderObject() as RenderBox;
  dove = livello.globalToLocal(dove.topLeft) & dove.size;
  final posto = _Posto(dove, aDestra, accanto, centro, inSu, largo, colonne);
  VoidCallback? poi;
  final pagine = Navigator.of(context, rootNavigator: true);
  final menu = RawDialogRoute(
      barrierLabel: translate('Close'),
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (context, _, __) => CustomSingleChildLayout(
          delegate: posto,
          child: _Menu(voci, (v) {
            poi = v;
            Navigator.of(context).pop();
          }, largo != null || colonne, centro, colonne, ascolta)));
  final chiuso = pagine.push(menu);
  // Le finestrelle non sono pagine, e a ogni pagina nuova il Navigator le
  // rimette sopra: il menu di una scheda, o di una finestrella, ci finirebbe
  // sotto. Lo fa anche appena la pagina è entrata, quindi si aspetta quello.
  scheduleMicrotask(() {
    if (!menu.isActive) return;
    pagine.overlay!
        .rearrange(menu.overlayEntries, below: menu.overlayEntries.first);
  });
  await chiuso;
  poi?.call();
}

/// Il rettangolo di un widget nella finestra, per aprirci sotto un menu.
Rect rettangolo(BuildContext context) {
  final box = context.findRenderObject() as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

class _Posto extends SingleChildLayoutDelegate {
  _Posto(this.dove, this.aDestra, this.accanto, this.centro, this.inSu,
      this.largo, this.colonne);
  final Rect dove;
  final bool aDestra, accanto, centro, inSu, colonne;
  final double? largo;

  /// Dove comincia: se è salito per starci, lì resta anche con meno voci.
  double _alto = double.infinity;

  /// Deciso all'apertura: di fianco (1 dopo, -1 prima), perché sotto non ci sta.
  int? _fianco;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints spazio) {
    final ci = max(0.0, spazio.maxWidth - 24);
    final fissa =
        colonne ? (spazio.maxWidth >= 1000 ? 948.0 : 480.0) : this.largo;
    return BoxConstraints(
        minWidth: min(fissa ?? 268, ci),
        maxWidth: min(fissa ?? 360, ci),
        maxHeight: max(
            0,
            inSu
                ? dove.top - 18
                : spazio.maxHeight - (centro ? dove.bottom + 18 : 24)));
  }

  @override
  Offset getPositionForChild(Size finestra, Size menu) {
    final fianco = _fianco ??= !accanto ||
            dove.isEmpty ||
            dove.bottom + menu.height + 18 <= finestra.height
        ? 0
        : dove.right + menu.width + 18 <= finestra.width
            ? 1
            : (dove.left - menu.width - 18 >= 0 ? -1 : 0);
    final x = centro
        ? dove.center.dx - menu.width / 2
        : switch (fianco) {
            1 => dove.right + 6,
            -1 => dove.left - menu.width - 6,
            _ => aDestra && !dove.isEmpty ? dove.right - menu.width : dove.left
          };
    _alto = [
      _alto,
      dove.isEmpty || fianco != 0 ? dove.top : dove.bottom + 6,
      finestra.height - menu.height - 12
    ].reduce(min);
    return Offset(max(12, min(x, finestra.width - menu.width - 12)),
        max(12, inSu ? dove.top - 6 - menu.height : _alto));
  }

  @override
  bool shouldRelayout(_Posto prima) =>
      prima.dove != dove || prima.aDestra != aDestra;
}

class _Menu extends StatefulWidget {
  const _Menu(this.voci, this.chiudi, this.fisso, this.sessione, this.colonne,
      this.ascolta);
  final List<Voce> Function() voci;
  final void Function(VoidCallback poi) chiudi;
  final bool fisso, sessione, colonne;
  final Listenable? ascolta;

  @override
  State<_Menu> createState() => _MenuState();
}

class _MenuState extends State<_Menu> {
  final _nodo = FocusScopeNode();
  final _dentro = <Voce>[];
  final _questa = GlobalKey();
  Voce? _scelta, _torna;

  @override
  void initState() {
    super.initState();
    widget.ascolta?.addListener(_rifai);
    // in un elenco lungo (le lingue) si parte da quella di adesso
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _questa.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: .5);
    });
  }

  @override
  void dispose() {
    widget.ascolta?.removeListener(_rifai);
    _nodo.dispose();
    super.dispose();
  }

  void _rifai() {
    if (mounted) setState(() {});
  }

  Future<void> _premi(Voce v) async {
    if (v.altre != null) {
      setState(() => _dentro.add(v));
    } else if (v.resta || v.acceso != null) {
      final fatto = v.vai!();
      _rifai();
      if (fatto is! Future) return;
      // intanto si era già ridisegnato com'era prima
      await fatto;
      _rifai();
    } else {
      widget.chiudi(v.vai!);
    }
  }

  Widget _riga(Voce v) {
    // quelli della barra di una sessione hanno righe un po' più alte
    final c = Colori.di(context), sessione = widget.sessione;
    final piccolo = sessione ? 12.5 : 12.0;
    if (v.pezzo != null) return v.pezzo!(_rifai);
    if (v.testo.isEmpty) {
      return Container(
          height: 1,
          color: c.ln,
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6));
    }
    final fine = v.fine == null || v.altre != null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Text(v.fine!,
                // i tasti si leggono sempre da sinistra a destra
                textDirection: v.fine!.startsWith(RegExp('[⌃⇧⌥⌘]|Ctrl|Alt'))
                    ? TextDirection.ltr
                    : null,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(piccolo, colore: c.t2)));
    if (v._titolo) {
      return Padding(
          padding: EdgeInsets.fromLTRB(10, 8, 10, sessione ? 5 : 4),
          child: Row(children: [
            Expanded(
                child: Text(v.testo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // con l'ID accanto è il nome di un computer
                    style: v.fine == null
                        ? inter(piccolo,
                            peso: sessione ? w600 : w500, colore: c.t2)
                        : inter(12, peso: w700, colore: c.t))),
            // al posto dell'ID ci può essere un indirizzo, anche lungo
            if (fine != null)
              ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190), child: fine)
          ]));
    }
    final spenta = v.ferma || v.vai == null && v.altre == null;
    final riga = Tocco(
        key: identical(v, _scelta) ? _questa : null,
        vai: spenta ? null : () => _premi(v),
        dire: identical(v, _torna) ? '${translate('Back')}: ${v.testo}' : null,
        scelto: v.scelta ?? (v.fineIcona != null ? true : null),
        acceso: v.acceso,
        raggio: 10,
        dentro: true,
        preme: false,
        figlio: (context, sopra, fuoco) => Container(
            constraints: BoxConstraints(
                minHeight: sessione ? (v.acceso == null ? 36 : 38) : 34),
            padding: EdgeInsets.symmetric(
                horizontal: 10, vertical: sessione && v.acceso != null ? 5 : 6),
            decoration: BoxDecoration(
                color: sopra || fuoco ? c.p3 : null,
                borderRadius: BorderRadius.circular(10)),
            child: DefaultTextStyle.merge(
                style: TextStyle(
                    color: v.rosso
                        ? c.rosso
                        : (spenta ? c.t.withOpacity(.78) : null)),
                child: Row(children: [
                  if (v.scelta != null)
                    SizedBox(
                        width: 20,
                        height: 20,
                        child: v.scelta! ? Icona('ok', colore: c.vt) : null)
                  else if (v.icona != null)
                    Icona(v.icona!, lato: sessione ? 19 : 20),
                  if (v.scelta != null || v.icona != null)
                    SizedBox(width: sessione ? 10 : 11),
                  Expanded(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(v.testo,
                            style: identical(v, _torna)
                                ? const TextStyle(fontWeight: w700)
                                : null),
                        if (v.sotto != null)
                          Text(v.sotto!,
                              style: inter(12.5,
                                  colore: spenta ? c.t2.withOpacity(.7) : c.t2))
                      ])),
                  if (v.coda != null)
                    Padding(
                        padding: const EdgeInsetsDirectional.only(start: 12),
                        child: v.coda!),
                  if (fine != null) fine,
                  if (v.acceso != null)
                    Padding(
                        padding: const EdgeInsetsDirectional.only(start: 12),
                        child: Levetta(v.acceso!, ferma: spenta)),
                  if (v.altre != null)
                    Padding(
                        padding: EdgeInsetsDirectional.only(
                            start: v.coda == null ? 14 : 4),
                        child: Icona('dx', lato: 18, colore: c.t2)),
                  if (v.fineIcona != null)
                    Padding(
                        padding: const EdgeInsetsDirectional.only(start: 14),
                        child: Icona(v.fineIcona!, colore: c.vt))
                ]))));
    if (v.accanto == null) return riga;
    final (icona, dire, vai) = v.accanto!;
    return Row(children: [
      Expanded(child: riga),
      PulsanteIcona(icona,
          dire: dire, grande: 18, vai: () => widget.chiudi(vai))
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final fisso = widget.fisso, sessione = widget.sessione;
    final torna = Voce(_dentro.lastOrNull?.fine ?? translate('Back'),
        icona: 'sx', resta: true, vai: _dentro.removeLast);
    // qui il titolo si stacca da sé, senza linea
    _torna = sessione && _dentro.isNotEmpty ? torna : null;
    final voci = _dentro.isEmpty
        ? widget.voci()
        : [torna, if (!sessione) Voce.linea, ..._dentro.last.altre!()];
    // con più gruppi le scelte sono più d'una
    _scelta = voci.where((v) => v.scelta == true).firstOrNull;
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowDown): _nodo.nextFocus,
          const SingleActivator(LogicalKeyboardKey.arrowUp): _nodo.previousFocus
        },
        child: FocusScope(
            node: _nodo,
            autofocus: true,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    color: c.p2,
                    borderRadius: BorderRadius.circular(sessione ? 18 : 16),
                    border: Border.all(color: c.ln),
                    boxShadow: [
                      BoxShadow(
                          color: c.ombra,
                          blurRadius: sessione ? 60 : 50,
                          offset: Offset(0, sessione ? 24 : 18))
                    ]),
                child: DefaultTextStyle(
                    style: inter(14, colore: c.t),
                    child: SingleChildScrollView(
                        padding: EdgeInsets.all(fisso ? 8 : 6),
                        // voci diverse: il fuoco non resta su una a caso
                        child: KeyedSubtree(
                            key: ValueKey(_dentro.length),
                            child: widget.colonne && _dentro.isEmpty
                                ? _aColonne(voci)
                                : fisso
                                    ? _colonna(voci)
                                    : IntrinsicWidth(
                                        child: _colonna(voci))))))));
  }

  Widget _colonna(List<Voce> voci) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: voci.map(_riga).toList());

  Widget _aColonne(List<Voce> voci) {
    final gruppi = <List<Voce>>[];
    for (final v in voci) {
      if (v._titolo || gruppi.isEmpty) gruppi.add([]);
      gruppi.last.add(v);
    }
    return LayoutBuilder(builder: (context, spazio) {
      final n = min(gruppi.length, spazio.maxWidth > 700 ? 4 : 2);
      return Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < gruppi.length; i += n)
          Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var j = i; j < i + n; j++) ...[
                  // la matita a fine riga è di questa colonna
                  if (j > i) const SizedBox(width: 12),
                  Expanded(
                      child: j < gruppi.length
                          // con le frecce si scende lungo la colonna
                          ? FocusTraversalGroup(child: _colonna(gruppi[j]))
                          : const SizedBox())
                ]
              ]))
      ]);
    });
  }
}

OverlayEntry? _detto;
Timer? _basta;
bool Function(KeyEvent)? _ripensa;

/// Spazio sotto i messaggi: più alto quando c'è la barra della selezione.
double sottoMessaggi = 22;

/// Chi mostra le finestrelle in questa finestra. Nelle finestre con più schede
/// è quello della scheda aperta: ogni collegamento ha il suo.
OverlayDialogManager Function() gestore = () => gFFI.dialogManager;

/// Messaggio breve in basso, uno alla volta. Con [annulla] resta più a lungo e
/// ha il pulsante per tornare indietro; [bene] falso toglie la spunta.
void dici(String testo,
    {VoidCallback? annulla, bool bene = true, Duration? tempo}) {
  final sopra = globalKey.currentState?.overlay;
  if (sopra == null) return;
  zitto();
  final basso = sottoMessaggi;
  _detto = OverlayEntry(builder: (context) {
    // con una finestrella aperta sta in alto, per non coprirne i pulsanti; si
    // guarda qui perché chi salva la chiude subito dopo averlo detto
    final inAlto = gestore().aperto;
    return Align(
        alignment: inAlto ? Alignment.topCenter : Alignment.bottomCenter,
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, inAlto ? 16 : 0, 16, inAlto ? 0 : basso),
            child: _Messaggio(testo, annulla, bene)));
  });
  sopra.insert(_detto!);
  if (annulla != null) {
    // con Tab qui non si arriva: vale la scorciatoia di sempre, tranne mentre si
    // scrive, dove annulla quello che si è scritto
    _ripensa = (e) {
      final k = HardwareKeyboard.instance;
      if (e is! KeyDownEvent ||
          e.logicalKey != LogicalKeyboardKey.keyZ ||
          k.isShiftPressed ||
          !(isMacOS ? k.isMetaPressed : k.isControlPressed) ||
          FocusManager.instance.primaryFocus?.context
                  ?.findAncestorWidgetOfExactType<EditableText>() !=
              null) {
        return false;
      }
      zitto();
      annulla();
      return true;
    };
    HardwareKeyboard.instance.addHandler(_ripensa!);
  }
  _basta = Timer(
      tempo ?? Duration(milliseconds: annulla == null ? 2400 : 6000), zitto);
}

void zitto() {
  _basta?.cancel();
  _basta = null;
  _detto?.remove();
  _detto = null;
  if (_ripensa != null) HardwareKeyboard.instance.removeHandler(_ripensa!);
  _ripensa = null;
}

class _Messaggio extends StatelessWidget {
  const _Messaggio(this.testo, this.annulla, this.bene);
  final String testo;
  final VoidCallback? annulla;
  final bool bene;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final corpo = Semantics(
        liveRegion: true,
        child: Container(
            padding: EdgeInsetsDirectional.fromSTEB(
                17,
                annulla == null ? 11 : 7,
                annulla == null ? 17 : 8,
                annulla == null ? 11 : 7),
            decoration: BoxDecoration(
                color: c.mio,
                borderRadius: BorderRadius.circular(13),
                boxShadow: [
                  BoxShadow(
                      color: c.ombra,
                      blurRadius: 40,
                      offset: const Offset(0, 14))
                ]),
            child: DefaultTextStyle(
                style: inter(14, peso: w600, colore: c.mt),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (bene) ...[
                    Icona('ok', lato: 18, colore: c.mv),
                    const SizedBox(width: 9)
                  ],
                  Flexible(child: Text(testo)),
                  if (annulla != null)
                    Padding(
                        padding: const EdgeInsetsDirectional.only(start: 13),
                        child: Pulsante(translate('Undo'),
                            tono: Tono.testo,
                            alto: 32,
                            lati: const EdgeInsets.symmetric(horizontal: 12),
                            fondo: c.mp,
                            sopra: Color.lerp(c.mp, c.mt, .1),
                            colore: c.mt,
                            coloreFuoco: c.mv,
                            aiuto: scriviTasti(const ['primary'], 'z'),
                            vai: () {
                          zitto();
                          annulla!();
                        }))
                ]))));
    return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: durata(context, 220),
        curve: Curves.easeOut,
        builder: (context, x, figlio) => Opacity(
            opacity: x,
            child: Transform.translate(
                offset: Offset(0, 10 * (1 - x)), child: figlio)),
        child: annulla == null ? IgnorePointer(child: corpo) : corpo);
  }
}
