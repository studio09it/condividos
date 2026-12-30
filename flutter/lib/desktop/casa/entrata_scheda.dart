import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import 'chat.dart';
import 'computer.dart';
import 'entrata_pezzi.dart';
import 'finestra_entrata.dart';
import 'in_entrata.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: un collegamento, nella finestra di chi lo riceve: chi chiede di
// entrare, chi è dentro e cosa può fare, chi se n'è andato.

class SchedaEntrata extends StatefulWidget {
  const SchedaEntrata(this.chi, {Key? key}) : super(key: key);
  final Client chi;

  @override
  State<SchedaEntrata> createState() => _SchedaEntrataState();
}

class _SchedaEntrataState extends State<SchedaEntrata> {
  @override
  void initState() {
    super.initState();
    // Aggiungendo una scheda non lo fa nessuno. Dopo questo giro, perché può
    // far ridisegnare la finestra.
    WidgetsBinding.instance.addPostFrameCallback((_) => gFFI
        .serverModel.tabController.onSelected
        ?.call(widget.chi.id.toString()));
  }

  @override
  Widget build(BuildContext context) {
    Provider.of<ServerModel>(context);
    final chi = widget.chi;
    return chi.disconnected
        ? _Andato(chi)
        : chi.authorized
            ? _Dentro(chi)
            : _Richiesta(chi);
  }
}

/// I margini dei pulsanti in fondo.
const _piede = EdgeInsets.fromLTRB(24, 12, 24, 20);

Widget _titolo(BuildContext context, String testo, double corpo) =>
    LayoutBuilder(builder: (context, spazio) {
      final stile = bricolage(corpo, colore: Colori.di(context).t);
      return Semantics(
          header: true,
          child: Text(inDueRighe(testo, stile, spazio.maxWidth), style: stile));
    });

String _id(Client c) => '${translate('ID')} ${daSinistra(idIntero(c.peerId))}';

/// Chiede a Windows i permessi di amministratore per [chi].
void _eleva(Client chi) {
  gFFI.serverModel.setShowElevation(false);
  bind.cmElevatePortable(connId: chi.id);
  cmRiposa = true;
  dici(translate('Windows asks you to confirm'));
}

class _Richiesta extends StatefulWidget {
  const _Richiesta(this.chi);
  final Client chi;

  @override
  State<_Richiesta> createState() => _RichiestaState();
}

/// Una scheda compare da sola, e può farlo sotto un clic già partito per un
/// pulsante di quella di prima: per mezzo secondo i clic non contano. Quella che
/// apre chi è davanti al computer è pronta subito.
mixin _AppenaComparsa<T extends StatefulWidget> on State<T> {
  Client get chi;
  late bool _pronta;
  late final Timer _attesa;

  @override
  void initState() {
    super.initState();
    _pronta = cmAperta == chi.id;
    _attesa = Timer(const Duration(milliseconds: 500), () => _pronta = true);
  }

  @override
  void dispose() {
    _attesa.cancel();
    super.dispose();
  }
}

class _RichiestaState extends State<_Richiesta> with _AppenaComparsa {
  @override
  Client get chi => widget.chi;
  bool _aperti = false, _amministra = false;

  void _accetta() {
    final model = gFFI.serverModel;
    // intanto può averci ripensato, o essere entrato con la password
    if (chi.disconnected || chi.authorized || !model.clients.contains(chi)) {
      return;
    }
    cmRiposa = true;
    model.sendLoginResponse(chi, true);
    if (_amministra) _eleva(chi);
  }

