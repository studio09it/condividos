import 'dart:convert';
import 'dart:math';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/main.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:get/get.dart';
import 'package:window_size/window_size.dart' as window_size;

import 'barra.dart';
import 'computer.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: le schede delle finestre dei collegamenti (sessione, file,
// telecamera, terminale, tunnel), al posto della barra del titolo.

/// Come si chiama [id]: come nell'elenco dei computer. Se non ci si è mai
/// collegati lo dice [ffi], quando arriva; prima c'è l'ID. In un Obx si
/// aggiorna da sé.
String nomeScheda(String id, [FFI? ffi]) {
  final suo = bind.mainGetPeerOptionSync(id: id, key: 'alias');
  if (suo.isNotEmpty) return suo;
  final tag = ConnectionTypeState.tag(id);
  if (Get.isRegistered<ConnectionType>(tag: tag)) {
    // cambia quando il collegamento c'è: da lì in poi [ffi] esiste
    ConnectionTypeState.find(id).secure.value;
  }
  final pi = ffi?.ffiModel.pi;
  if (pi != null && pi.isSet.value && pi.hostname.isNotEmpty) {
    return pi.hostname;
  }
  try {
    final nome = jsonDecode(bind.mainGetPeerSync(id: id))['info']['hostname'];
    if (nome is String && nome.isNotEmpty) return nome;
  } catch (_) {
    // mai visto prima
  }
  return idIntero(id);
}

/// Il collegamento registrato con [tag], se è già partito.
FFI? collegamento(String tag) =>
    Get.isRegistered<FFI>(tag: tag) ? Get.find<FFI>(tag: tag) : null;

/// Quanti messaggi da leggere da [id]. Nullo se il suo collegamento non c'è più:
/// la scheda può ridisegnarsi ancora una volta.
RxInt? messaggiDi(String id) =>
    Get.isRegistered<RxInt>(tag: UnreadChatCountState.tag(id))
        ? UnreadChatCountState.find(id)
        : null;

/// Lo scudo legge com'è protetto [id] da qui. Sessione e telecamera lo fanno da
/// sé; le finestre di file, terminale e tunnel lo dicono aprendo e chiudendo
/// una scheda.
void apreProtezione(String id) {
  ConnectionTypeState.init(id);
  if (!Get.isRegistered<RxString>(tag: FingerprintState.tag(id))) {
    FingerprintState.init(id);
  }
}

void chiudeProtezione(String id) {
  ConnectionTypeState.delete(id);
  FingerprintState.delete(id);
}

/// L'icona di [Scudo], com'è adesso.
String iconaProtezione(String id) {
  if (!Get.isRegistered<ConnectionType>(tag: ConnectionTypeState.tag(id))) {
    return 'pc';
  }
  final tipo = ConnectionTypeState.find(id);
  if (!tipo.isValid()) return 'pc';
  return tipo.secure.value == ConnectionType.strSecure ? 'scudo' : 'avviso';
}

/// L'impronta di [id] com'è scritta; vuota se non c'è ancora.
String improntaDi(String id) =>
    Get.isRegistered<RxString>(tag: FingerprintState.tag(id))
        ? FingerprintState.find(id).value
        : '';

/// Le schede che si vedono quando non ci stanno tutte: le prime, e sempre
/// quella aperta.
List<TabInfo> inVista(List<TabInfo> tutte, int aperta, int quante) {
  if (tutte.length <= quante) return tutte;
  final viste = tutte.take(quante).toList();
  if (aperta >= quante && aperta < tutte.length) viste.last = tutte[aperta];
  return viste;
}

class Schede extends StatefulWidget {
  const Schede(this.schede,
      {Key? key,
      required this.chiudi,
      this.pc,
      this.nome,
      this.messaggi,
      this.ffi,
      this.voci,
      this.nuova,
      this.avviso})
      : super(key: key);
  final DesktopTabController schede;

  /// Prima di chiudere la finestra: falso se si ci ripensa.
  final Future<bool> Function() chiudi;

  /// L'ID del computer di una scheda, se la chiave della scheda non è quello, e
  /// il nome da scrivere, se non basta quello del computer.
  final String Function(String chiave)? pc, nome;

  /// Quanti messaggi da leggere.
  final RxInt? Function(String chiave)? messaggi;

  /// Il collegamento di una scheda, se è già partito: la prima volta che ci si
  /// collega a un computer il suo nome arriva da lì.
  final FFI? Function(String chiave)? ffi;

  /// Le voci del tasto destro; nessuna voce, nessun menu.
  final List<Voce> Function(String chiave)? voci;

