import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/custom_password.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import 'computer.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: le finestrelle per computer. In alto l'aspetto comune, sotto
// quelle della finestra principale.

/// L'aspetto di ogni finestrella: velo, pannello, titolo grande, pulsanti
/// fissi in basso. Ci passa anche CustomAlertDialog (common.dart), cioè tutte
/// quelle dell'app.
class Finestrella extends StatelessWidget {
  const Finestrella(
      {Key? key,
      this.arte,
      this.titolo,
      this.spiega = '',
      required this.corpo,
      this.azioni,
      this.sinistra})
      : super(key: key);

  /// Un disegno in cima, prima del titolo.
  final Widget? arte;
  final Widget? titolo;
  final String spiega;

  /// Null se bastano il titolo e la spiegazione.
  final Widget? corpo;
  final List<Widget>? azioni;

  /// Un altro pulsante, solo testo, dalla parte opposta.
  final (String, VoidCallback)? sinistra;

  /// Larghezza dei moduli: titolo e spiegazione vanno a capo lì, invece di
  /// allargare la finestrella.
  static const larga = 392.0;
  static Widget _aCapo(Widget testo) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: larga), child: testo);

  /// La finestrella si allarga per tenere [sinistra] in riga con gli altri; se
  /// la finestra è troppo stretta va sopra, ma dalla sua parte.
  static bool inDue(BuildContext context, Iterable<Pulsante> tutti) =>
      tutti.fold(0.0, (n, p) => n + p.serve + 8) >
      MediaQuery.sizeOf(context).width - 80;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    OutlineInputBorder orlo(Color colore, double spesso) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: colore, width: spesso));
    var pulsanti = azioni;
    if (sinistra != null) {
      final altro = Pulsante(sinistra!.$1,
          tono: Tono.testo,
          colore: c.t,
          alto: 44,
          lati: const EdgeInsets.symmetric(horizontal: 10),
          vai: sinistra!.$2);
      final due = inDue(context, [
        altro,
        // quello che si accende e si spegne («Accedi») sta in un Obx
        ...?azioni?.map((a) => a is Obx ? a.builder() : a).whereType<Pulsante>()
      ]);
      Widget riga(AlignmentGeometry dove, Widget w) =>
          due ? Align(alignment: dove, heightFactor: 1, child: w) : w;
      pulsanti = [
        riga(
            AlignmentDirectional.centerStart,
            // in riga con i campi è il testo, non il bordo del pulsante
            Transform.translate(
                offset: Offset(daDestra(context) ? 10 : -10, 0), child: altro)),
        riga(
            AlignmentDirectional.centerEnd,
            Wrap(runSpacing: 8, alignment: WrapAlignment.end, children: [
              // lo spazio di Wrap non conta quando si sceglie la larghezza
              for (final a in azioni ?? const <Widget>[])
                Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: a)
            ]))
      ];
    }
    final conAzioni = pulsanti != null && pulsanti.isNotEmpty;
    // in una finestra bassa ogni punto serve a quello che c'è dentro
    final bassa = MediaQuery.sizeOf(context).height < 560;
    return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: durata(context, 260),
        curve: const Cubic(.2, .8, .3, 1),
        builder: (context, x, figlio) => Stack(fit: StackFit.expand, children: [
              // il velo non prende i clic: chi li ascolta è OverlayDialogManager
              IgnorePointer(
                  child: ColoredBox(
                      color: Color.lerp(c.ombra.withOpacity(0), c.ombra, x)!)),
              Opacity(
                  opacity: x,
                  child: Transform.translate(
                      offset: Offset(0, 16 * (1 - x)),
                      child:
                          Transform.scale(scale: .97 + .03 * x, child: figlio)))
            ]),
        child: Theme(
            data: Theme.of(context).copyWith(
                inputDecorationTheme: InputDecorationTheme(
                    filled: true,
                    fillColor: c.campo,
                    isDense: true,
                    contentPadding: const EdgeInsets.all(15),
                    hintStyle: TextStyle(color: c.t2),
                    border: orlo(c.ln, 1),
                    enabledBorder: orlo(c.ln, 1),
                    focusedBorder: orlo(c.vt, 2),
                    errorBorder: orlo(c.rosso, 2),
                    focusedErrorBorder: orlo(c.rosso, 2),
                    errorStyle: inter(13, peso: w600, colore: c.rosso))),
            child: AlertDialog(
                scrollable: true,
                backgroundColor: c.p1,
                surfaceTintColor: Colors.transparent,
                shadowColor: Colors.black,
                elevation: 24,
                shape: RoundedRectangleBorder(
                    side: BorderSide(color: c.ln),
                    borderRadius: BorderRadius.circular(24)),
                insetPadding: EdgeInsets.symmetric(
                    horizontal: 16, vertical: bassa ? 4 : 16),
                icon: arte,
                iconPadding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                title: titolo is Text ? _aCapo(titolo!) : titolo,
                // i titoli con un'icona accanto restano della misura di prima
                titleTextStyle: titolo is Text
                    ? bricolage(25, alto: 1.15, colore: c.t)
                    : bricolage(20, alto: 1.2, colore: c.t),
                // sul Mac lì sopra ci sono i tre pulsanti della finestra
                titlePadding: EdgeInsets.fromLTRB(
                    24, arte == null && (!bassa || isMacOS) ? 28 : 18, 24, 0),
                content: spiega.isEmpty
                    ? corpo
                    : corpo == null
                        ? SizedBox(width: larga, child: Text(spiega))
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                _aCapo(Text(spiega)),
                                const SizedBox(height: 14),
                                corpo!
                              ]),
                contentTextStyle: inter(14, colore: c.t2),
                contentPadding: EdgeInsets.fromLTRB(
                    24,
                    titolo == null ? 28 : (spiega.isEmpty ? 14 : 6),
                    24,
                    conAzioni ? 0 : 24),
                actions: conAzioni ? pulsanti : null,
                actionsAlignment: sinistra == null
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.spaceBetween,
                actionsOverflowButtonSpacing: 8,
                // sopra: un elenco che scorre non deve toccare i pulsanti
                actionsPadding:
                    EdgeInsets.fromLTRB(24, 14, 24, bassa ? 14 : 24),
                buttonPadding: const EdgeInsets.symmetric(horizontal: 8))));
  }
}

