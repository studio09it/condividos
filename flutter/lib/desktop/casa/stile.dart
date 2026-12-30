import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' show isWindows;
import 'package:flutter_hbb/consts.dart' show kCommConfKeyLang;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'forme.dart';

// CondividOS: colori, caratteri, icone e pulsanti delle finestre nuove per
// computer. Il disegno di riferimento è il prototipo approvato il 29/12/2026.

class Colori {
  const Colori._(
      {required this.bg,
      required this.p1,
      required this.p2,
      required this.p3,
      required this.ln,
      required this.t,
      required this.t2,
      required this.vh,
      required this.vt,
      required this.mio,
      required this.mt,
      required this.mt2,
      required this.mp,
      required this.mv,
      required this.ma,
      required this.mr,
      required this.ambra,
      required this.ambrab,
      required this.rosso,
      required this.spento,
      required this.spento2,
      required this.orloSpento,
      required this.campo,
      required this.orloCampo,
      required this.ombra});

  /// Verde del marchio e testo sopra il verde: uguali nei due temi.
  static const v = Color(0xFF00D34C), sv = Color(0xFF06070B);

  /// Fondo, pannelli dal più basso al più alto, linee, testo, testo secondario.
  final Color bg, p1, p2, p3, ln, t, t2;

  /// Verde al passaggio del mouse e verde per i testi.
  final Color vh, vt;

  /// La metà di questo computer, che ha i colori al contrario: fondo, testo,
  /// testo secondario, passaggio del mouse, verde, ambra e rosso.
  final Color mio, mt, mt2, mp, mv, ma, mr;
  final Color ambra, ambrab, rosso;

  /// Schermi dei computer spenti, campi in cui si scrive, ombre.
  final Color spento, spento2, orloSpento, campo, orloCampo, ombra;

  static Colori di(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? scuri : chiari;

  static const scuri = Colori._(
      bg: Color(0xFF06070B),
      p1: Color(0xFF101218),
      p2: Color(0xFF171A23),
      p3: Color(0xFF222632),
      ln: Color(0x1FF3F0EA),
      t: Color(0xFFF3F0EA),
      t2: Color(0xFFA5A3B0),
      vh: Color(0xFF2BE36A),
      vt: Color(0xFF51ED6A),
      mio: Color(0xFFF3F0EA),
      mt: Color(0xFF0B0D12),
      mt2: Color(0xFF5B5965),
      mp: Color(0xFFE3DFD5),
      mv: Color(0xFF00764A),
      ma: Color(0xFF8A4B00),
      mr: Color(0xFFB3261E),
      ambra: Color(0xFFFFB547),
      ambrab: Color(0xFF3A2A0E),
      rosso: Color(0xFFFF7A78),
      spento: Color(0xFF12141B),
      spento2: Color(0xFF1B1E28),
      orloSpento: Color(0x1FF3F0EA),
      campo: Color(0xFF222632),
      orloCampo: Color(0x66F3F0EA),
      ombra: Color(0x80000000));

  static const chiari = Colori._(
      bg: Color(0xFFF3F0EA),
      p1: Color(0xFFFBFAF6),
      p2: Color(0xFFFFFFFF),
      p3: Color(0xFFE6E2D8),
      ln: Color(0x2106070B),
      t: Color(0xFF12141A),
      t2: Color(0xFF5B5965),
      vh: Color(0xFF12DD5C),
      vt: Color(0xFF00764A),
      mio: Color(0xFF12141A),
      mt: Color(0xFFF3F0EA),
      mt2: Color(0xFFA5A3B0),
      mp: Color(0xFF262A35),
      mv: Color(0xFF51ED6A),
      ma: Color(0xFFFFB547),
      mr: Color(0xFFFF7A78),
      ambra: Color(0xFF8A4B00),
      ambrab: Color(0xFFFFE9C4),
      rosso: Color(0xFFB3261E),
      spento: Color(0xFFEAE6DC),
      spento2: Color(0xFFE2DDD1),
      orloSpento: Color(0xFFDDD8CB),
      campo: Color(0xFFF3F0EA),
      orloCampo: Color(0x7306070B),
      ombra: Color(0x4728241C));
}

const w500 = FontWeight.w500, w600 = FontWeight.w600, w700 = FontWeight.w700;

/// Inter non ha i segni cinesi, e Windows prende quelli della sua lingua: in un
/// Windows che non è cinese verrebbero da due caratteri diversi.
List<String>? _riserva;

/// La lingua si legge quando la finestra si disegna da capo, non a ogni scritta.
void leggiRiserva() => _riserva =
    isWindows && bind.mainGetLocalOption(key: kCommConfKeyLang) == 'zh-cn'
        ? const ['Microsoft YaHei UI']
        : null;

TextStyle inter(double corpo,
        {FontWeight peso = w500,
        Color? colore,
        double alto = 1.4,
        double? spazio}) =>
    TextStyle(
        fontFamily: 'Inter',
        fontFamilyFallback: _riserva,
        fontSize: corpo,
        fontWeight: peso,
        height: alto,
        color: colore,
        letterSpacing: spazio,
        decoration: TextDecoration.none,
        leadingDistribution: TextLeadingDistribution.even);

/// Bricolage, per titoli, nomi e ID. [stretto] in parti del corpo.
TextStyle bricolage(double corpo,
        {FontWeight peso = w700,
        Color? colore,
        double alto = 1.1,
        double stretto = -.02}) =>
    TextStyle(
        fontFamily: 'Bricolage',
        fontFamilyFallback: ['Inter', ...?_riserva],
        fontSize: corpo,
        fontWeight: peso,
        height: alto,
        color: colore,
        letterSpacing: corpo * stretto,
        decoration: TextDecoration.none,
        fontFeatures: const [FontFeature.tabularFigures()],
        leadingDistribution: TextLeadingDistribution.even);

/// Larghezza di una riga di testo, per decidere cosa ci sta.
double larghezza(String testo, TextStyle stile) {
  final p = TextPainter(
      text: TextSpan(text: testo, style: stile),
      textDirection: TextDirection.ltr,
      maxLines: 1)
    ..layout();
  final w = p.width;
  p.dispose();
  return w;
}

/// Se [testo] sta in [righe] righe larghe [spazio] senza spezzare le parole.
bool ciSta(String testo, TextStyle stile, double spazio, int righe) {
  final p = TextPainter(
      text: TextSpan(text: testo, style: stile),
      textDirection: TextDirection.ltr,
      maxLines: righe)
    ..layout(maxWidth: spazio);
  final si = !p.didExceedMaxLines && p.minIntrinsicWidth <= spazio;
  p.dispose();
  return si;
}

/// Durata delle transizioni; zero se il sistema chiede di ridurre il movimento.
Duration durata(BuildContext context, int ms) =>
    MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : Duration(milliseconds: ms);

bool daDestra(BuildContext context) =>
    Directionality.of(context) == TextDirection.rtl;

/// Icona a tratto su griglia 24, del colore del testo che ha intorno.
class Icona extends StatelessWidget {
  const Icona(this.nome, {Key? key, this.lato = 20, this.colore})
      : super(key: key);
  final String nome;
  final double lato;
  final Color? colore;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
      "<svg viewBox='0 0 24 24' fill='none' stroke='#000' stroke-width='1.7' "
      "stroke-linecap='round' stroke-linejoin='round'>${_icone[nome]}</svg>",
      width: lato,
      height: lato,
      excludeFromSemantics: true,
      matchTextDirection: _versi.contains(nome),
      colorFilter: ColorFilter.mode(
          colore ??
              DefaultTextStyle.of(context).style.color ??
              Colori.di(context).t,
          BlendMode.srcIn));
}

