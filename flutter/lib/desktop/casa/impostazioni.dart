import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show SettingsTabKey;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';

import 'finestrelle_impostazioni.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: le impostazioni. Qui ci sono i pezzi con cui sono fatte e la
// finestra che li mostra (pagine a sinistra, ricerca, blocco); le pagine con
// le voci stanno in pagine_*.dart.

/// Una riga: cos'è a sinistra, il suo comando a destra. I testi sono già
/// tradotti.
class Imp {
  const Imp(this.titolo,
      {this.sotto = '',
      this.firma = '',
      this.parole = '',
      this.comandi,
      this.serve = 0,
      this.vai,
      this.valore = ''})
      : pezzo = null,
        libera = false;

  /// Una riga diversa dalle altre; [titolo] serve solo a trovarla cercando.
  const Imp.pezzo(
      this.titolo, Widget Function(BuildContext context, bool ferma) this.pezzo,
      {this.parole = ''})
      : sotto = '',
        firma = '',
        comandi = null,
        serve = 0,
        vai = null,
        valore = '',
        libera = false;

  /// La stessa riga, che si cambia anche se la sua sezione è bloccata: nella
  /// versione di prima stava in una pagina senza lucchetto.
  Imp.libera(Imp r)
      : titolo = r.titolo,
        sotto = r.sotto,
        firma = r.firma,
        parole = r.parole,
        comandi = r.comandi,
        serve = r.serve,
        vai = r.vai,
        valore = r.valore,
        pezzo = r.pezzo,
        libera = true;

  /// Cos'è, in due parole, e una spiegazione solo se serve.
  final String titolo, sotto;

  /// Un codice da leggere e confrontare, sotto la spiegazione.
  final String firma;

  /// Altre parole con cui si può cercare.
  final String parole;

  /// I comandi a destra. Con la riga ferma si vedono ma non si usano.
  final List<Widget> Function(bool ferma)? comandi;

  /// Quanto è largo il comando: se non ci sta accanto al testo va sotto, a
  /// tutta larghezza. Zero: sta sempre accanto.
  final double serve;

  /// Tutta la riga si preme e apre altro; a destra il [valore] di adesso.
  final VoidCallback? vai;
  final String valore;
  final Widget Function(BuildContext context, bool ferma)? pezzo;
  final bool libera;
}

/// Righe con un titolo sopra.
class SezioneImp {
  const SezioneImp(this.titolo, this.righe, {this.protetta = false});
  final String titolo;
  final List<Imp> righe;

  /// Con l'app installata si cambia solo dopo aver sbloccato, a parte le righe
  /// libere.
  final bool protetta;
}

/// Una pagina. Vive quanto la finestra delle impostazioni, anche se non è
/// quella aperta: la ricerca guarda in tutte. [sezioni] si richiama a ogni
/// cambiamento, quindi legge i valori di adesso; quelli che arrivano dopo li
/// tiene la pagina, e si leggono in [carica].
abstract class PaginaImp extends ChangeNotifier {
  PaginaImp(this._nome, this.icona, {String sotto = '', this.per = const {}})
      : _sotto = sotto;
  final String icona, _nome, _sotto;

  /// Tradotti ogni volta che si leggono: la lingua si cambia proprio da qui.
  String get nome => translate(_nome);
  String get sotto => translate(_sotto);

  /// Le pagine di prima che ora stanno qui (DesktopSettingPage.switch2page).
  final Set<SettingsTabKey> per;

  List<SezioneImp> sezioni(BuildContext context);
  Future<void> carica() async {}

  bool _finita = false;

  /// Qualcosa è cambiato: si ridisegna.
  void aggiorna() {
    if (!_finita) notifyListeners();
  }

  @override
  void dispose() {
    _finita = true;
    super.dispose();
  }

  // --- righe

  /// Acceso o spento. [cambia] null: si vede ma non si può cambiare. [accanto]
  /// sono altri comandi prima dell'interruttore.
  Imp interruttore(String titolo, bool acceso,
          {String sotto = '',
          String parole = '',
          required Future<void> Function(bool)? cambia,
          List<Widget> Function(bool ferma)? accanto}) =>
      Imp(titolo,
          sotto: sotto,
          parole: parole,
          comandi: (ferma) => [
                ...?accanto?.call(ferma),
                Interruttore(acceso,
                    dire: titolo,
                    vai: ferma || cambia == null
                        ? null
                        : () async {
                            await cambia(!acceso);
                            aggiorna();
                          })
              ]);