/// Cosa non va: in rosso, e detto subito a chi usa un lettore di schermo. In una
/// finestra bassa resterebbe sotto il bordo: si scorre finché si vede.
class Sbaglio extends StatefulWidget {
  const Sbaglio(this.testo, {Key? key}) : super(key: key);
  final String testo;

  @override
  State<Sbaglio> createState() => _SbaglioState();
}

class _SbaglioState extends State<Sbaglio> {
  @override
  void initState() {
    super.initState();
    _inVista();
  }

  @override
  void didUpdateWidget(Sbaglio prima) {
    super.didUpdateWidget(prima);
    if (prima.testo != widget.testo) _inVista();
  }

  // non con Scrollable.ensureVisible: se la scheda non è quella che si vede,
  // porterebbe davanti anche lei
  void _inVista() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final r = context.findRenderObject() as RenderBox;
        if (r.hasSize) r.showOnScreen(duration: durata(context, 200));
      });

  @override
  Widget build(BuildContext context) => Semantics(
      liveRegion: true,
      child: Text(widget.testo,
          style: inter(14, peso: w600, colore: Colori.di(context).rosso)));
}

/// Un campo da riempire in una finestrella.
class Campo {
  Campo(this.nome,
      {this.dire,
      this.esempio = '',
      String valore = '',
      this.manca = '',
      this.segreto = false,
      this.facoltativo = false,
      this.fermo = false,
      this.righe = 1,
      this.massimo,
      this.formati = const [],
      this.verso,
      this.sotto,
      TextEditingController? testo,
      FocusNode? fuoco})
      : testo = testo ??
            TextEditingController.fromValue(TextEditingValue(
                text: valore,
                // quello che c'è di solito si riscrive; una nota si continua
                selection: righe > 1
                    ? const TextSelection.collapsed(offset: -1)
                    : TextSelection(
                        baseOffset: 0, extentOffset: valore.length))),
        fuoco = fuoco ?? FocusNode();

  /// Il nome sopra il campo (vuoto se basta il titolo: allora lo dice [dire], a
  /// chi usa un lettore di schermo), e un esempio dentro.
  final String nome, esempio;
  final String? dire;

  /// Cosa dire se resta vuoto e non è [facoltativo].
  final String manca;
  final bool segreto, facoltativo;

  /// Lo ha deciso chi ha preparato l'app: si legge e basta, ma una password
  /// resta coperta.
  final bool fermo;
  final int righe;
  final int? massimo;
  final List<TextInputFormatter> formati;

  /// Un ID si scrive da sinistra anche nelle lingue da destra.
  final TextDirection? verso;

  /// Un pezzo che riguarda solo questo campo: un avviso su quello che c'è.
  final Widget? sotto;
  final TextEditingController testo;
  final FocusNode fuoco;

  /// Le password si prendono come sono, spazi compresi.
  String get valore => segreto ? testo.text : testo.text.trim();
}

/// Cosa non va: in quale campo (-1 se in nessuno) e perché.
typedef Errore = (int, String);

/// La tastiera torna a [campo], che si rivede anche se si era scesi più giù: chi
/// l'aveva ancora non lo riporta in vista da solo.
void correggi(Campo campo) {
  campo.fuoco.requestFocus();
  campo.fuoco.context
      ?.findAncestorStateOfType<_CampoTestoState>()
      ?.context
      .findRenderObject()
      ?.showOnScreen();
}