/// Se si sta usando la tastiera: solo allora si vede dov'è il fuoco. Flutter
/// lo mostrerebbe anche a chi ha appena cliccato.
final _tastiera = _Tastiera();
bool get conTastiera => _tastiera.value;

class _Tastiera extends ValueNotifier<bool> {
  _Tastiera() : super(false) {
    HardwareKeyboard.instance.addHandler((e) {
      if (e is KeyDownEvent && !_soli.contains(e.logicalKey)) value = true;
      return false;
    });
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
      if (e is PointerDownEvent) value = false;
    });
  }

  /// Da soli non vogliono dire niente (Cmd, per esempio, per una schermata).
  static final _soli = {
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.fn
  };
}

/// L'ora: nelle prove va avanti come dicono loro.
@visibleForTesting
DateTime Function() adesso = DateTime.now;

/// L'ultimo clic che è valso: quando, dove, su cosa, in che finestra.
(DateTime, Offset, int, Size)? _clic;

/// Falso per il secondo clic di un doppio clic se intanto sotto al puntatore è
/// comparso un altro pulsante: chi ha premuto non voleva quello. Se la finestra
/// ha cambiato misura, dentro il puntatore non è più dov'era.
bool _voluto(Offset dove, int cosa, Size finestra) {
  final ora = adesso(), prima = _clic;
  if (prima != null &&
      prima.$3 != cosa &&
      (prima.$4 != finestra || (prima.$2 - dove).distance < 20)) {
    final passato = ora.difference(prima.$1).abs();
    if (passato.inMilliseconds < bind.getDoubleClickTime()) {
      // chi preme di fila non guarda: nemmeno il terzo vale, finché non si
      // ferma. Chi preme con calma aspetta una volta sola
      if (passato < kDoubleTapTimeout) {
        _clic = (ora, prima.$2, prima.$3, prima.$4);
      }
      return false;
    }
  }
  _clic = (ora, dove, cosa, finestra);
  return true;
}

/// Quello che hanno in comune le cose che si premono: mouse, tastiera, tasto
/// destro, contorno quando ci si arriva con Tab, nome per chi usa un lettore
/// di schermo. L'aspetto lo dà [figlio].
class Tocco extends StatefulWidget {
  const Tocco(
      {Key? key,
      required this.vai,
      required this.figlio,
      this.destro,
      this.dire,
      this.aiuto,
      this.scelto,
      this.acceso,
      this.raggio = 12,
      this.taglio,
      this.dentro = false,
      this.margine = EdgeInsetsDirectional.zero,
      this.preme = true,
      this.diFila = false,
      this.coloreFuoco,
      this.autofocus = false,
      this.fuoco})
      : super(key: key);

  final VoidCallback? vai;

  /// Tasto destro del mouse, con il punto in cui si è premuto.
  final void Function(Offset)? destro;
  final Widget Function(BuildContext context, bool sopra, bool fuoco) figlio;

  /// Nome letto da VoiceOver e simili, se il testo dentro non basta.
  final String? dire;
  final String? aiuto;

  /// Scelto fra altri, oppure acceso (interruttori).
  final bool? scelto, acceso;
  final double raggio;

  /// Taglio obliquo: il contorno lo segue, all'interno.
  final Path Function(double)? taglio;

  /// Contorno all'interno, dove fuori verrebbe tagliato.
  final bool dentro;

  /// Quello che [figlio] lascia intorno: si può premere, ma il contorno non lo
  /// comprende. Se è negativo il contorno sta più in fuori.
  final EdgeInsetsDirectional margine;

  /// Si rimpicciolisce appena mentre è premuto.
  final bool preme;

  /// Si preme anche tante volte di fila: quello che c'è scritto cambia ogni
  /// volta, ma fa sempre la stessa cosa.
  final bool diFila;
  final Color? coloreFuoco;
  final bool autofocus;
  final FocusNode? fuoco;

  @override
  State<Tocco> createState() => _ToccoState();
}

class _ToccoState extends State<Tocco> {
  bool _sopra = false, _conFuoco = false, _giu = false;
  Offset _dove = Offset.zero;
  bool get _fuoco => _conFuoco && _tastiera.value;

  @override
  void initState() {
    super.initState();
    _tastiera.addListener(_cambiata);
  }

  @override
  void dispose() {
    _tastiera.removeListener(_cambiata);
    super.dispose();
  }

  void _cambiata() {
    if (_conFuoco) setState(() {});
  }

  void _premi(bool v) {
    if (mounted && _giu != v) setState(() => _giu = v);
  }

  /// Che pulsante è adesso: se cambia nome è un altro, anche se sta lì («Rispondi»
  /// che diventa «Riaggancia», o la «x» che passa alla riga dopo).
  int _chi() {
    if (widget.diFila) return identityHashCode(this);
    final nomi = <Object?>[identityHashCode(this), widget.dire];
    void leggi(RenderObject r) {
      if (r is RenderParagraph) nomi.add(r.text.toPlainText());
      r.visitChildren(leggi);
    }

    leggi(context.findRenderObject()!);
    return Object.hashAll(nomi);
  }

