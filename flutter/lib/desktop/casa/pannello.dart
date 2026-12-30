import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';

import 'computer.dart';
import 'finestrelle.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart';
import 'stile.dart';

// CondividOS: il pannello che si vede finché l'altro computer non c'è, e quando
// se ne va. È sempre lo stesso: cambia il suo [Quadro]. Chi decide quale è in
// collegarsi.dart.

/// A che punto è, per il disegno in cima: i due pezzi del simbolo si cercano,
/// sono uniti, stanno fermi, oppure l'altro computer è spento.
enum Fase { cerca, unito, fermo, spento }

/// Cosa c'è scritto su un pulsante e cosa fa. Se ci mette del tempo, intanto gli
/// altri non si premono.
typedef Tasto = (String, FutureOr<void> Function());

/// Quello che il pannello mostra in un certo momento.
class Quadro {
  const Quadro(
      {this.fase = Fase.fermo,
      this.titolo,
      this.sotto,
      this.avviso = '',
      this.testo = '',
      this.campi = const [],
      this.aiuto = '',
      this.sbagliato,
      this.altro,
      this.righe = 0,
      this.conto = 0,
      this.sinistra,
      this.inPiu,
      this.grigio,
      this.verde});
  final Fase fase;

  /// Di solito il nome dell'altro computer e il suo ID.
  final String? titolo, sotto;

  /// [avviso] è in ambra, [testo] spiega, [aiuto] sta sotto i campi.
  final String avviso, testo, aiuto;
  final List<Campo> campi;

  /// Quello che non andava la volta prima.
  final Errore? sbagliato;

  /// Altri pezzi, sotto i campi; [righe] se è un elenco.
  final List<Widget> Function(StateSetter aggiorna)? altro;
  final int righe;

  /// Fra quanti secondi ci riprova da solo; il pannello li conta.
  final int conto;

  /// Dalla parte opposta agli altri, e uno in più prima di [grigio].
  final Tasto? sinistra, inPiu;
  final Tasto? grigio;

  /// Quello principale: riceve i valori dei campi e dice cosa non va.
  final (String, FutureOr<Errore?> Function(List<String>))? verde;

  /// Lo stesso, con altri campi e altri pulsanti.
  Quadro con(
          {List<Campo>? campi,
          List<Widget> Function(StateSetter aggiorna)? altro,
          Tasto? sinistra,
          Tasto? grigio,
          (String, FutureOr<Errore?> Function(List<String>))? verde}) =>
      Quadro(
          fase: fase,
          titolo: titolo,
          sotto: sotto,
          avviso: avviso,
          testo: testo,
          campi: campi ?? this.campi,
          aiuto: aiuto,
          sbagliato: sbagliato,
          altro: altro ?? this.altro,
          righe: righe,
          conto: conto,
          sinistra: sinistra ?? this.sinistra,
          inPiu: inPiu,
          grigio: grigio ?? this.grigio,
          verde: verde ?? this.verde);
}

class Pannello extends StatefulWidget {
  const Pannello(this.quadro,
      {Key? key,
      required this.id,
      required this.nome,
      this.dietro = false,
      this.svanisce = false})
      : super(key: key);
  final Quadro quadro;
  final String id, nome;

  /// Sotto non c'è ancora niente da vedere: al suo posto, il disegno di quel
  /// computer.
  final bool dietro;

  /// Il collegamento c'è: i due pezzi si uniscono e il pannello se ne va da
  /// solo, senza fermare chi vuole già usare quello che c'è sotto.
  final bool svanisce;

  static const saluto = Duration(milliseconds: 420);

  /// Come Esc nel pannello con [chiave]. Falso se non è a schermo.
  static bool esci(GlobalKey chiave) {
    final stato = chiave.currentState;
    if (stato is _PannelloState) stato._esci();
    return stato is _PannelloState;
  }

  @override
  State<Pannello> createState() => _PannelloState();
}

class _PannelloState extends State<Pannello> {
  final _ambito = FocusScopeNode(), _verde = FocusNode();
  Errore? _errore;
  Timer? _conto;
  int _resta = 0;
  bool _aspetta = false, _inVista = false;

  @override
  void initState() {
    super.initState();
    _nuovo();
  }

  @override
  void didUpdateWidget(Pannello prima) {
    super.didUpdateWidget(prima);
    if (identical(prima.quadro, widget.quadro)) return;
    // i campi di prima sono ancora a schermo fino alla fine di questo giro
    WidgetsBinding.instance.addPostFrameCallback((_) => _libera(prima.quadro));
    _nuovo();
    _prendiFuoco();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // la tastiera è della scheda aperta: quando si torna qui si riprende
    final ora = TickerMode.of(context);
    if (ora && !_inVista) _prendiFuoco();
    _inVista = ora;
  }

  @override
  void dispose() {
    _conto?.cancel();
    _libera(widget.quadro);
    _ambito.dispose();
    _verde.dispose();
    super.dispose();
  }

  void _libera(Quadro q) {
    for (final c in q.campi) {
      c.testo.dispose();
      c.fuoco.dispose();
    }
  }