/// Una finestrella con dei campi, altri pezzi [prima] e sotto, e i pulsanti.
/// [fai] riceve i valori dei campi: finché restituisce un errore resta aperta e
/// lo mostra. [rosso]: non si torna indietro, e Invio da solo non lo fa; con
/// [invio] sì.
/// [sinistra] è un pulsante in più, solo testo: chiude e fa altro; con [resta]
/// la finestrella rimane aperta. [da] è chi la mostra, se non è quello della
/// scheda aperta: ogni collegamento ha il suo.
///
/// Di quelle con la stessa [etichetta] resta solo l'ultima. Alla fine dice vero
/// se si è fatto, falso se ci si è ripensati, null se l'ha chiusa qualcos'altro.
Future<bool?> modulo(
        {OverlayDialogManager? da,
        String? etichetta,
        Widget? arte,
        required String titolo,
        String spiega = '',
        List<Widget> prima = const [],
        List<Campo> campi = const [],
        List<Widget> Function(StateSetter aggiorna, VoidCallback chiudi)? altro,
        String grigio = 'Cancel',
        String pulsante = '',
        bool rosso = false,
        bool invio = false,
        (String, VoidCallback)? sinistra,
        bool resta = false,
        Future<Errore?> Function(List<String> valori)? fai}) =>
    (da ?? gestore()).show(
        (_, chiudi, __) => _Modulo(
            arte,
            titolo,
            spiega,
            prima,
            campi,
            altro,
            grigio,
            pulsante,
            rosso,
            rosso && !invio,
            sinistra,
            resta,
            fai,
            ([bool? fatto]) => chiudi(fatto ?? false)),
        tag: etichetta);

class _Modulo extends StatefulWidget {
  const _Modulo(
      this.arte,
      this.titolo,
      this.spiega,
      this.prima,
      this.campi,
      this.altro,
      this.grigio,
      this.pulsante,
      this.rosso,
      this.attento,
      this.sinistra,
      this.resta,
      this.fai,
      this.chiudi);
  final Widget? arte;
  final String titolo, spiega, grigio, pulsante;
  final List<Widget> prima;
  final bool rosso, attento, resta;
  final List<Campo> campi;
  final List<Widget> Function(StateSetter, VoidCallback)? altro;
  final (String, VoidCallback)? sinistra;
  final Future<Errore?> Function(List<String>)? fai;
  final void Function([bool?]) chiudi;

  @override
  State<_Modulo> createState() => _ModuloState();
}

class _ModuloState extends State<_Modulo> {
  Errore? _errore;
  bool _aspetta = false;

  @override
  void dispose() {
    for (final c in widget.campi) {
      c.testo.dispose();
      c.fuoco.dispose();
    }
    super.dispose();
  }

  void _sbagliato(Errore e) {
    setState(() {
      _errore = e;
      _aspetta = false;
    });
    if (e.$1 >= 0) correggi(widget.campi[e.$1]);
  }

  Future<void> _fai() async {
    final campi = widget.campi;
    if (_aspetta || widget.fai == null) return;
    final vuoto =
        campi.indexWhere((c) => !c.facoltativo && c.valore.trim().isEmpty);
    if (vuoto >= 0) return _sbagliato((vuoto, translate(campi[vuoto].manca)));
    setState(() {
      _errore = null;
      _aspetta = true;
    });
    Errore? e;
    try {
      e = await widget.fai!([for (final c in campi) c.valore]);
    } catch (perche) {
      // il motivo è per tecnici, e in inglese: resta nel registro
      debugPrint('$perche');
      e = (-1, translate('It did not work: try again'));
    }
    if (!mounted) return;
    e == null ? widget.chiudi(true) : _sbagliato(e);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget;
    final pezzi = [
      ...m.prima,
      for (final (i, campo) in m.campi.indexed)
        CampoTesto(campo,
            sbagliato: _errore?.$1 == i, autofocus: i == 0, invio: _fai),
      // qui, non in fondo: si deve vedere insieme al campo
      if (_errore != null) Sbaglio(_errore!.$2),
      ...?m.altro?.call(setState, m.chiudi)
    ];
    final conPulsante = m.pulsante.isNotEmpty, sinistra = m.sinistra;
    return ConEsc(m.chiudi,
        child: Finestrella(
            arte: m.arte,
            titolo: Text(m.titolo, textAlign: TextAlign.start),
            spiega: m.spiega,
            sinistra: sinistra == null
                ? null
                : (
                    sinistra.$1,
                    () {
                      if (!m.resta) m.chiudi();
                      sinistra.$2();
                    }
                  ),
            corpo: pezzi.isEmpty
                ? null
                : SizedBox(
                    width: Finestrella.larga,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, p) in pezzi.indexed)
                            Padding(
                                // quando compare gli altri non rinascono
                                key: p is Sbaglio ? const ValueKey(0) : null,
                                padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
                                child: p)
                        ])),
            azioni: [
              Pulsante(translate(m.grigio),
                  alto: 44,
                  autofocus: m.campi.isEmpty && (m.attento || !conPulsante),
                  vai: m.chiudi),
              if (conPulsante)
                Pulsante(m.pulsante,
                    tono: m.rosso ? Tono.rosso : Tono.verde,
                    alto: 44,
                    autofocus: m.campi.isEmpty && !m.attento,
                    vai: _aspetta ? null : _fai)
            ]));
  }
}

/// Una [Finestrella] che ha la tastiera per sé; con Esc fa [esc]. Se arriva
/// mentre si guarda un'altra scheda compare andando alla sua: prima la tastiera
/// non la può prendere.
class ConEsc extends StatefulWidget {
  const ConEsc(this.esc, {Key? key, required this.child}) : super(key: key);
  final VoidCallback esc;
  final Widget child;

  @override
  State<ConEsc> createState() => _ConEscState();
}

class _ConEscState extends State<ConEsc> {
  static var _nate = 0;
  final _numero = _nate++, _ambito = FocusScopeNode();
  bool _inVista = false, _vista = false;