  @override
  Widget build(BuildContext context) {
    final vai = widget.vai;
    Widget w = Builder(builder: (context) {
      // se è su un pulsante che sta qui dentro, il contorno ce l'ha solo quello
      final fuoco = _fuoco && Focus.of(context).hasPrimaryFocus;
      // sempre dentro lo stesso CustomPaint: se no quello che sta qui dentro
      // rinasce, e perde il fuoco appena ci si arriva
      return CustomPaint(
          foregroundPainter: !fuoco
              ? null
              : _Contorno(
                  widget.coloreFuoco ?? Colori.di(context).vt,
                  widget.raggio,
                  widget.taglio,
                  widget.dentro,
                  daDestra(context),
                  widget.margine.resolve(Directionality.of(context))),
          child: widget.figlio(context, _sopra && vai != null, fuoco));
    });
    if (widget.preme) {
      w = AnimatedScale(
          scale: _giu ? .98 : 1, duration: durata(context, 100), child: w);
    }
    w = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: vai == null
            ? null
            : () {
                if (_voluto(_dove, _chi(), View.of(context).physicalSize)) {
                  vai();
                }
              },
        onTapDown: vai == null ? null : (_) => _premi(true),
        onTapUp: vai == null
            ? null
            : (d) {
                _dove = d.globalPosition;
                _premi(false);
              },
        onTapCancel: vai == null ? null : () => _premi(false),
        onSecondaryTapUp: widget.destro == null
            ? null
            : (d) => widget.destro!(d.globalPosition),
        child: w);
    w = FocusableActionDetector(
        enabled: vai != null,
        focusNode: widget.fuoco,
        autofocus: widget.autofocus,
        mouseCursor: vai == null ? MouseCursor.defer : SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _sopra = v),
        onShowFocusHighlight: (v) => setState(() => _conFuoco = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.vai?.call())
        },
        child: ExcludeSemantics(excluding: widget.dire != null, child: w));
    // fuori dal fuoco: se no un lettore di schermo, con Tab, si ferma su
    // qualcosa senza nome
    w = Semantics(
        container: true,
        button: widget.acceso == null,
        enabled: vai != null,
        selected: widget.scelto,
        toggled: widget.acceso,
        label: widget.dire,
        onTap: widget.dire != null ? vai : null,
        child: w);
    return widget.aiuto == null ? w : Aiuto(widget.aiuto!, w);
  }
}

/// Il fumetto che spiega un'icona. Quello di Flutter 3.24 si prende i clic di
/// quello che copre: chi scendeva dal pulsante a quello sotto premeva a vuoto.
class Aiuto extends StatefulWidget {
  const Aiuto(this.testo, this.figlio, {Key? key, this.dito = true})
      : super(key: key);
  final String testo;
  final Widget figlio;

  /// Col dito si apre tenendo premuto. Non su quello che si trascina: chi si
  /// ferma un attimo prima di muoverlo non lo sposterebbe più.
  final bool dito;

  @override
  State<Aiuto> createState() => _AiutoState();
}

class _AiutoState extends State<Aiuto> {
  /// Quando se n'è andato l'ultimo: passando all'icona accanto non si riaspetta.
  static var _ultimo = DateTime(0);

  /// Non un OverlayPortal: da Flutter 3.44, con due nello stesso pulsante (il
  /// nome e la × di una scheda), quando se ne apre uno il lettore di schermo
  /// resta senza parole in tutta la finestra.
  OverlayEntry? _fumetto;
  Timer? _attesa;
  bool _sopra = false;

  /// Di due uno dentro l'altro si vede solo quello più interno.
  _AiutoState? get _intorno => context.findAncestorStateOfType<_AiutoState>();

  void _aspetta() {
    _attesa?.cancel();
    if (widget.testo.isEmpty) return;
    final subito = adesso().difference(_ultimo).inMilliseconds < 300;
    _attesa = Timer(Duration(milliseconds: subito ? 0 : 600), _mostra);
  }

  void _mostra() {
    if (_fumetto != null) return;
    final c = Colori.di(context), strati = Overlay.of(context);
    final questo = context.findRenderObject()! as RenderBox;
    final centro = questo.localToGlobal(questo.size.center(Offset.zero),
        ancestor: strati.context.findRenderObject());
    _fumetto = OverlayEntry(builder: (context) => _disegna(context, c, centro));
    strati.insert(_fumetto!);
  }

  void _togli() {
    _attesa?.cancel();
    if (_fumetto == null) return;
    _ultimo = adesso();
    _fumetto!
      ..remove()
      ..dispose();
    _fumetto = null;
  }

  @override
  void didUpdateWidget(Aiuto prima) {
    super.didUpdateWidget(prima);
    if (prima.testo == widget.testo) return;
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _fumetto?.markNeedsBuild());
  }

  @override
  void dispose() {
    _togli();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
      onEnter: (_) {
        _sopra = true;
        _intorno?._togli();
        _aspetta();
      },
      onExit: (_) {
        _sopra = false;
        _togli();
        final intorno = _intorno;
        if (intorno != null && intorno._sopra) intorno._aspetta();
      },
      // col dito si tiene premuto, e quello che c'è sotto non parte
      child: GestureDetector(
          excludeFromSemantics: true,
          supportedDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
            PointerDeviceKind.invertedStylus
          },
          onLongPress: widget.testo.isEmpty || !widget.dito
              ? null
              : () {
                  _mostra();
                  _attesa?.cancel();
                  _attesa = Timer(const Duration(seconds: 3), _togli);
                },
          child:
              Listener(onPointerDown: (_) => _togli(), child: widget.figlio)));

  Widget _disegna(BuildContext context, Colori c, Offset centro) =>
      Positioned.fill(
          child: IgnorePointer(
              child: CustomSingleChildLayout(
                  delegate: _Vicino(centro),
                  child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: durata(context, 150),
                      builder: (_, v, figlio) =>
                          Opacity(opacity: v, child: figlio),
                      child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          // si deve staccare dalle due metà, che hanno colori
                          // opposti
                          decoration: BoxDecoration(
                              color: c.p3,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: c.ln),
                              boxShadow: [
                                BoxShadow(
                                    color: c.ombra,
                                    blurRadius: 16,
                                    offset: const Offset(0, 4))
                              ]),
                          child: DefaultTextStyle(
                              style: inter(12.5, colore: c.t),
                              child: Text(widget.testo)))))));
}

/// Appena sotto a [centro], o sopra. Dove non ci sta (la striscia di chi riceve
/// è alta poco più di un pulsante) di fianco.
class _Vicino extends SingleChildLayoutDelegate {
  const _Vicino(this.centro);
  final Offset centro;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size s, Size f) {
    if (centro.dy - f.height < 34 && s.height - centro.dy - f.height < 34) {
      final prima = centro.dx - 24 - f.width;
      return Offset(prima < 10 ? centro.dx + 24 : prima,
          (centro.dy - f.height / 2).clamp(0, max(0, s.height - f.height)));
    }
    return positionDependentBox(
        size: s,
        childSize: f,
        target: centro,
        verticalOffset: 24,
        preferBelow: true);
  }

  @override
  bool shouldRelayout(_Vicino prima) => prima.centro != centro;
}