  /// Cosa fa il «+»: di solito riporta alla finestra principale.
  final (String, VoidCallback)? nuova;

  /// Come si libera il mouse, quando è chiuso nella finestra. Va in fondo; se
  /// non c'è posto sta al posto delle schede, che intanto non si possono
  /// premere.
  final String Function()? avviso;

  static const alta = kDesktopRemoteTabBarHeight;

  /// Da questa larghezza [avviso] sta accanto alle schede.
  static const perAvviso = 800.0;

  @override
  State<Schede> createState() => _SchedeState();
}

class _SchedeState extends State<Schede> with MultiWindowListener {
  Worker? _cambia;
  String? _davanti;

  /// A schermo intero il Mac toglie i semafori.
  bool _intero = false;

  String? get _aperta {
    final stato = widget.schede.state.value;
    return stato.selected < stato.tabs.length
        ? stato.selectedTabInfo.key
        : null;
  }

  @override
  void initState() {
    super.initState();
    // un menu ancora aperto è di chi stava davanti: quello che si sceglie
    // andrebbe a quel computer, non a quello che adesso si vede
    _davanti = _aperta;
    _cambia = ever(widget.schede.state, (_) {
      final prima = _davanti;
      _davanti = _aperta;
      if (prima == _davanti) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context, rootNavigator: true)
            .popUntil((r) => r is PageRoute);
      });
    });
    if (isMacOS) {
      RdPlatformChannel.instance.centerTrafficLights();
      DesktopMultiWindow.addListener(this);
    }
    // su Windows le finestre secondarie non hanno questo pezzo
    if (!isWindows) window_size.setWindowMinSize(const Size(440, 520));
    // finestrelle e messaggi vanno sulla scheda aperta
    gestore = () {
      final stato = widget.schede.state.value;
      final ffi = stato.selected < stato.tabs.length
          ? widget.ffi?.call(stato.tabs[stato.selected].key)
          : null;
      return (ffi ?? gFFI).dialogManager;
    };
  }

  @override
  void dispose() {
    if (isMacOS) DesktopMultiWindow.removeListener(this);
    _cambia?.dispose();
    super.dispose();
  }

  // sul Mac una finestra secondaria può non sapere di essere tornata davanti, e
  // fino a un clic la tastiera non sarebbe di nessuno (flutter/flutter#155977)
  @override
  void onWindowFocus() => ServicesBinding.instance.channelBuffers.push(
      SystemChannels.lifecycle.name,
      SystemChannels.lifecycle.codec
          .encodeMessage('${AppLifecycleState.resumed}'),
      (_) {});

  @override
  void onWindowEnterFullScreen() => _aSchermoIntero(true);

  @override
  void onWindowLeaveFullScreen() => _aSchermoIntero(false);

  void _aSchermoIntero(bool si) {
    setState(() => _intero = si);
    // il filo attorno alla finestra, che lì contornerebbe lo schermo
    stateGlobal.windowBorderWidth.value = si ? 0 : kWindowBorderWidth;
  }

  String _pc(String chiave) => widget.pc?.call(chiave) ?? chiave;
  String _nome(String chiave) =>
      widget.nome?.call(chiave) ??
      nomeScheda(_pc(chiave), widget.ffi?.call(chiave));

  void _vai(TabInfo t) {
    widget.schede.jumpToByKey(t.key);
    t.onTap?.call();
  }

  Future<void> _chiudi() async {
    if (!await widget.chiudi()) return;
    // a clic finito, come nella barra di prima
    Future.delayed(
        Duration.zero, () => WindowController.fromWindowId(kWindowId!).close());
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final stato = widget.schede.state.value;
        final tutte = List.of(stato.tabs), aperta = stato.selected;
        if (aperta < tutte.length) {
          // il nome del computer può arrivare dopo la finestra
          final chiave = tutte[aperta].key;
          final nome = nomeScheda(_pc(chiave), widget.ffi?.call(chiave));
          WindowController.fromWindowId(kWindowId!)
              .setTitle('$nome - ${getWindowName()}');
        }
        if (stateGlobal.showTabBar.isFalse) return const SizedBox.shrink();
        final avviso = widget.avviso?.call() ?? '';
        final c = Colori.di(context);
        return SizedBox(
            height: Schede.alta,
            child: ColoredBox(
                color: c.p1,
                child: LayoutBuilder(builder: (context, spazio) {
                  final w = spazio.maxWidth, stretta = w < 560;
                  final comandi = Comandi.servono;
                  final conAvviso = avviso.isNotEmpty && w >= Schede.perAvviso;
                  final soloAvviso = avviso.isNotEmpty && !conAvviso;
                  final sinistra = isMacOS && !_intero ? 88.0 : 10.0;
                  final resto = sinistra +
                      (comandi ? (stretta ? 126 : 144) : 10) +
                      (conAvviso ? larghezza(avviso, inter(13)) + 24 : 0) +
                      40;
                  var quante = max(1, (w - resto) ~/ 214);
                  if (tutte.length > quante) {
                    quante = max(1, (w - resto - 52) ~/ 214);
                  }
                  final viste = inVista(tutte, aperta, quante);
                  final altre = tutte.where((t) => !viste.contains(t)).toList();
                  return Stack(children: [
                    const Positioned.fill(child: Presa(principale: false)),
                    Padding(
                        // i semafori stanno a sinistra anche nelle lingue da
                        // destra
                        padding: EdgeInsets.only(
                            left: sinistra, right: comandi ? 0 : 10),
                        child: Row(children: [
                          if (soloAvviso)
                            Expanded(
                                child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: FittedBox(
                                        child: Text(avviso,
                                            style: inter(13, colore: c.t2)))))
                          else
                            Expanded(
                                child: Row(children: [
                              for (final t in viste)
                                Flexible(
                                    child: _Scheda(
                                        key: ValueKey(t.key),
                                        di: this,
                                        scheda: t)),
                              if (altre.isNotEmpty)
                                Padding(
                                    padding: _Scheda.margine,
                                    child: _altre(altre)),
                              Padding(
                                  padding:
                                      const EdgeInsets.only(top: _Scheda.aria),
                                  child: PulsanteIcona('piu',
                                      lato: 32,
                                      grande: 19,
                                      dire: widget.nuova?.$1 ??
                                          translate(
                                              'Connect to another computer'),
                                      vai: widget.nuova?.$2 ??
                                          () => rustDeskWinManager.call(
                                              WindowType.Main,
                                              kWindowMainWindowOnTop,
                                              '')))
                            ])),
                          if (conAvviso)
                            IgnorePointer(
                                child: Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                        start: 16, end: 8),
                                    child: Text(avviso,
                                        style: inter(13, colore: c.t2)))),
                          if (comandi)
                            Comandi(
                                principale: false,
                                stretti: stretta,
                                alti: Schede.alta,
                                chiudi: _chiudi)
                        ]))
                  ]);
                })));
      });

  Widget _altre(List<TabInfo> altre) => Builder(
      builder: (context) => Pulsante('+${altre.length}',
          alto: 28,
          raggio: 9,
          lati: const EdgeInsets.symmetric(horizontal: 10),
          spazio: 0,
          // un messaggio per una di queste si deve vedere anche da chiuse
          coda: widget.messaggi == null
              ? null
              : Obx(() {
                  final n = altre.fold(
                      0, (n, t) => n + (widget.messaggi!(t.key)?.value ?? 0));
                  return n == 0
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: Conta('$n'));
                }),
          dire: translate('Other open connections'),
          aiuto: translate('Other open connections'),
          vai: () => apriMenu(
              context,
              rettangolo(context),
              () => [
                    for (final t in altre)
                      Voce(_nome(t.key),
                          icona: iconaProtezione(_pc(t.key)),
                          coda: _messaggi(t.key),
                          vai: () => _vai(t))
                  ])));

  Widget? _messaggi(String chiave) {
    final n = widget.messaggi?.call(chiave)?.value ?? 0;
    return n > 0 ? Conta('$n', dire: traduci('Messages to read: {}', n)) : null;
  }
}

