import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'barra.dart';
import 'entrata_pezzi.dart';
import 'finestra_entrata.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart' show inVista;
import 'stile.dart';

// CondividOS: la finestra di chi riceve un collegamento: la barra, una scheda
// per ogni collegamento (in entrata_scheda.dart) e la striscia a cui si riduce.

/// Chi è dentro adesso.
Iterable<Client> get collegati =>
    gFFI.serverModel.clients.where((c) => c.authorized && !c.disconnected);

/// Qualcuno aspetta una risposta: la finestra non si riduce.
bool get daRispondere => gFFI.serverModel.clients.any((c) =>
    !c.disconnected &&
    (!c.authorized || (c.incomingVoiceCall && !c.inVoiceCall)));

bool haChat(Client c) =>
    c.type_() == ClientType.remote || c.type_() == ClientType.camera;

/// Scollega chi è dentro. Chi sta chiedendo di entrare aspetta la sua risposta.
void scollegaTutti() {
  for (final c in collegati.toList()) {
    bind.cmCloseConnection(connId: c.id);
  }
}

/// Toglie dall'elenco chi si è già scollegato; se non resta nessuno chiude.
Future<void> togli(List<Client> andati) async {
  for (final c in andati) {
    await bind.cmRemoveDisconnectedConnection(connId: c.id);
  }
  if (await bind.cmGetClientsLength() == 0) windowManager.close();
}

/// La domanda prima di scollegare più di uno; vero se non va fatta.
Future<bool> chiediTutti() async {
  const chiave = kOptionEnableConfirmClosingTabs;
  if (!option2bool(chiave, bind.mainGetLocalOption(key: chiave))) return true;
  // nella striscia non ci starebbe
  await cmAllarga();
  // risponde chi è davanti al computer, non chi lo sta usando da lontano
  void sicuro(VoidCallback vai) {
    final chi = collegati.firstOrNull;
    chi == null ? vai() : checkClickTime(chi.id, vai);
  }

  var ogni = true;
  final si = await gFFI.dialogManager.show<bool>((setState, close, _) =>
      CustomAlertDialog(
          title: Text(translate('Disconnect all devices?')),
          spiega:
              translate('All the connections to this computer end at once.'),
          content: Casella(translate('Ask every time'), ogni,
              vai: (v) => setState(() => ogni = v)),
          onCancel: close,
          actions: [
            Pulsante(translate('Cancel'), alto: 44, vai: () => sicuro(close)),
            Pulsante(translate('Disconnect all'),
                alto: 44,
                tono: Tono.rosso,
                vai: () => sicuro(() {
                      bind.mainSetLocalOption(
                          key: chiave, value: bool2option(chiave, ogni));
                      close(true);
                    }))
          ]));
  return si == true;
}

/// Tutta la finestra, oppure la striscia.
class InEntrata extends StatefulWidget {
  const InEntrata({Key? key, required this.chiudi}) : super(key: key);

  /// Chiude la finestra, e con lei tutti i collegamenti.
  final VoidCallback chiudi;

  @override
  State<InEntrata> createState() => _InEntrataState();
}

class _InEntrataState extends State<InEntrata> {
  @override
  void initState() {
    super.initState();
    if (isMacOS) RdPlatformChannel.instance.centerTrafficLights();
  }

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<ServerModel>(context);
    final c = Colori.di(context);
    return ColoredBox(
        color: c.bg,
        child: DefaultTextStyle(
            style: inter(14, colore: c.t),
            child: LayoutBuilder(
                builder: (context, spazio) => Obx(() {
                      final stato = model.tabController.state.value;
                      final schede = List.of(stato.tabs);
                      // conta la misura vera, non cmStretta: se no per un attimo
                      // si vedrebbe la striscia nella finestra ancora alta
                      if (spazio.maxHeight < 160) return const _Striscia();
                      final andato = model.ultimo;
                      final pagina = stato.selected < schede.length
                          ? schede[stato.selected].page
                          : andato != null
                              ? buildConnectionCard(andato)
                              : Center(
                                  child: Text(translate('Waiting'),
                                      style: inter(14, colore: c.t2)));
                      return Column(children: [
                        _Testata(model.davanti ?? andato, widget.chiudi),
                        if (schede.length > 1) _Schede(schede, stato.selected),
                        Expanded(child: pagina)
                      ]);
                    }))));
  }
}