class _Contorno extends CustomPainter {
  const _Contorno(this.colore, this.raggio, this.taglio, this.dentro,
      this.specchio, this.margine);
  final Color colore;
  final double raggio;
  final Path Function(double)? taglio;
  final bool dentro, specchio;
  final EdgeInsets margine;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = colore;
    if (taglio == null) {
      final m = dentro ? -3.0 : 3.0;
      canvas.drawRRect(
          RRect.fromRectAndRadius(margine.deflateRect(Offset.zero & size),
                  Radius.circular(raggio))
              .inflate(m),
          p);
      return;
    }
    // il contorno segue il taglio, 5 px più in dentro
    final forma = taglio!(size.width);
    canvas
      ..save()
      ..translate(5, 5)
      ..scale(1 - 10 / size.width, 1 - 10 / size.height)
      ..drawPath(specchio ? specchiata(forma, size.width) : forma, p)
      ..restore();
  }

  @override
  bool shouldRepaint(_Contorno prima) =>
      prima.colore != colore || prima.raggio != raggio;
}

/// Ritaglia un pulsante con uno dei tagli obliqui di forme.dart.
class Taglio extends CustomClipper<Path> {
  const Taglio(this.forma, this.specchio);
  final Path Function(double) forma;
  final bool specchio;

  @override
  Path getClip(Size size) =>
      specchio ? specchiata(forma(size.width), size.width) : forma(size.width);

  @override
  bool shouldReclip(Taglio prima) =>
      prima.forma != forma || prima.specchio != specchio;
}

/// verde: quello che si fa di solito; pannello: gli altri; testo: senza fondo;
/// scuro: nella metà di questo computer; rosso: cose che non si annullano.
enum Tono { verde, pannello, testo, scuro, rosso }

class Pulsante extends StatelessWidget {
  const Pulsante(this.testo,
      {Key? key,
      required this.vai,
      this.tono = Tono.pannello,
      this.icona,
      this.dopo,
      this.alto = 40,
      this.largo,
      this.lati = const EdgeInsets.symmetric(horizontal: 16),
      this.raggio = 12,
      this.corpo = 14,
      this.spazio = 8,
      this.fondo,
      this.sopra,
      this.colore,
      this.taglio,
      this.dire,
      this.aiuto,
      this.coloreFuoco,
      this.dentro = false,
      this.preme = true,
      this.separati = false,
      this.coda,
      this.autofocus = false,
      this.fuoco})
      : super(key: key);

  /// Vuoto: solo l'icona (allora serve [dire]).
  final String testo;
  final VoidCallback? vai;
  final Tono tono;

  /// Icona prima e dopo il testo.
  final String? icona, dopo;
  final double alto, raggio, corpo, spazio;
  final double? largo;
  final EdgeInsetsGeometry lati;

  /// Colori diversi da quelli del [tono]: fondo, passaggio del mouse, testo.
  final Color? fondo, sopra, colore;
  final Path Function(double)? taglio;
  final String? dire, aiuto;
  final Color? coloreFuoco;
  final bool dentro, preme, autofocus;

  /// Testo da una parte e icona [dopo] dall'altra, in un pulsante largo.
  final bool separati;

  /// Un pezzo dopo il testo: quanti sono, o quanti restano da leggere.
  final Widget? coda;
  final FocusNode? fuoco;

  /// Quanto è largo con il suo testo, senza icone.
  double get serve =>
      larghezza(testo, inter(corpo, peso: w600)).ceilToDouble() +
      lati.horizontal;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final (Color sotto, Color su, Color? scritta) = switch (tono) {
      Tono.verde => (Colori.v, c.vh, Colori.sv),
      Tono.pannello => (c.p3, Color.lerp(c.p3, c.t, .18)!, c.t),
      Tono.testo => (c.p2.withOpacity(0), c.p2, null),
      Tono.scuro => (c.mt, Color.lerp(c.mt, c.mio, .14)!, c.mio),
      Tono.rosso => (
          const Color(0xFFD93A3F),
          const Color(0xFFC22E33),
          Colors.white
        )
    };
    final spento = vai == null;
    return Tocco(
        vai: vai,
        dire: dire,
        aiuto: aiuto,
        raggio: raggio,
        taglio: taglio,
        dentro: dentro,
        preme: preme,
        coloreFuoco: coloreFuoco ?? (taglio != null ? scritta : null),
        autofocus: autofocus,
        fuoco: fuoco,
        figlio: (context, premi, _) {
          final base = DefaultTextStyle.of(context).style.color;
          Widget w = AnimatedContainer(
              duration: durata(context, 150),
              decoration: BoxDecoration(
                  color: !premi
                      ? fondo ?? sotto
                      : sopra ??
                          (fondo == null
                              ? su
                              : Color.lerp(fondo, Colors.black, .15)),
                  borderRadius:
                      taglio != null ? null : BorderRadius.circular(raggio)),
              // le misure stanno qui dentro: cambia piano solo il colore
              child: Container(
                  height: alto,
                  width: largo,
                  padding: lati,
                  alignment: largo == null ? null : Alignment.center,
                  child: DefaultTextStyle(
                      style: inter(corpo,
                          peso: w600, colore: colore ?? scritta ?? base),
                      child: Row(
                          mainAxisSize:
                              separati ? MainAxisSize.max : MainAxisSize.min,
                          mainAxisAlignment: separati
                              ? MainAxisAlignment.spaceBetween
                              : MainAxisAlignment.center,
                          children: [
                            if (icona != null) Icona(icona!),
                            if (icona != null && testo.isNotEmpty)
                              SizedBox(width: spazio),
                            if (testo.isNotEmpty)
                              Flexible(
                                  child: Text(testo,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis)),
                            if (coda != null) ...[
                              SizedBox(width: spazio),
                              coda!
                            ],
                            if (dopo != null) SizedBox(width: spazio),
                            if (dopo != null) Icona(dopo!)
                          ]))));
          if (taglio != null) {
            w = ClipPath(clipper: Taglio(taglio!, daDestra(context)), child: w);
          }
          return spento ? Opacity(opacity: .5, child: w) : w;
        });
  }
}

/// Pulsante con la sola icona.
class PulsanteIcona extends StatelessWidget {
  const PulsanteIcona(this.icona,
      {Key? key,
      required this.dire,
      required this.vai,
      this.lato = 34,
      this.grande = 20,
      this.raggio = 10,
      this.scelto,
      this.sopra,
      this.coloreFuoco,
      this.fuoco})
      : super(key: key);
  final String icona;

  /// Cosa fa: è anche il fumetto.
  final String dire;
  final VoidCallback? vai;
  final double lato, grande, raggio;