class _Scheda extends StatelessWidget {
  const _Scheda({Key? key, required this.di, required this.scheda})
      : super(key: key);
  final _SchedeState di;
  final TabInfo scheda;

  /// Quanto spazio resta sopra una scheda.
  static const aria = 7.0;
  static const margine = EdgeInsetsDirectional.only(top: aria, end: 6);

  @override
  Widget build(BuildContext context) => Obx(() {
        final c = Colori.di(context), w = di.widget, chiave = scheda.key;
        final stato = w.schede.state.value;
        final aperta = stato.tabs.indexOf(scheda) == stato.selected;
        final id = di._pc(chiave), nome = di._nome(chiave);
        final messaggi = di._messaggi(chiave);
        return Tocco(
            vai: () => di._vai(scheda),
            scelto: aperta,
            dentro: true,
            margine: margine,
            preme: false,
            raggio: 11,
            destro: w.voci == null
                ? null
                : (dove) {
                    if (w.voci!(chiave).isEmpty) return;
                    apriMenu(context, dove & Size.zero, () => w.voci!(chiave));
                  },
            figlio: (context, sopra, _) => Container(
                height: Schede.alta - _Scheda.aria,
                margin: margine,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                    color: aperta ? c.p3 : null,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(11))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Scudo(id),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Aiuto(
                          nome == idIntero(id)
                              ? nome
                              : '$nome, ${idIntero(id)}',
                          Text(nome,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: inter(13.5,
                                  peso: w600,
                                  colore: aperta || sopra ? c.t : c.t2)))),
                  if (messaggi != null) ...[const SizedBox(width: 8), messaggi],
                  const SizedBox(width: 6),
                  if (scheda.closable)
                    PulsanteIcona('x',
                        lato: 24,
                        grande: 15,
                        raggio: 7,
                        sopra: aperta ? Color.lerp(c.p3, c.t, .12) : null,
                        dire: '${translate('Disconnect')}, $nome',
                        vai: scheda.onTabCloseButton ??
                            () => w.schede.closeBy(chiave))
                ])));
      });
}