  /// Un'opzione dell'app: [chiave] è una kOption… Con [alContrario] a schermo
  /// c'è l'opposto di quello che è salvato (così le voci sono tutte al
  /// positivo). Dopo averla scritta si richiama [poi].
  Imp opzione(String titolo, String chiave,
      {Dove dove = Dove.computer,
      String sotto = '',
      String parole = '',
      bool alContrario = false,
      bool puoi = true,
      Future<void> Function(bool)? poi,
      List<Widget> Function(bool ferma)? accanto}) {
    final acceso = dove.leggi(chiave) != alContrario;
    return interruttore(titolo, acceso,
        sotto: sotto,
        parole: parole,
        accanto: accanto,
        cambia: !puoi || isOptionFixed(chiave)
            ? null
            : (v) async {
                await dove.scrivi(chiave, v != alContrario);
                await poi?.call(v);
              });
  }

  /// Una scelta fra poche, tutte in vista.
  Imp scelta<T>(String titolo, List<(T, String)> voci, T? scelto,
          {String sotto = '',
          String parole = '',
          required Future<void> Function(T)? cambia}) =>
      Imp(titolo,
          sotto: sotto,
          parole: '$parole ${voci.map((v) => v.$2).join(' ')}',
          serve: Segmenti.serve(voci.map((v) => v.$2)),
          comandi: (ferma) => [
                Segmenti<T>(voci,
                    dire: titolo,
                    scelto: scelto,
                    intero: true,
                    vai: ferma || cambia == null
                        ? null
                        : (v) async {
                            await cambia(v);
                            aggiorna();
                          })
              ]);

  /// Una scelta fra tante.
  Imp tendina<T>(String titolo, List<(T, String)> voci, T? scelto,
      {String sotto = '',
      String parole = '',
      String altrimenti = '',
      required Future<void> Function(T)? cambia}) {
    Tendina<T> fatta(bool ferma) => Tendina(voci,
        dire: titolo,
        scelto: scelto,
        altrimenti: altrimenti,
        vai: ferma || cambia == null
            ? null
            : (v) async {
                await cambia(v);
                aggiorna();
              });
    return Imp(titolo,
        sotto: sotto,
        parole: '$parole ${voci.map((v) => v.$2).join(' ')}',
        serve: fatta(true).serve,
        comandi: (ferma) => [Flexible(child: fatta(ferma))]);
  }

  /// Un pulsante, o due.
  Imp pulsante(String titolo, String testo,
          {String sotto = '',
          String firma = '',
          String parole = '',
          required VoidCallback? vai,
          (String, VoidCallback)? altro}) =>
      Imp(titolo,
          sotto: sotto,
          firma: firma,
          parole: parole,
          comandi: (ferma) => [
                if (altro != null)
                  piccolo(altro.$1, ferma ? null : altro.$2, tono: Tono.testo),
                piccolo(testo, ferma ? null : vai, dire: '$testo, $titolo')
              ]);

  /// Un numero da scrivere.
  Imp cifra(String titolo, String valore,
          {String sotto = '',
          String parole = '',
          String unita = '',
          String esempio = '',
          List<TextInputFormatter>? formati,
          required Future<void> Function(String)? scrivi}) =>
      Imp(titolo,
          sotto: sotto,
          parole: parole,
          comandi: (ferma) => [
                Cifra(valore,
                    dire: titolo,
                    unita: unita,
                    esempio: esempio,
                    formati:
                        formati ?? [FilteringTextInputFormatter.digitsOnly],
                    scrivi: ferma || scrivi == null
                        ? null
                        : (v) async {
                            await scrivi(v);
                            aggiorna();
                          })
              ]);

  /// Un valore da scorrere.
  Imp cursore(String titolo, double valore,
          {String sotto = '',
          String parole = '',
          required double da,
          required double a,
          double passo = 1,
          required String Function(double) scritto,
          required void Function(double)? cambia,
          void Function(double)? fine}) =>
      Imp(titolo,
          sotto: sotto,
          parole: parole,
          serve: 300,
          comandi: (ferma) => [
                Expanded(
                    child: Cursore(
                        dire: titolo,
                        valore: valore,
                        da: da,
                        a: a,
                        passo: passo,
                        scritto: scritto,
                        vai: ferma || cambia == null
                            ? null
                            : (v) {
                                cambia(v);
                                aggiorna();
                              },
                        fine: fine))
              ]);