  /// Per quelli che restano premuti: allora l'icona è verde.
  final bool? scelto;
  final Color? sopra, coloreFuoco;
  final FocusNode? fuoco;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Tocco(
        vai: vai,
        dire: dire,
        aiuto: dire,
        scelto: scelto,
        raggio: raggio,
        preme: false,
        coloreFuoco: coloreFuoco,
        fuoco: fuoco,
        figlio: (context, premi, _) => Opacity(
            opacity: vai == null ? .5 : 1,
            child: AnimatedContainer(
                duration: durata(context, 150),
                width: lato,
                height: lato,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: premi
                        ? (sopra ?? c.p3)
                        : (sopra ?? c.p3).withOpacity(0),
                    borderRadius: BorderRadius.circular(raggio)),
                child: Icona(icona,
                    lato: grande,
                    colore: scelto == true ? coloreFuoco ?? c.vt : null))));
  }
}

/// Pastiglia da scegliere: le etichette della rubrica.
class Pastiglia extends StatelessWidget {
  const Pastiglia(this.testo,
      {Key? key,
      required this.scelta,
      required this.vai,
      this.destro,
      this.colore})
      : super(key: key);
  final String testo;
  final bool scelta;
  final VoidCallback vai;
  final VoidCallback? destro;
  final Color? colore;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Tocco(
        vai: vai,
        destro: destro == null ? null : (_) => destro!(),
        scelto: scelta,
        raggio: 16,
        preme: false,
        figlio: (context, premi, _) => AnimatedContainer(
            duration: durata(context, 150),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
                color: scelta ? c.t : (premi ? c.p2 : c.p2.withOpacity(0)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scelta ? c.t : c.ln)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (colore != null)
                Padding(
                    padding: const EdgeInsetsDirectional.only(end: 7),
                    child: Pallino(colore!, lato: 9)),
              Flexible(
                  child: Text(testo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          inter(13.5, peso: w600, colore: scelta ? c.bg : c.t)))
            ])));
  }
}

class Pallino extends StatelessWidget {
  const Pallino(this.colore, {Key? key, this.lato = 8, this.vuoto = false})
      : super(key: key);
  final Color colore;
  final double lato;
  final bool vuoto;

  @override
  Widget build(BuildContext context) => SizedBox(
      width: lato,
      height: lato,
      child: DecoratedBox(
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: vuoto ? null : colore,
              border: vuoto ? Border.all(color: colore, width: 1.5) : null)));
}

/// Acceso o spento, subito, senza pulsante per salvare.
class Interruttore extends StatelessWidget {
  const Interruttore(this.acceso, {Key? key, required this.dire, this.vai})
      : super(key: key);
  final bool acceso;
  final String dire;
  final VoidCallback? vai;

  @override
  Widget build(BuildContext context) => Tocco(
      vai: vai,
      dire: dire,
      acceso: acceso,
      raggio: 14,
      preme: false,
      figlio: (context, _, __) => Levetta(acceso, ferma: vai == null));
}

/// L'interruttore da vedere, dove si preme tutta la riga.
class Levetta extends StatelessWidget {
  const Levetta(this.acceso, {Key? key, this.ferma = false}) : super(key: key);
  final bool acceso, ferma;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final tempo = durata(context, 180);
    return Opacity(
        opacity: ferma ? .55 : 1,
        child: AnimatedContainer(
            duration: tempo,
            width: 46,
            height: 28,
            decoration: BoxDecoration(
                color: acceso ? Colori.v : c.p3,
                borderRadius: BorderRadius.circular(14),
                border:
                    Border.all(color: acceso ? Colori.v : c.t2, width: 1.5)),
            child: AnimatedAlign(
                duration: tempo,
                alignment: acceso
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3.5),
                    child: Pallino(acceso ? Colori.sv : c.t2, lato: 18)))));
  }
}

/// Dove si può dividere una frase. Cinese e giapponese non hanno spazi: lì dopo
/// una virgola o un punto, o dove dopo le lettere piccole («の», «を») comincia
/// un'altra parola.
final _traParole = RegExp(r' |(?<=[、。，；：！？])(?!$)|'
    r'(?<=[\u3041-\u3096])(?<![おご])(?=[\u30a1-\u30fa\u4e00-\u9fff])');

/// Divide [testo] dove le due righe vengono più simili, e dice quanto è larga
/// la più lunga.
(String, double) aMeta(String testo, TextStyle stile) {
  var meglio = (testo, double.infinity);
  for (final m in _traParole.allMatches(testo)) {
    final sopra = testo.substring(0, m.start), sotto = testo.substring(m.end);
    final w = max(larghezza(sopra, stile), larghezza(sotto, stile));
    if (w <= meglio.$2) meglio = ('$sopra\n$sotto', w);
  }
  return meglio.$2.isFinite ? meglio : (testo, larghezza(testo, stile));
}

/// Se [testo] non ci sta in una riga ne fa due, il più possibile uguali; se non
/// bastano, va a capo da solo.
String inDueRighe(String testo, TextStyle stile, double largo) {
  if (larghezza(testo, stile) <= largo) return testo;
  final (due, w) = aMeta(testo, stile);
  return w <= largo ? due : testo;
}

/// Un campo di testo senza niente intorno: il fondo e il bordo li mette chi lo
/// usa, qualunque sia il tema.
InputDecoration nudo(String esempio, TextStyle stile) => InputDecoration(
    isCollapsed: true,
    contentPadding: EdgeInsets.zero,
    filled: false,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
    hintText: esempio,
    hintStyle: stile);

EditableTextState? _campoDi(FocusNode nodo) =>
    nodo.context?.findAncestorStateOfType<EditableTextState>();

/// Ridà la tastiera a chi l'aveva. In un campo il cursore resta dov'è: con il
/// solo fuoco le versioni nuove di Flutter selezionano tutto.
void riprendi(FocusNode nodo) {
  final campo = _campoDi(nodo);
  campo == null ? nodo.requestFocus() : campo.requestKeyboard();
}

/// Il riquadro disegnato attorno a un campo [nudo]: per scrivere si clicca
/// ovunque lì dentro, non solo sulla riga del testo.
class Scrivibile extends StatelessWidget {
  const Scrivibile(this.fuoco, {Key? key, required this.child})
      : super(key: key);
  final FocusNode fuoco;
  final Widget child;

  /// Sul testo fa tutto il campo, che conta anche i doppi clic.
  bool _attorno(Offset dove) => !fuoco.rect.contains(dove);

  // il cursore va nel punto più vicino, come cliccando sul testo; con Maiusc si
  // sceglie fin lì
  void _clic(TapUpDetails d) {
    final campo = _campoDi(fuoco);
    if (campo == null) return;
    final dove = campo.renderEditable.getPositionForPoint(d.globalPosition);
    final v = campo.textEditingValue, da = v.selection;
    campo.userUpdateTextEditingValue(
        v.copyWith(
            selection: da.isValid && HardwareKeyboard.instance.isShiftPressed
                ? da.copyWith(extentOffset: dove.offset)
                : TextSelection.fromPosition(dove)),
        SelectionChangedCause.tap);
    campo.requestKeyboard();
  }