  /// A chi torna la tastiera chiusa questa finestrella.
  FocusNode? _prima;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ora = TickerMode.of(context);
    if (ora && !_inVista) {
      final torna = _vista;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // chi ce l'ha qui sotto: non chi l'aveva nella scheda da cui si arriva, e
        // tornando nemmeno una finestrella venuta dopo
        FocusNode? sotto = _ambito.enclosingScope;
        while (sotto is FocusScopeNode &&
            sotto != _ambito &&
            sotto.focusedChild != null) {
          sotto = sotto.focusedChild;
        }
        final altra = sotto?.context?.findAncestorStateOfType<_ConEscState>();
        if (sotto is! FocusScopeNode &&
            (altra == null || altra._numero < _numero)) {
          _prima = sotto;
        } else if (_prima?.context?.mounted ?? false) {
          // andando di là Flutter se lo dimentica
          _prima!.requestFocus();
        }
        // di nuovo qui: si riprende da dove si era
        if (torna) riprendi(_ambito.focusedChild ?? _ambito);
      });
    }
    _inVista = ora;
    _vista |= ora;
  }

  @override
  void dispose() {
    _ambito.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _vista
      ? CallbackShortcuts(
          bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): widget.esc
            },
          child:
              FocusScope(node: _ambito, autofocus: true, child: widget.child))
      : const SizedBox.shrink();
}

/// Il campo di una finestrella, con il nome sopra; per le password c'è l'occhio.
class CampoTesto extends StatefulWidget {
  const CampoTesto(this.campo,
      {Key? key, this.sbagliato = false, this.autofocus = false, this.invio})
      : super(key: key);
  final Campo campo;
  final bool sbagliato, autofocus;
  final VoidCallback? invio;

  @override
  State<CampoTesto> createState() => _CampoTestoState();
}

class _CampoTestoState extends State<CampoTesto> {
  bool _dentro = false, _vedi = false;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final campo = widget.campo;
    final area = campo.righe > 1;
    TextStyle stile(Color colore) => area
        ? inter(15, alto: 1.45, colore: colore)
        : inter(16, alto: 1.3, colore: colore);
    final forte = _dentro || widget.sbagliato;
    final testo = TextField(
        controller: campo.testo,
        focusNode: campo.fuoco,
        autofocus: widget.autofocus,
        readOnly: campo.fermo,
        obscureText: campo.segreto && !_vedi,
        autocorrect: area,
        enableSuggestions: !campo.segreto,
        minLines: campo.righe,
        maxLines: campo.righe,
        textDirection: campo.verso,
        // premendo una casella o l'occhio il cursore resta qui: poi Invio vale
        onTapOutside: (_) {},
        cursorColor: c.vt,
        style: stile(c.t),
        inputFormatters: [
          ...campo.formati,
          if (campo.massimo != null)
            LengthLimitingTextInputFormatter(campo.massimo)
        ],
        decoration: nudo(campo.esempio, stile(c.t2))
            .copyWith(hintTextDirection: campo.verso),
        onSubmitted: area ? null : (_) => widget.invio?.call());
    final casella = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (v) => setState(() => _dentro = v),
        child: Scrivibile(campo.fuoco,
            child: Container(
                height: area ? null : 48,
                padding: area
                    ? const EdgeInsets.symmetric(horizontal: 15, vertical: 12)
                    : EdgeInsetsDirectional.only(
                        start: 15, end: campo.segreto ? 7 : 15),
                decoration: BoxDecoration(
                    color: c.campo, borderRadius: BorderRadius.circular(13)),
                foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                        color: widget.sbagliato
                            ? c.rosso
                            : (_dentro ? c.vt : c.orloCampo),
                        width: forte ? 2 : 1)),
                child: Row(children: [
                  Expanded(
                      child: MergeSemantics(
                          child: Semantics(
                              label: campo.dire ?? campo.nome,
                              child: testo.workaroundFreezeLinuxMint()))),
                  if (campo.segreto && !campo.fermo)
                    PulsanteIcona('occhio',
                        dire: translate(_vedi ? 'Hide' : 'Show'),
                        sopra: Color.lerp(c.campo, c.t, .12),
                        vai: () => setState(() => _vedi = !_vedi))
                  else if (campo.segreto)
                    const SizedBox(
                        width: 8) // il margine che l'occhio si mangia
                ]))));
    final tutto = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fermo(campo.fermo, casella),
          if (campo.sotto != null) campo.sotto!
        ]);
    return campo.nome.isEmpty ? tutto : SottoNome(campo.nome, tutto);
  }
}

/// Un pezzo di finestrella con il suo nome sopra.
class SottoNome extends StatelessWidget {
  const SottoNome(this.nome, this.figlio, {Key? key}) : super(key: key);
  final String nome;
  final Widget figlio;

  @override
  Widget build(BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
                // sul Mac Flutter non dà un nome ai campi: si legge questo
                excluding: !isMacOS,
                child: Text(nome,
                    style:
                        inter(14, peso: w600, colore: Colori.di(context).t))),
            const SizedBox(height: 6),
            figlio
          ]);
}

/// Righe una sotto l'altra, in un riquadro.
class Gruppo extends StatelessWidget {
  const Gruppo(this.righe, {Key? key, this.alto = 54, this.fondo})
      : super(key: key);
  final List<Widget> righe;
  final double alto;