/// Al posto della barra del titolo: da qui si sposta la finestra.
class _Testata extends StatelessWidget {
  const _Testata(this.chi, this.chiudi);
  final Client? chi;
  final VoidCallback chiudi;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), chi = this.chi, comandi = Comandi.servono;
    final scuro = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
        height: kDesktopRemoteTabBarHeight,
        child: Stack(children: [
          const Positioned.fill(child: Presa(ingrandisce: false)),
          Container(
              alignment: Alignment.center,
              // i semafori stanno a sinistra anche nelle lingue da destra, e a
              // metà di una barra alta 52
              padding: isMacOS
                  ? const EdgeInsets.only(left: 88, right: 10, top: 6)
                  : EdgeInsetsDirectional.only(
                      start: 18, end: comandi ? 0 : 10),
              child: Row(children: [
                Expanded(
                    child: IgnorePointer(
                        child: Row(children: [
                  SvgPicture.asset(
                      'assets/${scuro ? 'simbolo-su-scuro' : 'simbolo'}.svg',
                      width: 22,
                      excludeFromSemantics: true),
                  const SizedBox(width: 9),
                  if (chi != null)
                    Expanded(
                        child: Text(
                            translate(!chi.authorized
                                ? 'Connection request'
                                : chi.disconnected
                                    ? 'Connection closed'
                                    : 'Active connection'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(13.5,
                                peso: w700, colore: c.t, spazio: -.135)))
                ]))),
                if (collegati.isNotEmpty && !daRispondere)
                  PulsanteIcona('su',
                      grande: 18,
                      dire: translate('Reduce to a strip'),
                      vai: cmRiduci),
                if (comandi)
                  Comandi(
                      ingrandisce: false,
                      stretti: true,
                      alti: kDesktopRemoteTabBarHeight,
                      // da lontano non la chiude chi sta usando il computer
                      chiudi: chi == null
                          ? chiudi
                          : () => checkClickTime(chi.id, chiudi))
              ]))
        ]));
  }
}

/// Una scheda per ogni collegamento. Se i nomi non ci stanno si legge solo
/// quello davanti; se non ci stanno nemmeno le icone, le altre in un menu.
class _Schede extends StatelessWidget {
  const _Schede(this.tutte, this.aperta);
  final List<TabInfo> tutte;
  final int aperta;

  static TextStyle get _stile => inter(13.5, peso: w600);

  /// Una scheda senza nome (icona e margini) e la distanza fra due.
  static const _senza = 41.0, _fra = 2.0;

  void _vai(TabInfo t) {
    cmAperta = int.tryParse(t.key);
    WidgetsBinding.instance.addPostFrameCallback((_) => cmAperta = null);
    gFFI.serverModel.tabController.jumpToByKey(t.key);
  }