  void _rifiuta() {
    chi.rifiutato = true;
    bind.cmCloseConnection(connId: chi.id);
  }

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<ServerModel>(context);
    final c = Colori.di(context), tipo = tipoDi(chi);
    // si entra solo con la password: qui non c'è niente da accettare
    final password = model.approveMode == 'password';
    final comandi = chi.type_() == ClientType.terminal;
    final amministra = !password &&
        chi.type_() == ClientType.remote &&
        model.showElevation &&
        bind.cmCanElevate() &&
        bind.mainGetBuildinOption(
                key: kOptionHideElevateButtonInAcceptWindow) !=
            'Y';
    if (!amministra) _amministra = false;
    final grigio = inter(14, colore: c.t2);
    return comandiCm(LayoutBuilder(
        builder: (context, spazio) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Volto(chi,
                  alto: spazio.maxHeight < 460
                      ? 0
                      : _aperti || spazio.maxHeight < 520
                          ? 104
                          : 134),
              Expanded(
                  child: Sfuma(SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _titolo(
                                context,
                                traduci(
                                    password
                                        ? '{} wants to get in with the password'
                                        : tipo.vuole,
                                    nomeDi(chi)),
                                27),
                            const SizedBox(height: 10),
                            Text(
                                // di solito cosa vuole fare lo dice il titolo
                                [_id(chi), if (password) minuscolo(tipo.tipo)]
                                    .join(', '),
                                style: grigio),
                            if (password) ...[
                              const SizedBox(height: 10),
                              Text(
                                  translate(
                                      'They get in only if they type the right password.'),
                                  style: grigio)
                            ],
                            if (tipo.avviso.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Row(children: [
                                Icona('avviso', colore: c.ambra),
                                const SizedBox(width: 9),
                                Expanded(
                                    child: Text(tipo.avviso,
                                        style: inter(14,
                                            peso: w600, colore: c.ambra)))
                              ])
                            ],
                            if (permessiDi(chi).isNotEmpty) ...[
                              const SizedBox(height: 10),
                              _potra(c, amministra)
                            ]
                          ])))),
              Padding(
                  padding: _piede,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                            translate(
                                'In doubt? Decline: the name can be fake.'),
                            textAlign: TextAlign.center,
                            style: inter(13.5, colore: c.t2)),
                        const SizedBox(height: 12),
                        if (!password) ...[
                          Pulsante(translate('Accept'),
                              tono: comandi ? Tono.pannello : Tono.verde,
                              alto: comandi ? 48 : 54,
                              corpo: comandi ? 15 : 17, vai: () {
                            if (_pronta) checkClickTime(chi.id, _accetta);
                          }),
                          const SizedBox(height: 8)
                        ],
                        Pulsante(translate('Decline'),
                            alto: 48,
                            corpo: 15,
                            vai: () => checkClickTime(chi.id, _rifiuta))
                      ]))
            ])));
  }

  /// Cosa potrà fare: una riga che si apre sugli interruttori.
  Widget _potra(Colori c, bool amministra) {
    final titolo = translate('What they will be able to do');
    final breve = riassunto(chi);
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration:
            BoxDecoration(color: c.p2, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          Semantics(
              expanded: _aperti,
              child: Tocco(
                  vai: () => setState(() => _aperti = !_aperti),
                  dire: '$titolo. $breve',
                  raggio: 16,
                  preme: false,
                  figlio: (context, _, __) => ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            Expanded(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(titolo,
                                      style:
                                          inter(14.5, peso: w600, colore: c.t)),
                                  const SizedBox(height: 1),
                                  Text(breve, style: inter(13, colore: c.t2))
                                ])),
                            const SizedBox(width: 12),
                            AnimatedRotation(
                                turns: _aperti ? .5 : 0,
                                duration: durata(context, 200),
                                child: Icona('giu', lato: 19, colore: c.t))
                          ]))))),
          if (_aperti)
            Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(children: [
                  Permessi(chi, cambiati: _ridisegna),
                  if (amministra)
                    RigaEntrata('scudo', translate('Administrator permissions'),
                        sotto: translate(
                            'Needed to install programs. Windows asks you to confirm.'),
                        coda: Interruttore(_amministra,
                            dire: translate('Administrator permissions'),
                            vai: () => checkClickTime(chi.id, () {
                                  _amministra = !_amministra;
                                  _ridisegna();
                                })))
                ]))
        ]));
  }

  void _ridisegna() {
    if (mounted) setState(() {});
  }
}

/// In cima chi è, in fondo i pulsanti, in mezzo quello che resta, che scorre.
/// Se lo spazio è poco scorre anche chi è: i pulsanti si vedono sempre.
class _Pila extends MultiChildLayoutDelegate {
  _Pila(this.minimo);

  /// Quanto resta almeno in mezzo.
  final double minimo;

  @override
  void performLayout(Size size) {
    BoxConstraints fino(double alto) =>
        BoxConstraints(minWidth: size.width, maxWidth: size.width)
            .copyWith(maxHeight: max(0, alto));
    final piede = layoutChild('piede', fino(size.height)).height;
    final resta = max(0.0, size.height - piede);
    final testa =
        layoutChild('testa', fino(resta - min(minimo, resta * .6))).height;
    layoutChild('mezzo', BoxConstraints.tight(Size(size.width, resta - testa)));
    positionChild('mezzo', Offset(0, testa));
    positionChild('piede', Offset(0, resta));
  }