  static Widget piccolo(String testo, VoidCallback? vai,
          {Tono tono = Tono.pannello, String? dire}) =>
      Pulsante(testo, alto: 36, tono: tono, dire: dire, vai: vai);
}

/// Dove sta un'opzione: del computer (vale anche per chi si collega), dell'app
/// di chi la usa, o di partenza per i collegamenti nuovi.
enum Dove {
  computer,
  app,
  collegamenti;

  bool leggi(String chiave) => switch (this) {
        computer => mainGetBoolOptionSync(chiave),
        app => mainGetLocalBoolOptionSync(chiave),
        collegamenti => bind.mainGetUserDefaultOption(key: chiave) == 'Y'
      };

  Future<void> scrivi(String chiave, bool v) => switch (this) {
        computer => mainSetBoolOption(chiave, v),
        app => mainSetLocalBoolOption(chiave, v),
        collegamenti =>
          bind.mainSetUserDefaultOption(key: chiave, value: v ? 'Y' : 'N')
      };
}

/// Cosa si cerca: lo scrive la barra in alto, lo legge la finestra sotto.
final cercaImpostazione = TextEditingController();

/// La pagina chiesta da fuori, a finestra già aperta.
final paginaChiesta = ValueNotifier<SettingsTabKey?>(null);

/// La finestra: pagine a sinistra (in un menu quando è stretta), voci a destra.
class Impostazioni extends StatefulWidget {
  const Impostazioni(this.pagine, {Key? key, required this.prima})
      : super(key: key);

  /// Create una volta sola: qui si chiudono quando la finestra finisce.
  final List<PaginaImp> Function() pagine;
  final SettingsTabKey prima;

  @override
  State<Impostazioni> createState() => _ImpostazioniState();
}