  void _chiudiMenu() => _campoDi(fuoco)?.hideToolbar();

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
      onTapOutside: (_) => _chiudiMenu(),
      child: MouseRegion(
          cursor: SystemMouseCursors.text,
          child: Listener(
              onPointerDown: (e) {
                // per lui non è un clic fuori: il suo menu resterebbe aperto
                if (_attorno(e.position)) _chiudiMenu();
                // un testo già scelto quando il campo si apre: Flutter sul Mac
                // non apre il menu del tasto destro se prima non l'ha preparato
                if (defaultTargetPlatform == TargetPlatform.macOS &&
                    e.buttons == kSecondaryMouseButton) {
                  _campoDi(fuoco)
                    ?..toggleToolbar()
                    ..hideToolbar();
                }
              },
              child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  gestures: {
                    _Margine: GestureRecognizerFactoryWithHandlers<_Margine>(
                        _Margine.new,
                        (r) => r
                          ..vale = _attorno
                          ..onTapUp = _clic)
                  },
                  child: child))));
}

class _Margine extends TapGestureRecognizer {
  late bool Function(Offset) vale;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      vale(event.position) && super.isPointerAllowed(event);
}

/// Quello che c'è in una scheda. Quando davanti ce n'è un'altra sta fermo e non
/// riceve la tastiera, nemmeno con Tab; tornandoci riprende da dove era.
class Davanti extends StatefulWidget {
  const Davanti(this.si, {Key? key, required this.child}) : super(key: key);
  final bool si;
  final Widget child;

  @override
  State<Davanti> createState() => _DavantiState();
}

class _DavantiState extends State<Davanti> {
  late final _nodo = FocusNode(
      skipTraversal: true,
      canRequestFocus: false,
      descendantsAreFocusable: widget.si);
  FocusNode? _era;

  @override
  void didUpdateWidget(Davanti prima) {
    super.didUpdateWidget(prima);
    if (prima.si == widget.si) return;
    if (!widget.si) {
      _era = _nodo.hasFocus ? FocusManager.instance.primaryFocus : null;
    }
    _nodo.descendantsAreFocusable = widget.si;
    // subito: a fine giro si fanno avanti le finestrelle, e vincono loro
    if (widget.si && (_era?.context?.mounted ?? false)) riprendi(_era!);
  }

  @override
  void dispose() {
    _nodo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TickerMode(
      enabled: widget.si,
      child: Focus(
          focusNode: _nodo, includeSemantics: false, child: widget.child));
}

/// Lampeggia finché si aspetta qualcosa; fermo se il sistema riduce il movimento.
class Batte extends StatefulWidget {
  const Batte(
      {Key? key, required this.figlio, this.ms = 1000, this.attivo = true})
      : super(key: key);
  final Widget figlio;
  final int ms;
  final bool attivo;

  @override
  State<Batte> createState() => _BatteState();
}

class _BatteState extends State<Batte> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: Duration(milliseconds: widget.ms));

  void _aggiorna() {
    if (widget.attivo && !MediaQuery.of(context).disableAnimations) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _aggiorna();
  }

  @override
  void didUpdateWidget(Batte prima) {
    super.didUpdateWidget(prima);
    _aggiorna();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: Tween(begin: 1.0, end: .25)
          .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.figlio);
}

// Quelle che indicano una direzione: da destra si guardano allo specchio.
const _versi = {'dx', 'sx', 'fuori', 'freccia', 'riduci', 'apri'};

