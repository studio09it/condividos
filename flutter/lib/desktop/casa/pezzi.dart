import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';

import 'computer.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: i controlli che hanno in comune sessione, file, impostazioni e
// finestra di chi riceve. Tutti misurano da sé quanto posto hanno.

/// Quello che c'è ma ora non si può cambiare si legge ancora bene.
Widget fermo(bool si, Widget figlio) =>
    si ? Opacity(opacity: .78, child: figlio) : figlio;

/// Una scelta fra poche, tutte in vista. Se non ci stanno (parole lunghe in
/// altre lingue, finestra stretta) diventa una [Tendina]. Con [intero] occupa
/// tutta la larghezza. [vai] null: si vede ma non si cambia.
class Segmenti<T> extends StatelessWidget {
  const Segmenti(this.voci,
      {Key? key,
      required this.dire,
      required this.scelto,
      required this.vai,
      this.alto = 32,
      this.lati = 12,
      this.intero = false,
      this.esteso,
      this.fondo})
      : super(key: key);

  /// Valore e testo, già tradotto.
  final List<(T, String)> voci;

  /// Di cosa è la scelta, per chi usa un lettore di schermo.
  final String dire;
  final T? scelto;
  final void Function(T)? vai;
  final double alto, lati;
  final bool intero;

  /// Il nome per intero, se il testo è solo un numero: «1» è lo «Schermo 1».
  final String Function(T)? esteso;
  final Color? fondo;

  static TextStyle get _stile => inter(13.5, peso: w600);
  static double _largo(String testo) => larghezza(testo, _stile).ceilToDouble();

  /// Quanto è larga con questi testi, per decidere se va a capo.
  static double serve(Iterable<String> testi, {double lati = 12}) =>
      testi.fold(4, (a, t) => a + 2 + _largo(t) + lati * 2);

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), stile = _stile;
    final larghi = [for (final v in voci) _largo(v.$2) + lati * 2];
    final serve = Segmenti.serve(voci.map((v) => v.$2), lati: lati);
    return LayoutBuilder(builder: (context, spazio) {
      final ci = spazio.maxWidth;
      // i margini ai lati di ogni parola si possono stringere, le parole no
      final stretti = serve - voci.length * (lati - 5) * 2;
      if (stretti > ci) {
        return Tendina(voci,
            dire: dire, scelto: scelto, vai: vai, intera: intero, fondo: fondo);
      }
      final inPiu = ci.isFinite && (intero || serve > ci)
          ? (ci - serve) / voci.length
          : 0.0;
      return Semantics(
          container: true,
          explicitChildNodes: true,
          label: dire,
          child: fermo(
              vai == null,
              Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                      color: fondo ?? c.p3,
                      borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final (i, (valore, testo)) in voci.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      _segmento(c, valore, testo, larghi[i] + inPiu, stile)
                    ]
                  ]))));
    });
  }

  Widget _segmento(
      Colori c, T valore, String testo, double largo, TextStyle stile) {
    final si = valore == scelto;
    final nome = esteso?.call(valore);
    return Tocco(
        vai: vai == null
            ? null
            : () {
                if (!si) vai!(valore);
              },
        dire: nome,
        aiuto: nome == testo ? null : nome,
        scelto: si,
        raggio: 9,
        preme: false,
        // la larghezza non si anima: starebbe indietro rispetto alla finestra
        figlio: (context, sopra, _) => SizedBox(
            width: largo,
            height: alto,
            child: AnimatedContainer(
                duration: durata(context, 150),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: si ? c.t : c.t.withOpacity(0),
                    borderRadius: BorderRadius.circular(9)),
                child: Text(testo,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: stile.copyWith(
                        color: si ? c.bg : (sopra ? c.t : c.t2))))));
  }
}

/// La scelta di adesso; con un clic si vedono le altre.
class Tendina<T> extends StatelessWidget {
  const Tendina(this.voci,
      {Key? key,
      required this.dire,
      required this.scelto,
      required this.vai,
      this.altrimenti = '',
      this.alto = 36,
      this.intera = false,
      this.fondo})
      : super(key: key);
  final List<(T, String)> voci;
  final String dire;
  final T? scelto;
  final void Function(T)? vai;