  @override
  bool shouldRelayout(_Pila prima) => prima.minimo != minimo;
}

Widget _pila(
        {required Widget testa,
        required Widget mezzo,
        required List<Widget> piede,
        double minimo = 110}) =>
    CustomMultiChildLayout(delegate: _Pila(minimo), children: [
      LayoutId(
          id: 'testa', child: comandiCm(SingleChildScrollView(child: testa))),
      LayoutId(id: 'mezzo', child: mezzo),
      LayoutId(
          id: 'piede',
          child: comandiCm(Padding(
              padding: _piede,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: piede))))
    ]);

/// La chat, al posto dei permessi. [chiudi] null: non si può chiudere.
Widget _chat(BuildContext context, {VoidCallback? chiudi}) {
  final c = Colori.di(context);
  return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: chatCm(Container(
              color: c.p1,
              padding: const EdgeInsets.all(8),
              child: Column(children: [
                Padding(
                    padding:
                        const EdgeInsetsDirectional.only(start: 8, bottom: 8),
                    child: SizedBox(
                        height: 34,
                        child: Row(children: [
                          Expanded(
                              child: Text(translate('Chat'),
                                  style: inter(14, peso: w700, colore: c.t))),
                          if (chiudi != null)
                            PulsanteIcona('x',
                                grande: 17,
                                dire: translate('Close the chat'),
                                vai: chiudi)
                        ]))),
                Expanded(child: Chat(gFFI.chatModel))
              ])))));
}

class _Dentro extends StatefulWidget {
  const _Dentro(this.chi);
  final Client chi;

  @override
  State<_Dentro> createState() => _DentroState();
}

class _DentroState extends State<_Dentro> with _AppenaComparsa {
  @override
  Client get chi => widget.chi;

  // con un doppio clic su Accetta il secondo cadrebbe su Scollega
  void _sicuro(VoidCallback vai) {
    if (_pronta) checkClickTime(chi.id, vai);
  }

  void _apriChat() => _sicuro(
      () => gFFI.chatModel.toggleCMChatPage(MessageKey(chi.peerId, chi.id)));

  void _riprendi() {
    bind.cmSwitchBack(connId: chi.id);
    dici(translate('Now you are in control again'));
  }