// Tracciati su griglia 24×24, tratto 1,7: gli stessi del prototipo.
const _icone = {
  'cerca': "<circle cx='11' cy='11' r='6.5'/><path d='m20 20-4.2-4.2'/>",
  'copia':
      "<rect x='8.5' y='8.5' width='11' height='11' rx='3'/><path d='M5.6 15.4A2.6 2.6 0 0 1 4.5 13.2V7.5a3 3 0 0 1 3-3h5.7a2.6 2.6 0 0 1 2.2 1.1'/>",
  'ok': "<path d='m5 12.5 4.5 4.5L19 7.5'/>",
  'giro':
      "<path d='M19.5 12a7.5 7.5 0 1 1-2.3-5.4'/><path d='M19.8 3.8v4.2h-4.2'/>",
  'matita':
      "<path d='m14.5 6 3.5 3.5M5 19l.9-4L16.3 4.7a1.7 1.7 0 0 1 2.4 0l.6.6a1.7 1.7 0 0 1 0 2.4L9 18.1z'/>",
  'ingranaggio':
      "<circle cx='12' cy='12' r='2.7'/><path d='M10.31 5.88L10.55 3.52L13.45 3.52L13.69 5.88L15.13 6.47L16.96 4.98L19.02 7.04L17.53 8.87L18.12 10.31L20.48 10.55L20.48 13.45L18.12 13.69L17.53 15.13L19.02 16.96L16.96 19.02L15.13 17.53L13.69 18.12L13.45 20.48L10.55 20.48L10.31 18.12L8.87 17.53L7.04 19.02L4.98 16.96L6.47 15.13L5.88 13.69L3.52 13.45L3.52 10.55L5.88 10.31L6.47 8.87L4.98 7.04L7.04 4.98L8.87 6.47z'/>",
  'vista':
      "<path d='M4 7.5h8M17.5 7.5H20M4 16.5h2.5M12 16.5h8'/><circle cx='14.7' cy='7.5' r='2.5'/><circle cx='9.2' cy='16.5' r='2.5'/>",
  'punti':
      "<g fill='currentColor' stroke='none'><circle cx='6' cy='12' r='1.6'/><circle cx='12' cy='12' r='1.6'/><circle cx='18' cy='12' r='1.6'/></g>",
  'giu': "<path d='m7 10 5 5 5-5'/>",
  'dx': "<path d='m10 7 5 5-5 5'/>",
  'sx': "<path d='m14 7-5 5 5 5'/>",
  'piu': "<path d='M12 5.5v13M5.5 12h13'/>",
  'x': "<path d='m6.5 6.5 11 11M17.5 6.5l-11 11'/>",
  'stella':
      "<path d='m12 4.2 2.4 4.9 5.4.8-3.9 3.8.9 5.4-4.8-2.5-4.8 2.5.9-5.4-3.9-3.8 5.4-.8z'/>",
  'orologio': "<circle cx='12' cy='12' r='8'/><path d='M12 7.5V12l3 2'/>",
  'rete':
      "<rect x='9' y='3.8' width='6' height='5' rx='1.5'/><rect x='3.5' y='15.2' width='6' height='5' rx='1.5'/><rect x='14.5' y='15.2' width='6' height='5' rx='1.5'/><path d='M12 8.8V12M6.5 15.2V12h11v3.2'/>",
  'rubrica':
      "<rect x='5.5' y='3.8' width='14' height='16.4' rx='3'/><circle cx='12.5' cy='10' r='2.3'/><path d='M8.8 16.2a3.8 3.8 0 0 1 7.4 0M3.5 8h2M3.5 12h2M3.5 16h2'/>",
  'pc':
      "<rect x='3.5' y='4.5' width='17' height='11.5' rx='2.5'/><path d='M9 19.8h6M12 16v3.8'/>",
  'file':
      "<path d='M4 8.2A2.7 2.7 0 0 1 6.7 5.5h2.5c.7 0 1.3.3 1.8.8l1 1.2h5.3A2.7 2.7 0 0 1 20 10.2v6.1a2.7 2.7 0 0 1-2.7 2.7H6.7A2.7 2.7 0 0 1 4 16.3z'/><path d='M9.5 13.2h5m-2-2.1 2.1 2.1-2.1 2.1'/>",
  'cam':
      "<rect x='3.5' y='6.5' width='12' height='11' rx='3'/><path d='m15.5 10.8 5-2.8v8l-5-2.8'/>",
  'term':
      "<rect x='3.5' y='5' width='17' height='14' rx='3'/><path d='m7.5 10 2.5 2.2-2.5 2.2M12.5 15h4'/>",
  'tunnel':
      "<path d='M3.5 19.2h17M5.2 19.2v-6.6a6.8 6.8 0 0 1 13.6 0v6.6M9.2 19.2v-6.1a2.8 2.8 0 0 1 5.6 0v6.1'/>",
  'mano': "<path d='m8.5 12.5 2.4 2.3 4.6-5'/><circle cx='12' cy='12' r='8'/>",
  'occhio':
      "<path d='M3.5 12S6.5 6.5 12 6.5 20.5 12 20.5 12 17.5 17.5 12 17.5 3.5 12 3.5 12z'/><circle cx='12' cy='12' r='2.6'/>",
  'tag':
      "<path d='M4.5 5.7v5.4c0 .6.2 1.2.7 1.6l6.7 6.7a2 2 0 0 0 2.9 0l4.6-4.6a2 2 0 0 0 0-2.9l-6.7-6.7a2.3 2.3 0 0 0-1.6-.7H5.7a1.2 1.2 0 0 0-1.2 1.2z'/><path d='M8.7 8.7h.01'/>",
  'spunte':
      "<rect x='4.5' y='4.5' width='15' height='15' rx='4'/><path d='m8.7 12.2 2.3 2.3 4.3-4.7'/>",
  'fuori':
      "<path d='M13.5 4.5h6v6M19.5 4.5l-8.3 8.3M17.5 14v3a2.5 2.5 0 0 1-2.5 2.5H7A2.5 2.5 0 0 1 4.5 17V9A2.5 2.5 0 0 1 7 6.5h3'/>",
  'cestino':
      "<path d='M5 7h14M9.5 7V5.5a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1V7M6.8 7l.7 10.7a2 2 0 0 0 2 1.8h5a2 2 0 0 0 2-1.8L17.2 7M10.2 11v4.5M13.8 11v4.5'/>",
  'su': "<path d='M12 19V6m-5.5 5L12 5.5 17.5 11'/>",
  'doc':
      "<path d='M7 4.5h6.5l4.5 4.5v8.5a2 2 0 0 1-2 2H7.5a2 2 0 0 1-2-2v-11a2 2 0 0 1 1.5-2z'/><path d='M13.5 4.5V9H18'/>",
  'avviso': "<path d='M12 4.5 3.8 18.7h16.4zM12 10.5v3.7M12 16.6h.01'/>",
  'lucchetto':
      "<rect x='5.5' y='10.5' width='13' height='9.5' rx='3'/><path d='M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5'/>",
  'spegni': "<path d='M12 4v7M7.3 6.8a7.3 7.3 0 1 0 9.4 0'/>",
  'scende': "<path d='M12 5.5v13M6.5 13l5.5 5.5 5.5-5.5'/>",
  'scudo':
      "<path d='M12 3.8 5.5 6.2v5.3c0 4 2.7 7 6.5 8.7 3.8-1.7 6.5-4.7 6.5-8.7V6.2z'/><path d='m9.2 12 2 2 3.6-4'/>",
  'mic':
      "<rect x='9.2' y='3.8' width='5.6' height='10' rx='2.8'/><path d='M6 11.5a6 6 0 0 0 12 0M12 17.5v2.7'/>",
  'tel':
      "<path d='M7.3 4.5 9.5 9 7.6 10.7a11 11 0 0 0 5.7 5.7L15 14.5l4.5 2.2c.3 1.9-1.2 3.5-3 3.5C9.7 20 4 14.3 3.8 7.5c0-1.8 1.6-3.3 3.5-3z'/>",
  'chat':
      "<path d='M5.5 17.2A7.3 7.3 0 0 1 4 12.7C4 8.5 7.6 5.2 12 5.2s8 3.3 8 7.5-3.6 7.5-8 7.5c-1.2 0-2.3-.2-3.3-.7L4.8 20.3z'/>",
  'rec':
      "<circle cx='12' cy='12' r='8'/><circle cx='12' cy='12' r='3.4' fill='currentColor' stroke='none'/>",
  'pieno':
      "<path d='M4.5 9V6.5a2 2 0 0 1 2-2H9M15 4.5h2.5a2 2 0 0 1 2 2V9M19.5 15v2.5a2 2 0 0 1-2 2H15M9 19.5H6.5a2 2 0 0 1-2-2V15'/>",
  'tasti':
      "<rect x='3' y='6.5' width='18' height='11' rx='2.8'/><path d='M7 10.2h.01M10.3 10.2h.01M13.7 10.2h.01M17 10.2h.01M8.5 14h7'/>",
  'fulmine': "<path d='M13 3.8 5.5 13.5H11l-1 6.7 8-10.2h-5.7z'/>",
  'utente':
      "<circle cx='12' cy='8.5' r='3.7'/><path d='M4.8 19.5a7.3 7.3 0 0 1 14.4 0'/>",
  'riduci':
      "<rect x='3.8' y='5' width='16.4' height='14' rx='3'/><path d='M9.5 5v14M16.2 9.8 14 12l2.2 2.2'/>",
  'apri':
      "<rect x='3.8' y='5' width='16.4' height='14' rx='3'/><path d='M9.5 5v14M14 9.8l2.2 2.2-2.2 2.2'/>",
  'casa':
      "<path d='m4 11.5 8-7 8 7M6.5 9.5V18a1.5 1.5 0 0 0 1.5 1.5h8a1.5 1.5 0 0 0 1.5-1.5V9.5'/>",
  'cartella':
      "<path d='M4 8.2A2.7 2.7 0 0 1 6.7 5.5h2.5c.7 0 1.3.3 1.8.8l1 1.2h5.3A2.7 2.7 0 0 1 20 10.2v6.1a2.7 2.7 0 0 1-2.7 2.7H6.7A2.7 2.7 0 0 1 4 16.3z'/>",
  'disco':
      "<path d='M3.5 13h17M7.9 5.5h8.2a2 2 0 0 1 1.9 1.3l2.5 6.2v3a2.5 2.5 0 0 1-2.5 2.5H6A2.5 2.5 0 0 1 3.5 16v-3L6 6.8a2 2 0 0 1 1.9-1.3zM7.3 15.8h.01M10.6 15.8h.01'/>",
  'freccia': "<path d='M5 12h13.5m-5.5-5.5 5.5 5.5-5.5 5.5'/>",
  'suono':
      "<path d='M4.5 10v4h3l4 3.5v-11L7.5 10zM15 9.5a3.5 3.5 0 0 1 0 5M17.5 7a7 7 0 0 1 0 10'/>",
  'appunti':
      "<rect x='5.5' y='5.5' width='13' height='14.5' rx='3'/><path d='M9.5 5.5a2.5 2.5 0 0 1 5 0V7h-5zM9 12h6M9 15.5h4'/>",
  'mouse':
      "<rect x='7' y='3.8' width='10' height='16.4' rx='5'/><path d='M12 7.5v3'/>",
  'scambia':
      "<path d='M4.5 8.5h13m-3-3.5 3.5 3.5-3.5 3.5M19.5 15.5h-13m3-3.5L6 15.5 9.5 19'/>",
  'pausa': "<path d='M9 6v12M15 6v12'/>",
  'puntina': "<path d='M9 4.5h6l-.7 5.5 2.7 3H7l2.7-3zM12 13v6.5'/>",
  'info': "<circle cx='12' cy='12' r='8'/><path d='M12 11.3v4.5M12 8.3h.01'/>",
  'lingua':
      "<circle cx='12' cy='12' r='8'/><path d='M4 12h16M12 4c2.5 2.3 3.5 5 3.5 8s-1 5.7-3.5 8c-2.5-2.3-3.5-5-3.5-8s1-5.7 3.5-8z'/>",
  'meno': "<path d='M5.5 12h13'/>",
  'alto': "<path d='m7 14.3 5-5 5 5'/>",
  'foto':
      "<path d='M8.3 7 9.5 5.2a1.4 1.4 0 0 1 1.2-.7h2.6a1.4 1.4 0 0 1 1.2.7L15.7 7'/><rect x='3.5' y='7' width='17' height='12' rx='3'/><circle cx='12' cy='13' r='3.2'/>"
};