  /// Cosa si legge se [scelto] non è fra le [voci].
  final String altrimenti;
  final double alto;
  final bool intera;
  final Color? fondo;

  static TextStyle get _stile => inter(14, peso: w600);

  /// Quello che si legge da chiusa.
  String get testo => [
        for (final v in voci)
          if (v.$1 == scelto) v.$2,
        altrimenti
      ].first;

  /// Quanto è larga, per decidere se va a capo.
  double get serve => larghezza(testo, _stile).ceilToDouble() + 48;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final base = fondo ?? c.p3;
    return Tocco(
        vai: vai == null || voci.isEmpty
            ? null
            : () => apriMenu(
                context,
                rettangolo(context),
                aFine: true,
                () => [
                      for (final v in voci)
                        Voce(v.$2,
                            scelta: v.$1 == scelto, vai: () => vai!(v.$1))
                    ]),
        dire: '$dire: $testo',
        raggio: 12,
        preme: false,
        figlio: (context, sopra, _) => fermo(
            vai == null,
            AnimatedContainer(
                duration: durata(context, 150),
                height: alto,
                padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
                decoration: BoxDecoration(
                    color: sopra ? Color.lerp(base, c.t, .18) : base,
                    borderRadius: BorderRadius.circular(12)),
                child: Row(
                    mainAxisSize: intera ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                          child: Text(testo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _stile.copyWith(color: c.t))),
                      const SizedBox(width: 6),
                      Icona('giu', lato: 18, colore: c.t)
                    ]))));
  }
}

/// Il quadratino con la spunta, da vedere.
class Spunta extends StatelessWidget {
  const Spunta(this.si, {Key? key, this.lato = 21, this.colore})
      : super(key: key);
  final bool si;
  final double lato;
  final Color? colore;

  @override
  Widget build(BuildContext context) => Container(
      width: lato,
      height: lato,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: si ? Colori.v : null,
          borderRadius: BorderRadius.circular(lato / 3),
          border: si
              ? null
              : Border.all(color: colore ?? Colori.di(context).t2, width: 1.5)),
      child: si ? Icona('ok', lato: lato - 4, colore: Colori.sv) : null);
}

/// Un quadratino da spuntare, con il suo testo.
class Casella extends StatelessWidget {
  const Casella(this.testo, this.si,
      {Key? key, required this.vai, this.sotto = ''})
      : super(key: key);
  final String testo, sotto;
  final bool si;
  final void Function(bool)? vai;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Tocco(
        vai: vai == null ? null : () => vai!(!si),
        acceso: si,
        raggio: 8,
        preme: false,
        figlio: (context, _, __) => fermo(
            vai == null,
            ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 28),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Spunta(si),
                  const SizedBox(width: 10),
                  Flexible(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(testo, style: inter(14, colore: c.t)),
                        if (sotto.isNotEmpty)
                          Text(sotto, style: inter(13, colore: c.t2))
                      ]))
                ]))));
  }
}

/// Un valore da scorrere. Con il [nome] sta su due righe, con − e + ai lati;
/// senza nome è solo la linea con il valore accanto (nelle impostazioni, dove
/// il nome c'è già).
class Cursore extends StatelessWidget {
  const Cursore(
      {Key? key,
      this.nome = '',
      required this.dire,
      required this.valore,
      required this.da,
      required this.a,
      this.passo = 1,
      this.terzo,
      required this.scritto,
      required this.vai,
      this.fine})
      : super(key: key);
  final String nome;

  /// Il nome per chi usa un lettore di schermo.
  final String dire;
  final double valore, da, a, passo;

  /// Il valore che sta a un terzo della linea, quando quelli sotto servono più
  /// degli altri. Senza, la linea è uniforme.
  final double? terzo;

  /// Il valore come si legge: «100%».
  final String Function(double) scritto;
  final void Function(double)? vai;