  /// Fuori da una finestrella il pannello è quello più in basso.
  final Color? fondo;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        decoration: BoxDecoration(
            color: fondo ?? c.p2, borderRadius: BorderRadius.circular(20)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, r) in righe.indexed)
            Container(
                constraints: BoxConstraints(minHeight: alto),
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: i == 0
                    ? null
                    : BoxDecoration(
                        border: Border(top: BorderSide(color: c.ln))),
                alignment: AlignmentDirectional.centerStart,
                child: r)
        ]));
  }
}

/// Testo di una riga di [Gruppo], con l'eventuale spiegazione sotto.
class _Doppio extends StatelessWidget {
  const _Doppio(this.testo, [this.sotto]);
  final String testo;
  final String? sotto;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(testo, style: inter(14.5, peso: w600, colore: c.t)),
          if (sotto != null) Text(sotto!, style: inter(13, colore: c.t2))
        ]);
  }
}

// --- finestra principale

const nomiRaccolte = {
  PeerTabIndex.recent: 'Recent',
  PeerTabIndex.fav: 'Favorites',
  PeerTabIndex.lan: 'Local network',
  PeerTabIndex.ab: 'Address book',
  PeerTabIndex.group: 'My computers'
};

void raccolteDaMostrare() {
  final m = gFFI.peerTabModel;
  modulo(
      titolo: translate('Collections to show'),
      spiega: translate(
          'The ones you turn off are not lost: they come back when you turn them on again.'),
      grigio: 'Done',
      altro: (_, __) => [
            AnimatedBuilder(
                animation: m,
                builder: (context, _) => Gruppo(alto: 50, [
                      // Recenti c'è sempre; se era stata nascosta si può riavere
                      for (final r in PeerTabIndex.values)
                        if (m.isEnabled[r.index] &&
                            (r != PeerTabIndex.recent ||
                                !m.isVisibleEnabled[r.index]))
                          Row(children: [
                            Expanded(
                                child: ExcludeSemantics(
                                    child:
                                        _Doppio(translate(nomiRaccolte[r]!)))),
                            const SizedBox(width: 14),
                            Interruttore(m.isVisibleEnabled[r.index],
                                dire: translate(nomiRaccolte[r]!),
                                vai: () => m.setTabVisible(
                                    r.index, !m.isVisibleEnabled[r.index]))
                          ])
                    ]))
          ]);
}

/// Di chi è una rubrica e se si può modificare.
String? descriviRubrica(String nome) {
  final r = gFFI.abModel.addressbooks[nome];
  if (r == null) return null;
  if (r.isPersonal()) return translate('Only yours');
  final di = r.sharedProfile()?.owner ?? '';
  final modo = translate(r.canWrite() ? 'you can edit it' : 'read only');
  return di.isEmpty ? modo : '${traduci('From {}', di)}, $modo';
}

/// Le rubriche in cui si possono mettere dei computer; [altrove] senza quella
/// che si sta guardando.
List<String> rubricheAperte({bool altrove = false}) {
  final ab = gFFI.abModel;
  return ab.addressBooksCanWrite()
    ..removeWhere((n) => altrove && n == ab.currentName.value);
}

/// L'errore da far leggere: quello tecnico resta nel registro.
String _errore(String e) {
  if (!RegExp('Exception|HTTP').hasMatch(e)) return e;
  debugPrint('Rubrica: $e');
  return translate('It did not work: try again');
}

void inRubrica(List<Peer> pc, {bool altrove = false}) {
  final ab = gFFI.abModel;
  final nomi = rubricheAperte(altrove: altrove);
  Future<void> metti(String nome) async {
    final dentro = {...?ab.addressbooks[nome]?.peers.map((p) => p.id)};
    if (pc.every((p) => dentro.contains(p.id))) {
      return dici(translate('It is already in this address book'), bene: false);
    }
    final errore = await ab.addPeersTo([
      for (final p in pc)
        p.toJson()
          // le password non passano da una rubrica all'altra
          ..remove('password')
          ..remove('hash')
    ], nome);
    dici(
        errore != null
            ? _errore(errore)
            : traduci(pc.length == 1 ? 'Added to {}' : 'All added to {}',
                ab.translatedName(nome)),
        bene: errore == null);
  }

  if (nomi.isEmpty) return;
  if (nomi.length == 1) {
    metti(nomi.single);
    return;
  }
  modulo(
      titolo: translate('In which address book?'),
      altro: (_, chiudi) => [
            Gruppo([
              for (final n in nomi)
                Tocco(
                    vai: () {
                      chiudi();
                      metti(n);
                    },
                    raggio: 8,
                    preme: false,
                    figlio: (context, sopra, _) => Row(children: [
                          Expanded(
                              child: _Doppio(
                                  ab.translatedName(n), descriviRubrica(n))),
                          Icona('dx',
                              lato: 18,
                              colore: sopra
                                  ? Colori.di(context).t
                                  : Colori.di(context).t2)
                        ]))
            ])
          ]);
}