class _ImpostazioniState extends State<Impostazioni>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  late final _pagine = widget.pagine();
  final _scorre = ScrollController();
  late PaginaImp _aperta;

  /// Con l'app installata certe voci chiedono la password; una volta sola.
  bool _bloccate = bind.mainIsInstalled();

  // chi controlla da lontano questo computer non può cambiarle (come prima)
  final _fermo = false.obs, _puoFermare = false.obs;
  Timer? _guarda;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _aperta = _pagina(widget.prima);
    for (final p in _pagine) {
      p
        ..addListener(_rifai)
        ..carica();
    }
    cercaImpostazione.addListener(_cercato);
    paginaChiesta
      ..value = null // era per questa apertura: c'è già [prima]
      ..addListener(_chiesta);
    WidgetsBinding.instance.addObserver(this);
    _guarda = periodic_immediate(const Duration(seconds: 1), () async {
      final si = await canBeBlocked();
      if (mounted) _puoFermare.value = si;
    });
  }

  @override
  void dispose() {
    _guarda?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    paginaChiesta.removeListener(_chiesta);
    cercaImpostazione.removeListener(_cercato);
    // il campo nella barra sta andando via in questo stesso giro
    WidgetsBinding.instance
        .addPostFrameCallback((_) => cercaImpostazione.clear());
    for (final p in _pagine) {
      p.dispose();
    }
    _scorre.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    shouldBeBlocked(_fermo, canBeBlocked);
    // possono essere cambiate da fuori: permessi del Mac, stampante, rete
    for (final p in _pagine) {
      p.carica();
    }
  }

  void _rifai() {
    if (mounted) setState(() {});
  }

  String _cercatoPrima = '';
  void _cercato() {
    if (cercaImpostazione.text == _cercatoPrima) return;
    _cercatoPrima = cercaImpostazione.text;
    if (_scorre.hasClients) _scorre.jumpTo(0);
    _rifai();
  }

  PaginaImp _pagina(SettingsTabKey k) =>
      _pagine.firstWhere((p) => p.per.contains(k), orElse: () => _pagine.first);

  void _chiesta() {
    final k = paginaChiesta.value;
    if (k == null) return;
    _apri(_pagina(k));
    paginaChiesta.value = null;
  }

  void _apri(PaginaImp p) {
    cercaImpostazione.clear();
    if (_scorre.hasClients) _scorre.jumpTo(0);
    setState(() => _aperta = p);
  }

  Future<void> _sblocca() async {
    void fatto() {
      if (!mounted) return;
      setState(() => _bloccate = false);
      dici(translate('Settings unlocked'));
    }

    final pin = bind.mainGetUnlockPin();
    if (pin.isNotEmpty && !isUnlockPinDisabled()) return scriviPin(pin, fatto);
    if (await callMainCheckSuperUserPermission()) fatto();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = Colori.di(context);
    return Obx(() {
      final altri = _puoFermare.value && stateGlobal.videoConnCount.value > 0;
      return ColoredBox(
          color: c.bg,
          child: buildRemoteBlock(
              block: _fermo,
              mask: false,
              use: canBeBlocked,
              child: LayoutBuilder(builder: (context, spazio) {
                final w = spazio.maxWidth;
                if (w < 760) return _voci(c, w, altri, stretta: true);
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                          // in tedesco due nomi andrebbero a capo. Su Windows
                          // la finestra di partenza, larga 1000, ne ha 984 utili
                          width: w < 860 ? 220 : (w < 980 ? 244 : 276),
                          child: _indice(c)),
                      Expanded(child: _voci(c, w, altri))
                    ]);
              })));
    });
  }

  Widget _indice(Colori c) {
    final cerca = cercaImpostazione.text.trim().isNotEmpty;
    return FocusTraversalGroup(
        child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 10, 20),
            children: [
          for (final p in _pagine)
            Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Tocco(
                    vai: () => _apri(p),
                    scelto: !cerca && p == _aperta,
                    raggio: 13,
                    preme: false,
                    figlio: (context, sopra, _) {
                      final si = !cerca && p == _aperta;
                      final colore = si || sopra ? c.t : c.t2;
                      return AnimatedContainer(
                          duration: durata(context, 150),
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          decoration: BoxDecoration(
                              color: si ? c.p3 : c.p3.withOpacity(0),
                              borderRadius: BorderRadius.circular(13)),
                          child: Row(children: [
                            Icona(p.icona, lato: 21, colore: colore),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Text(p.nome,
                                    style: inter(14.5,
                                        peso: w600,
                                        alto: 1.25,
                                        colore: colore)))
                          ]));
                    }))
        ]));
  }

  Widget _voci(Colori c, double w, bool altri, {bool stretta = false}) {
    final cerca = senzaAccenti(cercaImpostazione.text.trim());
    final lati = w < 860 ? 16.0 : 32.0;
    final parti = <Widget>[];
    var daSbloccare = false;
    void sezione(SezioneImp s, {double sopra = 26}) {
      final chiusa = _bloccate && s.protetta && s.righe.any((r) => !r.libera);
      final libere = s.righe.where((r) => r.libera).toList();
      if (chiusa && !altri && libere.isNotEmpty) {
        // sotto il lucchetto solo quello che è bloccato: le voci libere hanno un
        // riquadro loro, senza titolo, in cima alla pagina o appena sotto
        final inCima = parti.isEmpty;
        if (inCima) sezione(SezioneImp('', libere));
        sezione(SezioneImp(s.titolo, s.righe.where((r) => !r.libera).toList(),
            protetta: true));
        if (!inCima) sezione(SezioneImp('', libere), sopra: 10);
        return;
      }
      daSbloccare |= chiusa;
      parti.add(Padding(
          padding: EdgeInsets.only(top: sopra),
          child: RiquadroImp(s,
              ferma: altri || chiusa,
              lucchetto: chiusa && !altri,
              sblocca: altri ? null : _sblocca)));
    }

    if (cerca.isEmpty) {
      for (final s in _aperta.sezioni(context)) {
        if (s.righe.isNotEmpty) sezione(s);
      }
    } else {
      for (final p in _pagine) {
        final libere = <Imp>[], protette = <Imp>[];
        for (final s in p.sezioni(context)) {
          for (final r in s.righe) {
            if (senzaAccenti('${r.titolo} ${r.sotto} ${r.parole} ${s.titolo}')
                .contains(cerca)) {
              (s.protetta && _bloccate && !r.libera ? protette : libere).add(r);
            }
          }
        }
        // anche qui le libere stanno sotto, col nome della pagina scritto una volta
        final sole = protette.isEmpty;
        if (!sole) sezione(SezioneImp(p.nome, protette, protetta: true));
        if (libere.isNotEmpty) {
          sezione(SezioneImp(sole ? p.nome : '', libere),
              sopra: sole ? 26 : 10);
        }
      }
    }
    final titolo = cerca.isEmpty ? _aperta.nome : translate('Results');
    final sotto = cerca.isEmpty ? _aperta.sotto : '';
    return SingleChildScrollView(
        controller: _scorre,
        padding: EdgeInsets.fromLTRB(lati, stretta ? 4 : 8, lati, 48),
        child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (stretta)
                        Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 14),
                            child: _menu(cerca.isEmpty)),
                      Semantics(
                          header: true,
                          child: Text(titolo,
                              style: bricolage(32, alto: 1.1, colore: c.t))),
                      if (sotto.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(sotto, style: inter(14, colore: c.t2))),
                      if (altri)
                        _avviso(
                            c,
                            translate('Someone is connected to this computer.'),
                            translate(
                                'For safety these settings cannot be changed now.'))
                      else if (daSbloccare)
                        _avviso(
                            c,
                            translate('These settings are locked.'),
                            bind.mainGetUnlockPin().isNotEmpty &&
                                    !isUnlockPinDisabled()
                                ? translate('To change them you need your PIN.')
                                // Windows a un amministratore chiede solo un sì
                                : isWindows
                                    ? ''
                                    : translate(
                                        'To change them you need the administrator password.'),
                            sblocca: true),
                      ...parti,
                      if (cerca.isNotEmpty && parti.isEmpty)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 60),
                            child: Column(children: [
                              Text(translate('No setting found'),
                                  textAlign: TextAlign.center,
                                  style: bricolage(22, alto: 1.3, colore: c.t)),
                              const SizedBox(height: 6),
                              Text(
                                  translate(
                                      'Try a shorter word, for example “audio”.'),
                                  textAlign: TextAlign.center,
                                  style: inter(14, colore: c.t2))
                            ]))
                    ]))));
  }

  Widget _avviso(Colori c, String testo, String sotto,
          {bool sblocca = false}) =>
      Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Striscia(
              icona: 'lucchetto',
              testo: testo,
              sotto: sotto,
              fondo: c.p1,
              pulsante: sblocca ? translate('Unlock') : '',
              vai: _sblocca));

  Widget _menu(bool pagina) => Builder(
      builder: (context) =>
          Pulsante(pagina ? _aperta.nome : translate('All settings'),
              dopo: 'giu',
              largo: double.infinity,
              separati: true,
              vai: () => apriMenu(
                  context,
                  rettangolo(context),
                  largo: rettangolo(context).width,
                  () => [
                        for (final p in _pagine)
                          Voce(p.nome,
                              icona: p.icona,
                              fineIcona: pagina && p == _aperta ? 'ok' : null,
                              vai: () => _apri(p))
                      ])));
}