  /// A cursore lasciato (o dopo − e +): per le cose che costano.
  final void Function(double)? fine;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final v = valore.clamp(da, a).toDouble();
    final t = terzo;
    // con [terzo] la linea va da 0 a 3, e lui sta a 1
    double posto(double x) => t == null
        ? x
        : x <= t
            ? (x - da) / (t - da)
            : 1 + 2 * (x - t) / (a - t);
    double letta(double p) => t == null
        ? p
        : (p <= 1 ? da + p * (t - da) : t + (p - 1) / 2 * (a - t))
            .roundToDouble();
    // e sotto una tacca vale 1: più fitte, le frecce resterebbero ferme
    // sull'arrotondamento
    final tacche =
        t == null ? max(1, ((a - da) / passo).round()) : (3 * (t - da)).round();
    // il verde del marchio su fondo chiaro non si stacca abbastanza
    final verde =
        Theme.of(context).brightness == Brightness.dark ? Colori.v : c.vt;
    final linea = Material(
        type: MaterialType.transparency,
        child: SliderTheme(
            data: SliderThemeData(
                trackHeight: 5,
                activeTrackColor: verde,
                disabledActiveTrackColor: verde,
                inactiveTrackColor: c.t2.withOpacity(.45),
                disabledInactiveTrackColor: c.t2.withOpacity(.45),
                thumbColor: verde,
                disabledThumbColor: verde,
                overlayColor: verde.withOpacity(.22),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 8,
                    disabledThumbRadius: 8,
                    elevation: 0,
                    pressedElevation: 0),
                tickMarkShape: SliderTickMarkShape.noTickMark,
                showValueIndicator: ShowValueIndicator.never),
            child: MergeSemantics(
                child: Semantics(
                    label: dire,
                    child: Slider(
                        value: posto(v),
                        min: t == null ? da : 0,
                        max: t == null ? a : 3,
                        divisions: tacche,
                        // il valore di adesso può stare fra due tacche
                        semanticFormatterCallback: (p) => scritto(t != null &&
                                (p - posto(v)).abs() <= 1.5 / tacche + 1e-9
                            ? v
                            : letta(p)),
                        onChanged: vai == null ? null : (p) => vai!(letta(p)),
                        onChangeEnd: vai == null
                            ? null
                            : (p) => fine?.call(letta(p)))))));
    final letto = Text(scritto(v),
        textAlign: TextAlign.end,
        maxLines: 1,
        style: inter(14, peso: w600, colore: c.t2)
            .copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
    if (nome.isEmpty) {
      return fermo(
          vai == null,
          Row(children: [
            Expanded(child: SizedBox(height: 32, child: linea)),
            ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48), child: letto)
          ]));
    }
    void salta(double di) {
      final nuovo = (v + di).clamp(da, a).toDouble();
      vai!(nuovo);
      fine?.call(nuovo);
    }

    return Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 10, 7),
        child: fermo(
            vai == null,
            Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                    child: ExcludeSemantics(
                        child: Text(nome, style: inter(14, colore: c.t)))),
                const SizedBox(width: 12),
                letto
              ]),
              const SizedBox(height: 2),
              Row(children: [
                PulsanteIcona('meno',
                    dire: '${translate('Decrease')}: $dire',
                    lato: 30,
                    grande: 17,
                    vai: vai == null || v <= da ? null : () => salta(-passo)),
                Expanded(child: SizedBox(height: 30, child: linea)),
                PulsanteIcona('piu',
                    dire: '${translate('Increase')}: $dire',
                    lato: 30,
                    grande: 17,
                    vai: vai == null || v >= a ? null : () => salta(passo))
              ])
            ])));
  }
}

/// Un numero con − e +: null quando di lì non si va oltre.
class Passi extends StatelessWidget {
  const Passi(this.valore,
      {Key? key,
      required this.meno,
      required this.piu,
      required this.direMeno,
      required this.direPiu})
      : super(key: key);
  final int valore;
  final VoidCallback? meno, piu;
  final String direMeno, direPiu;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        PulsanteIcona('meno', dire: direMeno, grande: 17, vai: meno),
        const SizedBox(width: 4),
        ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 16),
            child: Semantics(
                liveRegion: true,
                child: Text('$valore',
                    textAlign: TextAlign.center,
                    style:
                        inter(14, peso: w700, colore: Colori.di(context).t)))),
        const SizedBox(width: 4),
        PulsanteIcona('piu', dire: direPiu, grande: 17, vai: piu)
      ]);
}