const _pezzoChiaro =
    'M 94,1.6 L 265,1.6 C 286.5,1.6 303.5,17.2 303.5,37.5 C 303.5,58.5 '
    '288,73.8 265,73.8 L 119.2,73.8 C 98.1,73.8 84,87.9 84,108.9 L '
    '84,180.8 C 84,202.2 96.1,215.8 118.2,215.8 L 198.4,215.8 C '
    '212.6,215.8 223.2,224.1 223.2,237.7 C 223.2,244.7 220.4,249.3 '
    '215.4,255.2 L 195.1,280.2 C 190.3,286.2 183.8,289.5 174.5,289.5 L '
    '82,289.5 C 36.2,289.5 1.7,256.3 1.7,209.4 L 1.7,100.5 C 1.7,45.7 '
    '39.8,1.6 94,1.6 Z';
const _pezzoVerde =
    'M 311.8,95.5 L 398.8,95.5 C 442.3,95.5 477.7,131.3 477.7,176.9 L '
    '477.7,297 C 477.7,342.8 444,376.7 399.7,376.7 L 219.7,376.7 C '
    '198.6,376.7 183.5,362.1 183.5,342.2 C 183.5,322 198.4,306.2 '
    '220.1,306.2 L 365.6,306.2 C 384.2,306.2 397,292.3 397,273.6 L '
    '397,201.4 C 397,181.5 384.2,167.8 364.8,167.8 L 286.2,167.8 C '
    '271.6,167.8 261,159.1 261,145.8 C 261,138.9 263.3,134.2 269,127.4 '
    'L 284.4,108.6 C 291.6,99.7 298.8,95.5 311.8,95.5 Z';

/// Il simbolo con i suoi due pezzi, uniti o staccati (da 0 a 1): sono i due
/// computer che si collegano.
class Simbolo extends StatelessWidget {
  const Simbolo(
      {Key? key, this.largo = 104, this.stacco = 0, this.sullaPagina = false})
      : super(key: key);
  final double largo, stacco;

  /// Su un fondo che segue il tema: se è chiaro, il pezzo chiaro si fa scuro.
  final bool sullaPagina;

  Widget _pezzo(String forma, String colore, double verso) =>
      Transform.translate(
          offset: Offset(90, 30) * (stacco * verso * largo / 480),
          child: SvgPicture.string(_disegno('0 0 480 380', forma, colore),
              width: largo, excludeFromSemantics: true));

  static String _disegno(String vista, String forma, String colore) =>
      '<svg viewBox="$vista"><defs><linearGradient id="v" '
      'gradientUnits="userSpaceOnUse" x1="183.5" y1="95.5" x2="477.7" '
      'y2="376.7"><stop offset="0" stop-color="#51ED6A"/><stop '
      'offset=".45" stop-color="#00D34C"/><stop offset="1" '
      'stop-color="#008E58"/></linearGradient></defs>'
      '<path fill="$colore" d="$forma"/></svg>';

  @override
  Widget build(BuildContext context) => Stack(children: [
        _pezzo(
            _pezzoChiaro,
            sullaPagina && Theme.of(context).brightness == Brightness.light
                ? '#252A34'
                : '#F5F5F7',
            -1),
        _pezzo(_pezzoVerde, 'url(#v)', 1)
      ]);
}

/// Il pezzo verde del simbolo ingrandito, che esce dalla fine della finestra:
/// riempie lo spazio che ha.
class LatoVerde extends StatelessWidget {
  const LatoVerde({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) => Transform.flip(
      flipX: daDestra(context),
      child: SvgPicture.string(
          Simbolo._disegno('183 40 165 370', _pezzoVerde, 'url(#v)'),
          fit: BoxFit.cover,
          alignment: Alignment.centerLeft,
          excludeFromSemantics: true));
}