  Future<void> _tutti() async {
    if (await chiediTutti()) scollegaTutti();
  }

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<ServerModel>(context);
    final c = Colori.di(context), tipo = chi.type_();
    final chat =
        haChat(chi) && Provider.of<ChatModel>(context).isShowCMSidePage;
    final chiama = chi.incomingVoiceCall || chi.inVoiceCall;
    final amministra =
        tipo == ClientType.remote && model.showElevation && bind.cmCanElevate();
    final piu = model.clients.length > 1;
    return LayoutBuilder(builder: (context, spazio) {
      final bassa = spazio.maxHeight < 460;
      final chiamata = Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, bassa ? 0 : 8),
          child: Chiamata(chi));
      return _pila(
          minimo: chat ? (chiama ? 170 : 230) : (chiama ? 46 : 110),
          testa:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // il disegno è il primo a cedere il posto
            Volto(chi,
                alto: (chat || bassa) && (chiama || piu || chat && bassa)
                    ? 0
                    : chiama || bassa
                        ? 84
                        : 104),
            // la chiamata si deve vedere senza scorrere
            if (chiama && bassa) chiamata,
            // chi è lo dice la sua scheda, e qui sotto ci sono i messaggi
            if (!(chat && bassa && piu)) ...[
              Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: _titolo(
                      context,
                      // senza mouse e tastiera guarda, non lo sta usando
                      traduci(
                          tipo == ClientType.remote && !chi.keyboard
                              ? '{} is connected'
                              : tipoDi(chi).sta,
                          nomeDi(chi)),
                      chat && bassa ? 19 : 25)),
              Padding(
                  padding: const EdgeInsets.fromLTRB(24, 7, 24, 10),
                  child: Obx(() => Text(
                      '${_id(chi)}, '
                      '${traduci('for {}', quanto(chi.secondi.value))}',
                      style: inter(14, colore: c.t2))))
            ],
            if (chiama && !bassa) chiamata
          ]),
          mezzo: chat
              ? _chat(context, chiudi: _apriChat)
              : comandiCm(_elenco(c, tipo, amministra)),
          piede: [
            if (chi.fromSwitch)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Pulsante(translate('Take back control'),
                      tono: Tono.verde,
                      icona: 'scambia',
                      alto: 46,
                      vai: () => _sicuro(_riprendi))),
            Row(children: [
              if (haChat(chi)) ...[
                // «Discussion», e il numero dei messaggi, vogliono più posto
                ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 140, maxWidth: 176),
                    child: _pulsanteChat(chat)),
                const SizedBox(width: 8)
              ],
              Expanded(
                  child: Pulsante(translate('Disconnect'),
                      tono: Tono.rosso,
                      alto: 50,
                      corpo: 15,
                      vai: () => _sicuro(
                          () => bind.cmCloseConnection(connId: chi.id))))
            ]),
            if (collegati.length > 1)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Pulsante(translate('Disconnect all'),
                      tono: Tono.testo,
                      colore: c.t,
                      alto: 36,
                      vai: () => _sicuro(_tutti)))
          ]);
    });
  }

  /// I permessi, i file che passano, o come si ferma chi non ne ha.
  Widget _elenco(Colori c, ClientType tipo, bool amministra) {
    if (tipo == ClientType.file) {
      return SizedBox.expand(child: Sfuma(Registro(chi)));
    }
    const lati = EdgeInsets.fromLTRB(24, 0, 24, 22);
    if (permessiDi(chi).isEmpty) {
      return SizedBox.expand(
          child: SingleChildScrollView(
              padding: lati,
              child: Text(
                  [
                    if (tipo == ClientType.portForward) tipoDi(chi).avviso,
                    translate('To stop them at once press Disconnect.')
                  ].join('\n'),
                  style: inter(14, colore: c.t2))));
    }
    return SizedBox.expand(
        child: Sfuma(SingleChildScrollView(
            padding: lati,
            child: Column(children: [
              Permessi(chi, cambiati: () {
                if (mounted) setState(() {});
              }),
              if (amministra)
                RigaEntrata('scudo', translate('Administrator permissions'),
                    coda: Pulsante(translate('Grant'),
                        alto: 32, vai: () => _sicuro(() => _eleva(chi))))
            ]))));
  }

  Widget _pulsanteChat(bool aperta) => Obx(() {
        // con la chat aperta sono già letti
        final arrivati = chi.unreadChatMessageCount.value;
        final nuovi = aperta ? 0 : arrivati;
        return Pulsante(translate('Chat'),
            icona: 'chat',
            alto: 50,
            lati: const EdgeInsets.symmetric(horizontal: 10),
            dire: aperta
                ? translate('Close the chat')
                : [
                    translate('Chat'),
                    if (nuovi > 0) traduci('Messages to read: {}', nuovi)
                  ].join('. '),
            coda: nuovi > 0 ? Conta(quanti(nuovi, 99)) : null,
            vai: _apriChat);
      });
}

/// Non è più collegato, o non è mai entrato. Quello che si è scritto e i file
/// che ha toccato restano da leggere finché non si chiude.
class _Andato extends StatelessWidget {
  const _Andato(this.chi);
  final Client chi;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), nome = nomeDi(chi);
    final messaggi = Provider.of<ChatModel>(context)
        .messages[MessageKey(chi.peerId, chi.id)]
        ?.chatMessages;
    final resta = gFFI.serverModel.clients.contains(chi);
    final chat = resta && haChat(chi) && messaggi?.isNotEmpty == true;
    final (titolo, spiega) = chi.authorized
        ? (
            traduci('{} is no longer connected', nome),
            collegati.isEmpty
                ? translate('Nobody is connected here now.')
                : '${_id(chi)}, '
                    '${traduci('connected for {}', quanto(chi.secondi.value))}'
          )
        : (
            translate(chi.rifiutato ? 'Request declined' : 'Request withdrawn'),
            traduci('{} did not get into your computer.', nome)
          );
    return LayoutBuilder(
        builder: (context, spazio) => _pila(
                minimo: chat ? 230 : 0,
                testa: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Volto(chi,
                          spento: true,
                          alto: spazio.maxHeight >= 460
                              ? 104
                              : chat
                                  ? 0
                                  : 84),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
                          child: _titolo(context, titolo, 27)),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                          child: Text(spiega, style: inter(14, colore: c.t2)))
                    ]),
                mezzo: chat
                    ? _chat(context)
                    : resta && chi.type_() == ClientType.file
                        ? comandiCm(
                            SizedBox.expand(child: Sfuma(Registro(chi))))
                        : const SizedBox.shrink(),
                piede: [
                  Pulsante(translate('Close'),
                      alto: 48,
                      corpo: 15,
                      vai: () => checkClickTime(chi.id, () => togli([chi])))
                ]));
  }
}