/// Un numero da scrivere, con la sua unità accanto; [prima] la mette davanti,
/// come in «porta 80». Vale quando si preme Invio
/// o si esce dal campo; se chi lo riceve non lo accetta torna quello di prima.
class Cifra extends StatefulWidget {
  const Cifra(this.valore,
      {Key? key,
      required this.dire,
      required this.scrivi,
      this.unita = '',
      this.prima = false,
      this.esempio = '',
      this.formati = const []})
      : super(key: key);
  final String valore, dire, unita, esempio;
  final bool prima;
  final Future<void> Function(String)? scrivi;
  final List<TextInputFormatter> formati;

  @override
  State<Cifra> createState() => _CifraState();
}

class _CifraState extends State<Cifra> {
  late final _testo = TextEditingController(text: widget.valore);
  final _fuoco = FocusNode();

  @override
  void initState() {
    super.initState();
    _fuoco.addListener(() {
      if (!_fuoco.hasFocus) _scrivi();
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(Cifra prima) {
    super.didUpdateWidget(prima);
    if (!_fuoco.hasFocus && _testo.text != widget.valore) {
      _testo.text = widget.valore;
    }
  }

  @override
  void dispose() {
    _testo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  // con Invio si passa di qui due volte: anche perché si perde il fuoco
  bool _scrive = false;

  Future<void> _scrivi() async {
    final v = _testo.text.trim();
    if (_scrive || v == widget.valore) return;
    _scrive = true;
    try {
      await widget.scrivi?.call(v);
    } finally {
      _scrive = false;
    }
    if (mounted) _testo.text = widget.valore;
  }

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final stile = inter(14, peso: w600, colore: c.t);
    final unita = ExcludeSemantics(
        child: Text(widget.unita, style: inter(13.5, colore: c.t2)));
    return fermo(
        widget.scrivi == null,
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (widget.prima) ...[unita, const SizedBox(width: 8)],
          Scrivibile(_fuoco,
              child: Container(
                  width: 74,
                  height: 36,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                      color: c.campo, borderRadius: BorderRadius.circular(10)),
                  foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: _fuoco.hasFocus ? c.vt : c.orloCampo,
                          width: _fuoco.hasFocus ? 2 : 1)),
                  child: MergeSemantics(
                      child: Semantics(
                          label: '${widget.dire} ${widget.unita}'.trim(),
                          child: TextField(
                              controller: _testo,
                              focusNode: _fuoco,
                              enabled: widget.scrivi != null,
                              textAlign: TextAlign.center,
                              cursorColor: c.vt,
                              style: stile,
                              inputFormatters: widget.formati,
                              decoration: nudo(
                                  widget.esempio, stile.copyWith(color: c.t2)),
                              onSubmitted: (_) =>
                                  _scrivi()).workaroundFreezeLinuxMint())))),
          if (widget.unita.isNotEmpty && !widget.prima) ...[
            const SizedBox(width: 8),
            unita
          ]
        ]));
  }
}

/// Dove si scrive per cercare. Esc lo svuota; se è già vuoto, [esc].
class CampoCerca extends StatefulWidget {
  const CampoCerca(this.testo,
      {Key? key,
      required this.dire,
      required this.esempio,
      this.cambia,
      this.esc,
      this.alto = 36,
      this.raggio = 11,
      this.fondo,
      this.colore,
      this.coloreEsempio,
      this.coloreFuoco,
      this.autofocus = false})
      : super(key: key);
  final TextEditingController testo;
  final String dire, esempio;
  final void Function(String)? cambia;
  final VoidCallback? esc;
  final double alto, raggio;
  final Color? fondo, colore, coloreEsempio, coloreFuoco;
  final bool autofocus;

  @override
  State<CampoCerca> createState() => _CampoCercaState();
}

class _CampoCercaState extends State<CampoCerca> {
  final _fuoco = FocusNode();
  bool _dentro = false;

  @override
  void dispose() {
    _fuoco.dispose();
    super.dispose();
  }