/// Com'è protetto il collegamento con [id]: lo scudo, e con un clic la
/// spiegazione e l'impronta. Finché non è collegato è solo un computer.
class Scudo extends StatelessWidget {
  const Scudo(this.id, {Key? key}) : super(key: key);
  final String id;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final computer = SizedBox(
        width: 24,
        height: 24,
        child: Center(child: Icona('pc', lato: 17, colore: c.t2)));
    if (!Get.isRegistered<ConnectionType>(tag: ConnectionTypeState.tag(id))) {
      return computer;
    }
    final tipo = ConnectionTypeState.find(id);
    return Obx(() {
      final cifrato = tipo.secure.value == ConnectionType.strSecure;
      final diretto = tipo.direct.value == ConnectionType.strDirect;
      if (!tipo.isValid()) return computer;
      final (testo, spiega) = switch ((cifrato, diretto)) {
        (true, true) => (
            'Direct and encrypted',
            'Nobody can read it, not even us.'
          ),
        (true, false) => (
            'Encrypted, through the server',
            'Nobody can read it, not even us.'
          ),
        (false, true) => (
            'Direct, not encrypted',
            'Someone along the way could read what goes through.'
          ),
        (false, false) => (
            'Through the server, not encrypted',
            'Someone along the way could read what goes through.'
          )
      };
      final via = tipo.stream_type.value;
      return DefaultTextStyle.merge(
          style: TextStyle(color: cifrato ? c.vt : c.ambra),
          child: PulsanteIcona(cifrato ? 'scudo' : 'avviso',
              lato: 24,
              grande: 17,
              raggio: 7,
              sopra: Color.lerp(c.p3, c.t, .12),
              dire: translate(testo),
              vai: () => apriMenu(
                  context,
                  rettangolo(context),
                  () => [
                        Voce.pezzo((_) => _Riquadro(
                            translate(testo),
                            translate(spiega),
                            // «Relay» è un TCP che passa dal server
                            via == 'Relay' ? 'TCP' : via,
                            cifrato ? null : c.ambra,
                            improntaDi(id)))
                      ])));
    });
  }
}

class _Riquadro extends StatelessWidget {
  const _Riquadro(
      this.testo, this.spiega, this.via, this.colore, this.impronta);
  final String testo, spiega, via, impronta;
  final Color? colore;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final piccolo = inter(13, colore: c.t2);
    return Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: Text(testo,
                        style: inter(15, peso: w700, colore: colore ?? c.t))),
                if (via.isNotEmpty) Text(via, style: inter(12, colore: c.t2))
              ]),
              const SizedBox(height: 5),
              Text(spiega, style: piccolo),
              if (impronta.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(translate('Fingerprint'),
                    style: inter(12.5, peso: w600, colore: c.t2)),
                const SizedBox(height: 5),
                // a gruppi, da confrontare con gli occhi
                Text(impronta,
                    textDirection: TextDirection.ltr,
                    style: inter(12.5, alto: 1.6, colore: c.t).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        wordSpacing: 2)),
                const SizedBox(height: 5),
                Text(
                    translate(
                        'Compare it with the one of the other computer, in About.'),
                    style: piccolo),
                const SizedBox(height: 10),
                Pulsante(translate('Copy'), largo: double.infinity, vai: () {
                  Clipboard.setData(ClipboardData(text: impronta));
                  dici(translate('Fingerprint copied'));
                })
              ]
            ]));
  }
}