  Client? _chi(TabInfo t) =>
      gFFI.serverModel.clients.firstWhereOrNull((c) => '${c.id}' == t.key);

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: translate('Active connections'),
            child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                    color: c.p3, borderRadius: BorderRadius.circular(12)),
                child: LayoutBuilder(builder: (context, spazio) {
                  final w = spazio.maxWidth;
                  final servono = [
                    for (final t in tutte)
                      _senza + 7 + larghezza(_nome(t), _stile).ceilToDouble()
                  ];
                  final tuttiINomi = tutte.length < 3 &&
                      servono.fold(_fra, (a, b) => a + b) <= w;
                  // a quella aperta restano almeno 120 punti
                  int posti(double w) =>
                      1 + max(0, (w - 120) ~/ (_senza + _fra));
                  var quante = tutte.length;
                  if (quante > posti(w)) quante = posti(w - _senza - _fra);
                  final viste = inVista(tutte, aperta, quante);
                  final altre = [
                    for (final t in tutte)
                      if (!viste.contains(t))
                        if (_chi(t) case final chi?) (t, chi)
                  ];
                  return Row(children: [
                    for (final (i, t) in viste.indexed) ...[
                      if (i > 0) const SizedBox(width: _fra),
                      if (tuttiINomi)
                        Expanded(
                            flex: servono[tutte.indexOf(t)].round(),
                            child: _una(t, true))
                      else if (t == tutte[aperta])
                        Expanded(child: _una(t, true))
                      else
                        SizedBox(width: _senza, child: _una(t, false))
                    ],
                    if (altre.isNotEmpty) ...[
                      const SizedBox(width: _fra),
                      SizedBox(width: _senza, child: _altre(altre))
                    ]
                  ]);
                }))));
  }

  String _nome(TabInfo t) {
    final chi = _chi(t);
    return chi == null ? t.label : schedaDi(chi);
  }

  /// Quello che c'è da sapere, a parole: chi vede solo l'icona, o non la vede.
  String? _stato(Client chi) {
    final nuovi = chi.unreadChatMessageCount.value;
    final s = [
      if (chi.disconnected)
        translate('Connection closed')
      else if (!chi.authorized)
        translate('Connection request')
      else if (chi.incomingVoiceCall)
        traduci('{} is calling you', nomeDi(chi)),
      if (nuovi > 0) traduci('Messages to read: {}', nuovi)
    ].join('. ');
    return s.isEmpty ? null : s;
  }

  String _tutto(Client chi) =>
      [schedaDi(chi), _stato(chi)].whereType<String>().join('. ');

  Widget _una(TabInfo t, bool conNome) {
    final chi = _chi(t), si = t == tutte[aperta];
    if (chi == null) return const SizedBox(height: 32);
    return Obx(() {
      final dire = _tutto(chi);
      return Tocco(
          vai: () => _vai(t),
          dire: dire,
          aiuto: dire,
          scelto: si,
          raggio: 9,
          preme: false,
          figlio: (context, sopra, _) {
            final c = Colori.di(context);
            final colore = si ? c.bg : (sopra ? c.t : c.t2);
            return AnimatedContainer(
                duration: durata(context, 150),
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    color: si ? c.t : c.t.withOpacity(0),
                    borderRadius: BorderRadius.circular(9)),
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Stack(clipBehavior: Clip.none, children: [
                    Opacity(
                        opacity: chi.disconnected ? .5 : 1,
                        child:
                            Icona(tipoDi(chi).icona, lato: 17, colore: colore)),
                    ..._segno(chi, si, c, conNome)
                  ]),
                  if (conNome) ...[
                    const SizedBox(width: 7),
                    Flexible(
                        child: Text(schedaDi(chi),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: _stile.copyWith(color: colore)))
                  ]
                ]));
          });
    });
  }

  /// Sull'icona: chi aspetta una risposta, e quanti messaggi ci sono. Se il
  /// nome non ci sta basta un punto: il numero coprirebbe l'icona.
  List<Widget> _segno(Client chi, bool si, Colori c, bool conNome) {
    final nuovi = chi.unreadChatMessageCount.value;
    final chiede = !chi.authorized && !chi.disconnected;
    final novita = !si && (chi.incomingVoiceCall || nuovi > 0);
    return [
      if (chiede || novita && !conNome)
        PositionedDirectional(
            top: -3,
            end: -4,
            // la scheda aperta ha i colori al contrario
            child: Pallino(!chiede
                ? Colori.v
                : si
                    ? c.ma
                    : c.ambra))
      else if (novita)
        PositionedDirectional(
            top: -8,
            end: -4,
            child: Conta(quanti(nuovi, 9),
                icona: chi.incomingVoiceCall ? 'tel' : null))
    ];
  }

  /// Il menu con quelle che non ci stanno, e un segno se hanno novità.
  Widget _altre(List<(TabInfo, Client)> altre) => Builder(
      builder: (context) => Obx(() {
            final c = Colori.di(context);
            final novita =
                altre.any((a) => _segno(a.$2, false, c, true).isNotEmpty);
            return Tocco(
                vai: () => apriMenu(
                    context,
                    rettangolo(context),
                    aFine: true,
                    () => [
                          for (final (t, chi) in altre)
                            Voce(schedaDi(chi),
                                icona: tipoDi(chi).icona,
                                sotto: _stato(chi),
                                vai: () => _vai(t))
                        ]),
                dire: [for (final (_, chi) in altre) _tutto(chi)].join('. '),
                raggio: 9,
                preme: false,
                figlio: (context, sopra, _) => SizedBox(
                    height: 32,
                    child: Center(
                        child: Stack(clipBehavior: Clip.none, children: [
                      Text('+${altre.length}',
                          textDirection: TextDirection.ltr,
                          style: _stile.copyWith(color: sopra ? c.t : c.t2)),
                      if (novita)
                        PositionedDirectional(
                            top: -2, end: -7, child: Pallino(c.ambra))
                    ]))));
          }));
}