/// Senza maiuscole, accenti e apostrofi, per cercare.
String senzaAccenti(String t) => t
    .toLowerCase()
    .replaceAll(RegExp("[\u0300-\u036f'’ʼ]"), '')
    .split('')
    .map((c) => _semplici[c] ?? c)
    .join();

/// Le lettere che usano le lingue dell'app: la prima è quella semplice.
final _semplici = {
  for (final g in const [
    'aàáâãäåāăąạảấầẩẫậắằẳẵặ',
    'cçćĉč',
    'dďđ',
    'eèéêëēėęěəẻẽếềểễệ',
    'gĝğģ',
    'hĥ',
    'iìíîïĩīįıỉị',
    'jĵ',
    'kķ',
    'lĺļľł',
    'nñńņň',
    'oòóôõöøőơọỏốồổỗộớờởỡợ',
    'rř',
    'sśŝşšș',
    'tťțţ',
    'uùúûüũūŭůűųưụủứừửữự',
    'yýỳỷỹỵ',
    'zźżž',
    'её',
    'αά',
    'εέ',
    'ηή',
    'ιίϊΐ',
    'οό',
    'σς',
    'υύϋΰ',
    'ωώ',
    'اأإآ'
  ])
    for (final c in g.split('').skip(1)) c: g[0]
};