  void _svuota() {
    // prima: un numero scritto fra i risultati si salva quando perde il fuoco
    _fuoco.requestFocus();
    widget.testo.clear();
    widget.cambia?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final w = widget, colore = w.colore ?? c.t;
    final stile = inter(14, colore: colore);
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              w.testo.text.isEmpty ? w.esc?.call() : _svuota()
        },
        child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (v) => setState(() => _dentro = v),
            child: Scrivibile(_fuoco,
                child: Container(
                    height: w.alto,
                    padding:
                        const EdgeInsetsDirectional.only(start: 11, end: 6),
                    decoration: BoxDecoration(
                        color: w.fondo ?? c.p2,
                        borderRadius: BorderRadius.circular(w.raggio)),
                    // c'è sempre: se comparisse solo con il fuoco il campo si
                    // rifarebbe da capo, e il fuoco lo perderebbe
                    foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(w.raggio),
                        border: _dentro
                            ? Border.all(color: w.coloreFuoco ?? c.vt, width: 2)
                            : null),
                    child: Row(children: [
                      Icona('cerca', lato: 17, colore: colore),
                      const SizedBox(width: 8),
                      Expanded(
                          child: MergeSemantics(
                              child: Semantics(
                                  label: w.dire,
                                  child: TextField(
                                          controller: w.testo,
                                          focusNode: _fuoco,
                                          autofocus: w.autofocus,
                                          autocorrect: false,
                                          cursorColor: w.coloreFuoco ?? c.vt,
                                          style: stile,
                                          decoration: nudo(
                                              w.esempio,
                                              stile.copyWith(
                                                  color:
                                                      w.coloreEsempio ?? c.t2)),
                                          onChanged: w.cambia)
                                      .workaroundFreezeLinuxMint()))),
                      ValueListenableBuilder<TextEditingValue>(
                          valueListenable: w.testo,
                          builder: (context, v, _) => v.text.isEmpty
                              ? const SizedBox()
                              : PulsanteIcona('x',
                                  lato: 24,
                                  grande: 15,
                                  raggio: 7,
                                  sopra: w.fondo == null
                                      ? null
                                      : Color.lerp(w.fondo, colore, .12),
                                  coloreFuoco: w.coloreFuoco,
                                  dire: translate('Clear'),
                                  vai: _svuota))
                    ])))));
  }
}

/// Una scelta fra poche con la sua spiegazione: carte affiancate, a capo se
/// non ci stanno.
class Carte<T> extends StatelessWidget {
  const Carte(this.voci,
      {Key? key, required this.dire, required this.scelta, required this.vai})
      : super(key: key);

  /// Valore, nome, spiegazione.
  final List<(T, String, String)> voci;
  final String dire;
  final T? scelta;
  final void Function(T)? vai;

  @override
  Widget build(BuildContext context) => Semantics(
      container: true,
      explicitChildNodes: true,
      label: dire,
      child: fermo(vai == null, LayoutBuilder(builder: (context, spazio) {
        final n = (spazio.maxWidth + 8) ~/ 158;
        final colonne = n >= voci.length ? voci.length : max(1, n);
        return Column(children: [
          for (var i = 0; i < voci.length; i += colonne)
            Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                // alte uguali
                child: IntrinsicHeight(
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      for (var j = i; j < i + colonne; j++) ...[
                        if (j > i) const SizedBox(width: 8),
                        Expanded(
                            child: j < voci.length
                                ? _carta(context, voci[j])
                                : const SizedBox())
                      ]
                    ])))
        ]);
      })));

  Widget _carta(BuildContext context, (T, String, String) v) {
    final c = Colori.di(context), si = v.$1 == scelta;
    return Tocco(
        vai: vai == null ? null : () => vai!(v.$1),
        scelto: si,
        raggio: 14,
        preme: false,
        figlio: (context, sopra, _) => AnimatedContainer(
            duration: durata(context, 150),
            padding: const EdgeInsets.all(14),
            alignment: AlignmentDirectional.topStart,
            decoration: BoxDecoration(
                color: sopra && !si ? c.p3 : c.p2,
                borderRadius: BorderRadius.circular(14)),
            foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: si ? c.vt : c.ln, width: si ? 2 : 1)),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.$2, style: inter(14, peso: w700, colore: c.t)),
                  const SizedBox(height: 2),
                  Text(v.$3, style: inter(13, alto: 1.35, colore: c.t2))
                ])));
  }
}