/// Aggiunge un computer alla rubrica che si sta guardando o, se è in sola
/// lettura, alla prima in cui si può scrivere.
Future<void> nuovoComputer(
    {List<String> etichette = const [], VoidCallback? poi}) async {
  final ab = gFFI.abModel;
  if (!ab.current.canWrite()) {
    final aperte = rubricheAperte();
    if (aperte.isEmpty) return;
    await ab.setCurrentName(aperte.first);
  }
  if (ab.isCurrentAbFull(true)) return;
  final condivisa = !ab.current.isPersonal();
  final scelte = {...etichette};
  final tutte = ab.currentAbTags.toList();
  modulo(
      titolo: translate('Add a computer'),
      spiega: condivisa
          ? traduci('Whoever uses the address book {} will see it.',
              ab.translatedName(ab.currentName.value))
          : '',
      campi: [
        Campo(translate('ID'),
            esempio: traduci('For example {}', idIntero('123456789')),
            manca: 'The ID is missing',
            formati: [IDTextInputFormatter()],
            verso: TextDirection.ltr),
        Campo(translate('Name'),
            esempio: translate('What you want to call it'), facoltativo: true),
        Campo(translate('Note'), facoltativo: true, massimo: 300),
        if (condivisa)
          Campo(translate('Shared password'), segreto: true, facoltativo: true)
      ],
      altro: (aggiorna, _) => [
            if (tutte.isNotEmpty)
              SottoNome(
                  translate('Tags'), _daScegliere(tutte, scelte, aggiorna))
          ],
      pulsante: translate('Add'),
      fai: (v) async {
        final id = trimID(v[0]);
        if (id.length < 6) {
          return (
            0,
            translate('The ID is longer: check that you typed all of it')
          );
        }
        if (ab.idContainByCurrent(id)) {
          return (0, translate('It is already in this address book'));
        }
        final errore = await ab.addIdToCurrent(
            id, v[1], condivisa ? v[3] : '', scelte.toList(), v[2]);
        if (errore != null) return (-1, _errore(errore));
        dici(translate('Added to the address book'));
        poi?.call();
        return null;
      });
}

/// Le etichette, da scegliere: [scelte] cambia a ogni tocco.
Widget _daScegliere(
        List<String> tutte, Set<String> scelte, StateSetter aggiorna) =>
    Wrap(spacing: 7, runSpacing: 7, children: [
      for (final t in tutte)
        Pastiglia(t,
            colore: gFFI.abModel.getCurrentAbTagColor(t),
            scelta: scelte.contains(t),
            vai: () => aggiorna(
                () => scelte.contains(t) ? scelte.remove(t) : scelte.add(t)))
    ]);

Future<void> cambiaNome(Peer p, {required bool inRubrica}) async {
  final prima = inRubrica
      ? gFFI.abModel.find(p.id)?.alias ?? ''
      : await bind.mainGetPeerOption(id: p.id, key: 'alias');
  modulo(
      titolo: translate('Change the name'),
      campi: [
        Campo(translate('Name'),
            valore: prima,
            // vuoto torna a questo
            esempio: p.hostname.isEmpty ? idIntero(p.id) : p.hostname,
            facoltativo: true)
      ],
      pulsante: translate('Save'),
      fai: (v) async {
        if (v[0] == prima) return null;
        if (inRubrica &&
            !await gFFI.abModel.changeAlias(id: p.id, alias: v[0])) {
          return (-1, translate('It did not work: try again'));
        }
        await bind.mainSetPeerAlias(id: p.id, alias: v[0]);
        // il nome locale si vede qui, e nei risultati di una ricerca
        bind.mainLoadRecentPeers();
        bind.mainLoadFavPeers();
        dici(translate('Name changed'));
        return null;
      });
}

void scriviNota(Peer p) => modulo(
    titolo: translate('Note'),
    campi: [
      Campo('',
          dire: translate('Note'),
          valore: gFFI.abModel.getPeerNote(p.id),
          esempio: translate('For example: ask for Laura before connecting'),
          facoltativo: true,
          righe: 4,
          massimo: 300)
    ],
    pulsante: translate('Save'),
    fai: (v) async {
      if (!await gFFI.abModel.changeNote(id: p.id, note: v[0])) {
        return (-1, translate('It did not work: try again'));
      }
      dici(translate('Note saved'));
      return null;
    });

void passwordCondivisa(Peer p) {
  final ab = gFFI.abModel, rubrica = ab.currentName.value;
  Future<Errore?> salva(String password, String fatto) async {
    if (!await ab.changeSharedPassword(rubrica, p.id, password)) {
      return (-1, translate('It did not work: try again'));
    }
    dici(translate(fatto));
    return null;
  }

  modulo(
      titolo: translate('Shared password'),
      spiega: translate(
          'Whoever uses this address book can see it, and connects with it.'),
      campi: [
        Campo(translate('Password'),
            segreto: true, manca: 'The password is missing')
      ],
      sinistra: p.password.isEmpty
          ? null
          : (
              translate('Remove it'),
              () async {
                final e = await salva('', 'Shared password removed');
                if (e != null) dici(e.$2, bene: false);
              }
            ),
      pulsante: translate('Save'),
      fai: (v) => salva(v[0], 'Shared password saved'));
}