  void _nuovo() {
    _errore = widget.quadro.sbagliato;
    _aspetta = false;
    _resta = widget.quadro.conto;
    _conto?.cancel();
    // a uno si ferma: dopo ci pensa chi riprova, e il pannello cambia
    if (_resta > 0) {
      _conto = Timer.periodic(const Duration(seconds: 1), (t) {
        _resta > 1 ? setState(() => _resta--) : t.cancel();
      });
    }
  }

  /// Nel campo in cui si stava scrivendo, in quello da correggere o nel primo;
  /// se non ce ne sono, sul pulsante principale. Mai su Annulla: chi preme Invio
  /// mentre aspetta non chiude.
  void _prendiFuoco() =>
      // a giro finito: sul Mac l'immagine coperta lascia la tastiera solo allora,
      // e annullerebbe la richiesta
      WidgetsBinding.instance.addPostFrameCallback((_) => scheduleMicrotask(() {
            if (!mounted || !_inVista || widget.svanisce) return;
            final q = widget.quadro, era = _ambito.focusedChild;
            if (q.campi.any((c) => c.fuoco == era)) {
              riprendi(era!);
            } else if (q.campi.isNotEmpty) {
              q.campi[max(0, _errore?.$1 ?? 0)].fuoco.requestFocus();
            } else if (q.verde != null) {
              _verde.requestFocus();
            } else {
              _ambito.requestFocus();
              if (q.altro != null && era == null) _ambito.nextFocus();
            }
          }));

  Future<void> _premi(FutureOr<void> Function() fai) async {
    if (_aspetta) return;
    final fatto = fai();
    if (fatto is! Future) return;
    setState(() => _aspetta = true);
    try {
      await fatto;
    } finally {
      if (mounted) setState(() => _aspetta = false);
    }
  }

  Future<void> _invia() => _premi(() async {
        final q = widget.quadro;
        final vuoto = q.campi
            .indexWhere((c) => !c.facoltativo && c.valore.trim().isEmpty);
        final errore = vuoto >= 0
            ? (vuoto, translate(q.campi[vuoto].manca))
            : await q.verde!.$2([for (final c in q.campi) c.valore]);
        if (errore == null || !mounted || !identical(q, widget.quadro)) return;
        setState(() => _errore = errore);
        if (errore.$1 >= 0) correggi(q.campi[errore.$1]);
      });

  /// Rinuncia; se c'è solo il pulsante principale è quello.
  void _esci() {
    final q = widget.quadro;
    if (q.grigio != null) {
      _premi(q.grigio!.$2);
    } else if (q.verde != null) {
      _invia();
    }
  }