/// Quanti: messaggi da leggere, richieste. Con un'icona al posto del numero
/// dice che qualcosa è in corso (una chiamata).
class Conta extends StatelessWidget {
  const Conta(this.testo, {Key? key, this.icona, this.dire}) : super(key: key);
  final String testo;
  final String? icona, dire;

  @override
  Widget build(BuildContext context) => Semantics(
      label: dire,
      excludeSemantics: dire != null,
      child: Container(
          height: 18,
          constraints: const BoxConstraints(minWidth: 18),
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
              color: Colori.v, borderRadius: BorderRadius.circular(9)),
          child: Center(
              widthFactor: 1,
              child: icona != null
                  ? Icona(icona!, lato: 12, colore: Colori.sv)
                  : Text(testo,
                      style:
                          inter(12, peso: w700, alto: 1, colore: Colori.sv)))));
}

/// A che punto è: da 0 a 1; null se non si sa.
class Barretta extends StatelessWidget {
  const Barretta(this.parte, {Key? key, this.dire}) : super(key: key);
  final double? parte;
  final String? dire;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
      value: parte?.clamp(0, 1).toDouble(),
      minHeight: 6,
      borderRadius: BorderRadius.circular(3),
      color: Colori.v,
      backgroundColor: Colori.di(context).p3,
      semanticsLabel: dire,
      semanticsValue: parte == null ? null : '${(parte! * 100).round()}%');
}

/// Lo schermo di un computer con il simbolo sopra: i due pezzi sono i due
/// computer. Staccati ([stacco] 1) finché non si è collegati, uniti (0) dopo;
/// mentre si [cerca] si avvicinano e si allontanano.
class Arte extends StatefulWidget {
  const Arte(this.id,
      {Key? key,
      this.alto = 172,
      this.simbolo = 104,
      this.stacco = 1,
      this.luce = .34,
      this.raggio = 16,
      this.cerca = false})
      : super(key: key);
  final String? id;
  final double alto, simbolo, stacco, raggio;

  /// Quanto si vede lo schermo dietro: 1 da collegati.
  final double luce;
  final bool cerca;

  @override
  State<Arte> createState() => _ArteState();
}

class _ArteState extends State<Arte> with SingleTickerProviderStateMixin {
  // un'andata; con il ritorno fa il secondo e mezzo del disegno
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 750));

  void _aggiorna() {
    if (widget.cerca && !MediaQuery.of(context).disableAnimations) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else if (_c.isAnimating || _c.value > 0) {
      _c.animateBack(0, duration: durata(context, 200));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _aggiorna();
  }

  @override
  void didUpdateWidget(Arte prima) {
    super.didUpdateWidget(prima);
    _aggiorna();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: SizedBox(
          height: widget.alto,
          child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.raggio),
              child: ColoredBox(
                  color: const Color(0xFF0A0C11),
                  child: Stack(fit: StackFit.expand, children: [
                    AnimatedOpacity(
                        opacity: widget.luce,
                        duration: durata(context, 500),
                        child: Schermo(widget.id,
                            raggio: widget.raggio, largo: true)),
                    // il bordo non si spegne con il resto
                    AnimatedOpacity(
                        opacity: 1 - widget.luce,
                        duration: durata(context, 500),
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(widget.raggio),
                                border: Border.all(
                                    color: widget.id == null
                                        ? Colori.di(context).orloSpento
                                        : const Color(0x1FFFFFFF))))),
                    Center(
                        child: TweenAnimationBuilder<double>(
                            tween: Tween(end: widget.stacco),
                            duration: durata(context, 500),
                            curve: const Cubic(.3, 1.5, .5, 1),
                            builder: (context, stacco, _) => AnimatedBuilder(
                                animation: _c,
                                builder: (context, _) => Simbolo(
                                    largo: widget.simbolo,
                                    // da ±90 a ±38, come nel disegno
                                    stacco: stacco *
                                        (1 -
                                            .578 *
                                                Curves.easeInOut
                                                    .transform(_c.value))))))
                  ])))));
}