/// La password fissa di questo computer; [prima] dice se ce n'è già una e se
/// quella che vale è stata messa da chi ha preparato l'installazione. Dopo averla
/// salvata si richiama [poi], dopo averla tolta [tolta].
void passwordFissa(
    {required ({bool propria, bool preimpostata}) prima,
    VoidCallback? poi,
    VoidCallback? tolta}) {
  Future<bool> salva(String p) async {
    final fatto = await bind.mainSetPermanentPasswordWithResult(password: p);
    if (fatto) {
      dici(translate(p.isEmpty ? 'Password deleted' : 'Password saved'));
    }
    return fatto;
  }

  modulo(
      titolo: translate('Permanent password'),
      spiega: [
        if (prima.propria)
          translate('There is already one: write a new one to change it.')
        else if (prima.preimpostata)
          translate('preset-password-in-use-tip'),
        translate(
            'At least 8 characters, with a number, an uppercase and a lowercase letter.')
      ].join(' '),
      campi: [
        Campo(translate('Password'),
            segreto: true,
            manca: 'The password is missing',
            massimo: bind.mainMaxEncryptLen()),
        Campo(translate('Repeat it'),
            segreto: true,
            manca: 'Repeat the password',
            massimo: bind.mainMaxEncryptLen())
      ],
      sinistra: prima.propria
          ? (
              translate('Remove it'),
              () async {
                if (await salva('')) {
                  tolta?.call();
                } else {
                  dici(translate('It did not work: try again'), bene: false);
                }
              }
            )
          : null,
      pulsante: translate('Save'),
      fai: (v) async {
        final p = v[0].trim();
        final mancano = [
          if (!MinCharactersValidationRule(8).validate(p))
            'at least 8 characters',
          if (!DigitValidationRule().validate(p)) 'a number',
          if (!UppercaseValidationRule().validate(p)) 'an uppercase letter',
          if (!LowercaseValidationRule().validate(p)) 'a lowercase letter'
        ];
        if (mancano.isNotEmpty) {
          return (
            0,
            traduci('It still needs: {}', mancano.map(translate).join(', '))
          );
        }
        if (v[1].trim() != p) {
          return (1, translate('They are not the same: write them again'));
        }
        if (!await salva(p)) {
          return (-1, translate('It did not work: try again'));
        }
        poi?.call();
        return null;
      });
}

/// Piano gratuito e minuti di oggi finiti: collegarsi a [pc] non si può.
void minutiFiniti(Peer pc) => modulo(
    arte: Arte(pc.id),
    titolo: translate('You have used all your minutes for today'),
    spiega: traduci(
        'Tomorrow you get {} more. With the Pro plan you connect whenever you want, without limits.',
        gFFI.userModel.minutiFree.value),
    grigio: 'Close',
    pulsante: translate('Upgrade to Pro'),
    fai: (_) async {
      launchUrl(Uri.parse('https://condividos.com/area.html'));
      return null;
    });

Future<void> datiRdp(String id) async {
  const chiavi = ['rdp_port', 'rdp_username', 'rdp_password'];
  final prima = [
    for (final k in chiavi) await bind.mainGetPeerOption(id: id, key: k)
  ];
  modulo(
      titolo: translate('Remote Desktop'),
      spiega: translate(
          'If you leave them empty, Windows asks for them every time.'),
      campi: [
        Campo(translate('Port'),
            valore: prima[0],
            esempio: '3389',
            facoltativo: true,
            formati: [FilteringTextInputFormatter.digitsOnly]),
        Campo(translate('Username'), valore: prima[1], facoltativo: true),
        Campo(translate('Password'),
            valore: prima[2],
            segreto: true,
            facoltativo: true,
            massimo: bind.mainMaxEncryptLen())
      ],
      pulsante: translate('Save'),
      fai: (v) async {
        if ((int.tryParse(v[0]) ?? 0) > 65535) {
          return (0, translate('The port goes up to 65535'));
        }
        for (final (i, k) in chiavi.indexed) {
          await bind.mainSetPeerOption(id: id, key: k, value: v[i]);
        }
        dici(translate('Saved'));
        return null;
      });
}

void scegliEtichette(List<Peer> pc) {
  final ab = gFFI.abModel;
  final tutte = ab.currentAbTags.toList();
  if (tutte.isEmpty) {
    etichetta(poi: () => scegliEtichette(pc));
    return;
  }
  // lette una volta sola: se poi una ricarica fallisce, l'elenco in memoria può
  // restare vuoto, e salvando si perderebbero
  final prima = {
    for (final p in pc) p.id: {...ab.getPeerTags(p.id).cast<String>()}
  };
  // con più computer si parte da quelle in comune, e le altre non si toccano
  final comuni = prima.values.reduce((a, b) => a.intersection(b));
  final scelte = {...comuni};
  modulo(
      titolo: pc.length == 1
          ? traduci('Tags of {}', nomePc(pc.first))
          : translate('Tags'),
      altro: (aggiorna, _) => [_daScegliere(tutte, scelte, aggiorna)],
      pulsante: translate('Save'),
      fai: (_) async {
        final fatto = await _salvaEtichette({
          for (final e in prima.entries)
            e.key: e.value
                .difference(comuni.difference(scelte))
                .union(scelte)
                .toList()
        });
        if (!fatto) return (-1, translate('It did not work: try again'));
        dici(translate('Tags saved'));
        return null;
      });
}