/// Una sezione, con il lucchetto se va sbloccata: allora un clic su una riga
/// chiede di farlo.
class RiquadroImp extends StatelessWidget {
  const RiquadroImp(this.sezione,
      {Key? key, this.ferma = false, this.lucchetto = false, this.sblocca})
      : super(key: key);
  final SezioneImp sezione;
  final bool ferma, lucchetto;
  final VoidCallback? sblocca;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final visti = <String>{};
    final corpo = Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        decoration:
            BoxDecoration(color: c.p1, borderRadius: BorderRadius.circular(20)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, r) in sezione.righe.indexed)
            DecoratedBox(
                // i comandi restano della loro voce: se ne compare una sopra, o
                // si cambia pagina, un interruttore non parte da com'era un
                // altro. In qualche lingua due voci possono chiamarsi uguale
                key: visti.add(r.titolo) ? ValueKey(r.titolo) : null,
                decoration: BoxDecoration(
                    border:
                        i == 0 ? null : Border(top: BorderSide(color: c.ln))),
                child: _riga(context, r))
        ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (sezione.titolo.isNotEmpty)
        Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Row(children: [
              Flexible(
                  child: Semantics(
                      header: true,
                      child: Text(sezione.titolo,
                          style: inter(14, peso: w600, colore: c.t2)))),
              if (lucchetto) ...[
                const SizedBox(width: 7),
                Icona('lucchetto', lato: 14, colore: c.t2)
              ]
            ])),
      corpo
    ]);
  }

  Widget _riga(BuildContext context, Imp r) {
    final riga = r.pezzo?.call(context, ferma) ?? _Riga(r, ferma);
    return ferma && sblocca != null
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: sblocca,
            excludeFromSemantics: true,
            child: AbsorbPointer(child: riga))
        : riga;
  }
}

class _Riga extends StatelessWidget {
  const _Riga(this.r, this.ferma);
  final Imp r;
  final bool ferma;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final testi = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.titolo, style: inter(14.5, peso: w600, colore: c.t)),
          if (r.sotto.isNotEmpty) Text(r.sotto, style: inter(13, colore: c.t2)),
          if (r.firma.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SelectableText(r.firma,
                    textDirection: TextDirection.ltr,
                    style: MyTheme.mono.copyWith(
                        fontSize: 13,
                        fontWeight: w600,
                        height: 1.4,
                        wordSpacing: 2,
                        color: c.t)))
        ]);
    Widget riga(Widget figlio) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10), child: figlio));
    if (r.vai != null) {
      return Tocco(
          vai: ferma ? null : r.vai,
          raggio: 12,
          dentro: true,
          // attorno alla riga, non sopra la prima lettera
          margine: const EdgeInsetsDirectional.only(start: -11, end: -11),
          preme: false,
          figlio: (context, sopra, _) => riga(Row(children: [
                Expanded(flex: 3, child: testi),
                const SizedBox(width: 18),
                if (r.valore.isNotEmpty)
                  Expanded(
                      flex: 2,
                      child: fermo(
                          ferma,
                          Text(r.valore,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: inter(14, colore: sopra ? c.t : c.t2)))),
                const SizedBox(width: 6),
                Opacity(
                    opacity: ferma ? .5 : 1,
                    child: Icona('dx', lato: 18, colore: sopra ? c.t : c.t2))
              ])));
    }
    final comandi = r.comandi?.call(ferma) ?? const <Widget>[];
    final tutti = [
      for (final (i, x) in comandi.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        x
      ]
    ];
    if (r.serve == 0) {
      return riga(Row(children: [
        Expanded(flex: 3, child: testi),
        const SizedBox(width: 18),
        // i comandi corti stanno interi; una tendina lunga si accorcia
        if (comandi.any((x) => x is Flexible))
          Expanded(
              flex: 2,
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.end, children: tutti))
        else
          ...tutti
      ]));
    }
    return riga(LayoutBuilder(builder: (context, spazio) {
      final testo = r.sotto.isEmpty ? 110.0 : 170.0;
      final accanto = testo + 18 + r.serve <= spazio.maxWidth;
      if (accanto) {
        return Row(children: [
          Expanded(child: testi),
          const SizedBox(width: 18),
          SizedBox(
              width: r.serve,
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: _stirati(tutti)))
        ]);
      }
      return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            testi,
            const SizedBox(height: 8),
            Row(children: _stirati(tutti))
          ]);
    }));
  }

  /// Quelli che misurano da sé lo spazio devono sapere quanto ne hanno.
  static List<Widget> _stirati(List<Widget> l) => [
        for (final x in l)
          x is Flexible || x is SizedBox ? x : Expanded(child: x)
      ];
}