  /// Il contenuto cambia altezza senza salti.
  Widget _morbido(Widget figlio) {
    final tempo = durata(context, 200);
    return tempo == Duration.zero
        ? figlio
        : AnimatedSize(
            duration: tempo,
            curve: Curves.easeOut,
            alignment: AlignmentDirectional.topStart,
            child: figlio);
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quadro, c = Colori.di(context);
    final id = idIntero(widget.id);
    final titolo = q.titolo ?? widget.nome;
    final sotto = _resta > 0
        ? traduci('Trying again in {} s.', _resta)
        : q.sotto ?? (titolo == id ? '' : conId(widget.id));
    final unito = q.fase == Fase.unito;
    final disegno = q.fase == Fase.spento ? null : widget.id;
    VoidCallback? premi(Tasto t) => _aspetta ? null : () => _premi(t.$2);
    final grigio = q.grigio, inPiu = q.inPiu, verde = q.verde;
    final azioni = [
      if (inPiu != null)
        Pulsante(inPiu.$1,
            tono: Tono.testo, colore: c.t, alto: 44, vai: premi(inPiu)),
      if (grigio != null) Pulsante(grigio.$1, alto: 44, vai: premi(grigio)),
      if (verde != null)
        Pulsante(verde.$1,
            tono: Tono.verde,
            alto: 44,
            fuoco: _verde,
            vai: _aspetta ? null : _invia)
    ];
    // ogni campo dopo il primo si prende un po' del posto del disegno, come le
    // righe di un elenco e i pulsanti che vanno a capo; una nota vale per due
    final aCapo = q.sinistra != null &&
        Finestrella.inDue(
            context, [Pulsante(q.sinistra!.$1, vai: null), ...azioni]);
    final posti = q.campi
        .fold(q.righe + (aCapo ? 1 : 0), (n, c) => n + (c.righe > 1 ? 2 : 1));
    final alta = MediaQuery.of(context).size.height - 85 * max(0, posti - 1);
    final bassa = alta <= 600;
    final tempo = durata(context, 500);
    final pezzi = [
      if (q.avviso.isNotEmpty)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icona('avviso', lato: 20, colore: c.ambra),
          const SizedBox(width: 9),
          Expanded(
              child: Semantics(
                  liveRegion: true,
                  child: Text(q.avviso,
                      style: inter(14, peso: w600, colore: c.ambra))))
        ]),
      if (q.testo.isNotEmpty) Semantics(liveRegion: true, child: Text(q.testo)),
      for (final (i, campo) in q.campi.indexed)
        CampoTesto(campo,
            // un campo nuovo non eredita niente da quello di prima
            key: ObjectKey(campo),
            sbagliato: _errore?.$1 == i,
            invio: _invia),
      if (_errore != null)
        Sbaglio(_errore!.$2)
      else if (q.aiuto.isNotEmpty)
        Text(q.aiuto),
      ...?q.altro?.call(setState),
      if (_aspetta) const Barretta(null)
    ];
    final finestrella = Finestrella(
        // tiene il pannello sempre della stessa larghezza, anche senza disegno:
        // in una finestra bassissima contano di più le parole
        arte: SizedBox(
            width: Finestrella.larga + 28,
            child: alta < 440
                ? null
                : Arte(disegno,
                    alto: bassa ? 104 : 172,
                    simbolo: bassa ? 74 : 104,
                    stacco: unito ? 0 : 1,
                    luce: unito ? 1 : .34,
                    cerca: q.fase == Fase.cerca)),
        titolo: Text(titolo, textAlign: TextAlign.start),
        spiega: sotto,
        sinistra: q.sinistra == null
            ? null
            : (q.sinistra!.$1, () => _premi(q.sinistra!.$2)),
        corpo: pezzi.isEmpty
            ? null
            : SizedBox(
                width: Finestrella.larga,
                child: _morbido(Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, p) in pezzi.indexed)
                        Padding(
                            padding: EdgeInsets.only(
                                top: i == 0 ? 0 : (q.campi.isEmpty ? 14 : 12)),
                            child: p)
                    ]))),
        azioni: azioni);
    return IgnorePointer(
        ignoring: widget.svanisce,
        child: ExcludeFocus(
            excluding: widget.svanisce,
            child: AnimatedOpacity(
                opacity: widget.svanisce ? 0 : 1,
                duration: Pannello.saluto,
                // prima si uniscono, poi se ne va
                curve: const Interval(.45, 1, curve: Curves.easeOut),
                child: Stack(fit: StackFit.expand, children: [
                  widget.dietro
                      ? ColoredBox(
                          color: Colors.black,
                          child: AnimatedOpacity(
                              opacity: unito ? 1 : .42,
                              duration: tempo,
                              child: Schermo(disegno, raggio: 0, largo: true)))
                      : const SizedBox.shrink(),
                  Semantics(
                      container: true,
                      explicitChildNodes: true,
                      liveRegion: true,
                      label: [
                        traduci('Connection to {}', widget.nome),
                        if (titolo != widget.nome) titolo
                      ].join('. '),
                      child: CallbackShortcuts(bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape): _esci
                      }, child: FocusScope(node: _ambito, child: finestrella)))
                ]))));
  }
}

/// Una finestrella di un collegamento: vale solo con la sua scheda aperta. Se
/// sta sopra tutta la finestra lascia liberi le schede e i bordi.
class NellaScheda extends StatelessWidget {
  const NellaScheda(this.da, this.figlio, {Key? key, this.sopraTutto = true})
      : super(key: key);
  final OverlayDialogManager da;
  final Widget figlio;

  /// Falso se è già dentro la pagina della scheda.
  final bool sopraTutto;

  // il collegamento di una scheda nuova arriva poco dopo la scheda: chi è già a
  // schermo deve accorgersene
  static final _partiti = 0.obs;
  static void partito() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _partiti.value++);

  /// Vero se la scheda aperta è quella di [da]. Se quella aperta non ha ancora
  /// un collegamento è l'unica che può avere qualcosa da dire.
  static bool aperta(OverlayDialogManager da) {
    _partiti.value;
    final aperta = gestore();
    return identical(aperta, da) || (aperta.ffi?.id ?? '').isEmpty;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final si = aperta(da), dentro = Davanti(si, child: figlio);
        if (!sopraTutto) return dentro;
        final schede = stateGlobal.showTabBar.isTrue ? Schede.alta : 0.0;
        // il bordo che ridimensiona è fuori dal contenuto solo in una sessione
        final fuori = desktopType == DesktopType.remote ||
                desktopType == DesktopType.viewCamera
            ? kDragToResizeAreaPadding
            : EdgeInsets.zero;
        return Padding(
            padding: fuori + EdgeInsets.only(top: schede),
            child: _Bordi(stateGlobal.resizeEdgeSize.value,
                Offstage(offstage: !si, child: dentro)));
      });
}

/// Ai bordi non prende i clic: lì si ridimensiona la finestra.
class _Bordi extends SingleChildRenderObjectWidget {
  const _Bordi(this.larghi, Widget figlio) : super(child: figlio);
  final double larghi;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBordi(larghi);

  @override
  void updateRenderObject(BuildContext context, _RenderBordi render) =>
      render.larghi = larghi;
}

class _RenderBordi extends RenderProxyBox {
  _RenderBordi(this.larghi);
  double larghi;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      (Offset.zero & size).deflate(larghi).contains(position) &&
      super.hitTest(result, position: position);
}