/// Una scrittura sola per i computer che restano con le stesse etichette: dopo
/// ognuna la rubrica si rilegge tutta dal server.
Future<bool> _salvaEtichette(Map<String, List> nuove) async {
  final insieme = <String, List<String>>{};
  nuove.forEach((id, t) => (insieme[jsonEncode(t)] ??= []).add(id));
  for (final e in insieme.entries) {
    if (!await gFFI.abModel.changeTagForPeers(e.value, jsonDecode(e.key))) {
      return false;
    }
  }
  return true;
}

const _tinte = [
  ('Red', Color(0xFFFF5A2A)),
  ('Pink', Color(0xFFFF9DB8)),
  ('Yellow', Color(0xFFFFBF2E)),
  ('Green', Color(0xFF00D34C)),
  ('Teal', Color(0xFF3FB6B2)),
  ('Light blue', Color(0xFF8CCBFF)),
  ('Blue', Color(0xFF3C66FF)),
  ('Purple', Color(0xFFB49BFF))
];

/// Crea un'etichetta, o cambia nome e colore a [vecchia].
void etichetta({String? vecchia, VoidCallback? poi}) {
  final ab = gFFI.abModel;
  final usati = {
    for (final t in ab.currentAbTags) ab.getCurrentAbTagColor(t).value
  };
  var colore = vecchia != null
      ? ab.getCurrentAbTagColor(vecchia)
      : _tinte.map((t) => t.$2).firstWhere((x) => !usati.contains(x.value),
          orElse: () => _tinte.first.$2);
  final tinte = [
    ..._tinte,
    // un colore scelto con la versione di prima resta fra quelli possibili
    if (!_tinte.any((t) => t.$2.value == colore.value))
      ('Current color', colore)
  ];
  modulo(
      titolo: translate(vecchia == null ? 'New tag' : 'Change the tag'),
      campi: [
        Campo(translate('Name'),
            valore: vecchia ?? '',
            esempio: traduci('For example {}', translate('Customers')),
            manca: 'The name is missing')
      ],
      altro: (aggiorna, _) => [
            SottoNome(
                translate('Color'),
                Wrap(spacing: 11, runSpacing: 11, children: [
                  for (final (nome, x) in tinte)
                    _Tinta(x,
                        dire: translate(nome),
                        scelta: x.value == colore.value,
                        vai: () => aggiorna(() => colore = x))
                ]))
          ],
      pulsante: translate(vecchia == null ? 'Create' : 'Save'),
      fai: (v) async {
        final nome = v[0];
        final altri = ab.currentAbTags
            .where((t) => t != vecchia)
            .followedBy([kUntagged, translate(kUntagged)]);
        if (altri.any((t) => t.toLowerCase() == nome.toLowerCase())) {
          return (0, translate('There is already a tag with this name'));
        }
        final fatto = vecchia == null
            ? await ab.addTags([nome])
            : nome == vecchia || await ab.renameTag(vecchia, nome);
        if (!fatto) return (-1, translate('It did not work: try again'));
        if (vecchia == null ||
            ab.getCurrentAbTagColor(nome).value != colore.value) {
          await ab.setTagColor(nome, colore);
        }
        dici(translate(vecchia == null ? 'Tag created' : 'Tag changed'));
        poi?.call();
        return null;
      });
}

class _Tinta extends StatelessWidget {
  const _Tinta(this.colore,
      {required this.dire, required this.scelta, required this.vai});
  final Color colore;
  final String dire;
  final bool scelta;
  final VoidCallback vai;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Tocco(
        vai: vai,
        dire: dire,
        aiuto: dire,
        scelto: scelta,
        raggio: 20,
        figlio: (context, _, __) => Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: scelta ? Border.all(color: c.t, width: 2) : null),
            child: Pallino(colore, lato: 24)));
  }
}

void nomiEColori() {
  final ab = gFFI.abModel;
  Future<void> elimina(String t) async {
    final colore = ab.getCurrentAbTagColor(t);
    final dentro = {
      for (final p in ab.currentAbPeers)
        if (p.tags.contains(t)) p.id: p.tags.toList()
    };
    if (!await ab.deleteTag(t)) {
      return dici(translate('It did not work: try again'), bene: false);
    }
    dici(traduci('Tag {} deleted, the computers stay', t), annulla: () async {
      await ab.addTags([t]);
      await ab.setTagColor(t, colore);
      await _salvaEtichette(dentro);
    });
  }

  modulo(
      titolo: translate('Names and colors'),
      grigio: 'Close',
      altro: (_, chiudi) => [
            Obx(() => Gruppo([
                  for (final t in ab.currentAbTags)
                    Row(children: [
                      Pallino(ab.getCurrentAbTagColor(t), lato: 14),
                      const SizedBox(width: 14),
                      Expanded(child: _Doppio(t)),
                      PulsanteIcona('matita',
                          grande: 18, dire: traduci('Change {}', t), vai: () {
                        chiudi();
                        etichetta(vecchia: t, poi: nomiEColori);
                      }),
                      PulsanteIcona('x',
                          grande: 17,
                          dire: traduci('Delete {}', t),
                          vai: () => elimina(t))
                    ])
                ]))
          ]);
}