/// Un avviso: cosa succede, perché, cosa fare. Di solito sta in cima a una
/// finestra; [sopra] a un'altra cosa (lo schermo di una sessione) è largo
/// quanto il testo e ha l'ombra.
class Striscia extends StatelessWidget {
  const Striscia(
      {Key? key,
      required this.icona,
      required this.testo,
      this.sotto = '',
      this.pulsante = '',
      this.vai,
      this.altro,
      this.ambra = false,
      this.sopra = false,
      this.largo,
      this.fondo,
      this.chiudi})
      : super(key: key);
  final String icona, testo, sotto, pulsante;
  final VoidCallback? vai, chiudi;

  /// Un secondo pulsante, senza fondo: di solito per dire di no.
  final (String, VoidCallback?)? altro;
  final bool ambra, sopra;

  /// Quanto è larga, se [sopra] prende tutto lo spazio.
  final double? largo;

  /// Dove il pannello di sempre non si staccherebbe; allora niente margine.
  final Color? fondo;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final colore = ambra ? c.ambra : c.t;
    final stile = inter(14, peso: w600);
    // nel tema scuro il grigio dei pulsanti è quasi quello della striscia
    final scuro = !ambra && c == Colori.scuri;
    final pulsanti = [
      if (pulsante.isNotEmpty)
        Pulsante(pulsante,
            alto: 36,
            fondo: ambra
                ? c.ambra
                : scuro
                    ? Color.lerp(c.p3, c.t, .12)
                    : null,
            sopra: ambra
                ? Color.lerp(c.ambra, c.t, .25)
                : scuro
                    ? Color.lerp(c.p3, c.t, .25)
                    : null,
            colore: ambra ? c.ambrab : null,
            vai: vai),
      if (altro != null)
        Pulsante(altro!.$1,
            alto: 36,
            tono: Tono.testo,
            sopra: colore.withOpacity(.14),
            vai: altro!.$2)
    ];
    final largo = this.largo;
    // in una finestra stretta al testo resterebbe una colonnina: con due sempre,
    // con uno solo se accanto lo manderebbe a capo
    final aCapo = altro != null
        ? MediaQuery.of(context).size.width <
            420 + larghezza(pulsante, stile) + larghezza(altro!.$1, stile)
        : largo != null &&
            pulsante.isNotEmpty &&
            larghezza('$testo $sotto', inter(14, peso: w700)) +
                    larghezza(pulsante, stile) >
                largo - 170;
    return Container(
        margin:
            sopra || fondo != null ? null : const EdgeInsets.only(bottom: 12),
        // in fondo in colonna con i comandi dei riquadri qui sotto
        padding:
            EdgeInsetsDirectional.fromSTEB(18, 11, fondo == null ? 12 : 18, 11),
        decoration: BoxDecoration(
            color: fondo ?? (ambra ? c.ambrab : (sopra ? c.p1 : c.p2)),
            borderRadius: BorderRadius.circular(16),
            boxShadow: sopra
                ? const [
                    BoxShadow(
                        color: Color(0x66000000),
                        blurRadius: 40,
                        offset: Offset(0, 14))
                  ]
                : null),
        child: DefaultTextStyle(
            style: inter(14, colore: colore),
            child: Row(
                mainAxisSize: sopra ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Icona(icona, lato: 21),
                  const SizedBox(width: 14),
                  Flexible(
                      fit: sopra && largo == null
                          ? FlexFit.loose
                          : FlexFit.tight,
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                                liveRegion: true,
                                child: Text.rich(TextSpan(children: [
                                  TextSpan(
                                      text: testo,
                                      style: const TextStyle(fontWeight: w700)),
                                  if (sotto.isNotEmpty)
                                    TextSpan(
                                        text: ' $sotto',
                                        style: fondo == null
                                            ? null
                                            : TextStyle(color: c.t2))
                                ]))),
                            if (aCapo)
                              Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: pulsanti))
                          ])),
                  if (!aCapo)
                    for (final p in pulsanti) ...[const SizedBox(width: 14), p],
                  if (chiudi != null) ...[
                    const SizedBox(width: 6),
                    PulsanteIcona('x',
                        grande: 18,
                        dire: translate(sopra ? 'Close this notice' : 'Later'),
                        vai: chiudi)
                  ] else if (pulsante.isEmpty)
                    const SizedBox(width: 6)
                ])));
  }
}