/// Quello che resta in vista mentre nessuno usa la finestra: chi è collegato,
/// da quanto, e come si ferma.
class _Striscia extends StatelessWidget {
  const _Striscia();

  /// Apre la chat di [chi].
  void _chat(Client chi) => checkClickTime(chi.id, () {
        gFFI.serverModel.tabController.jumpToByKey('${chi.id}');
        gFFI.chatModel.showChatPage(MessageKey(chi.peerId, chi.id));
      });

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<ServerModel>(context);
    final tutti = model.clients, dentro = collegati.toList();
    final chi = dentro.firstOrNull ?? tutti.lastOrNull ?? model.ultimo;
    if (chi == null) return const Presa(ingrandisce: false);
    final fine = dentro.isEmpty, piu = dentro.length > 1;
    return Stack(children: [
      const Positioned.fill(child: Presa(ingrandisce: false)),
      Padding(
          padding: const EdgeInsetsDirectional.only(start: 14, end: 12),
          child: Center(child: Obx(() {
            final c = Colori.di(context);
            final nuovi =
                tutti.fold(0, (n, c) => n + c.unreadChatMessageCount.value);
            // la chat di chi ha scritto, se no di chi era davanti
            final chat = [
              ...tutti.where((c) => c.unreadChatMessageCount.value > 0),
              if (model.davanti != null) model.davanti!,
              ...tutti
            ].firstWhereOrNull(haChat);
            final secondi = dentro.fold(
                chi.secondi.value, (n, c) => max(n, c.secondi.value));
            return Row(children: [
              Expanded(
                  child: IgnorePointer(
                      child: Row(children: [
                Pallino(fine ? c.t2 : Colori.v, lato: 10),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          fine
                              ? traduci(
                                  '{} is no longer connected', nomeDi(chi))
                              : piu
                                  ? traduci(
                                      'Active connections: {}', dentro.length)
                                  : traduci('{} is connected', nomeDi(chi)),
                          // in certe lingue il nome sta in fondo alla frase
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: inter(14, peso: w700, colore: c.t)),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                              fine
                                  ? translate('Nobody is connected here now.')
                                  : _maiuscola(
                                      traduci('for {}', quanto(secondi))),
                              maxLines: 1,
                              style: inter(13, colore: c.t2)))
                    ]))
              ]))),
              if (chat != null) ...[
                const SizedBox(width: 12),
                Stack(clipBehavior: Clip.none, children: [
                  PulsanteIcona('chat',
                      dire: nuovi == 0
                          ? translate('Chat')
                          : '${translate('Chat')}. '
                              '${traduci('Messages to read: {}', nuovi)}',
                      vai: () => _chat(chat)),
                  if (nuovi > 0)
                    PositionedDirectional(
                        top: -3,
                        end: -2,
                        child: IgnorePointer(
                            child: ExcludeSemantics(
                                child: Conta(quanti(nuovi, 9)))))
                ])
              ],
              if (tutti.isNotEmpty) ...[
                const SizedBox(width: 12),
                PulsanteIcona('giu', dire: translate('Open the details'),
                    vai: () {
                  // anche se la finestra è rimasta piccola senza volerlo
                  cmStretta.value = true;
                  cmAllarga();
                })
              ],
              const SizedBox(width: 12),
              ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Pulsante(
                      translate(fine
                          ? 'Close'
                          : piu
                              ? 'Disconnect all'
                              : 'Disconnect'),
                      tono: fine ? Tono.pannello : Tono.rosso,
                      vai: () => checkClickTime(chi.id,
                          fine ? () => togli(tutti.toList()) : scollegaTutti)))
            ]);
          })))
    ]);
  }

  /// «Da 4 minuti»: qui la frase comincia da lì.
  static String _maiuscola(String s) => s.isEmpty
      ? s
      : s.characters.first.toUpperCase() +
          s.substring(s.characters.first.length);
}
