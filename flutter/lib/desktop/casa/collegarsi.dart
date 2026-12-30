import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import 'avvisi_sessione.dart';
import 'computer.dart';
import 'finestrelle.dart';
import 'finestrelle_sessione.dart';
import 'menu.dart';
import 'pannello.dart';
import 'pezzi.dart';
import 'schede.dart';
import 'stile.dart';

// CondividOS: quello che si vede mentre ci si collega, e quando il collegamento
// se ne va. Un pannello per collegamento (pannello.dart); qui si decide cosa
// mostra, a ogni messaggio del nucleo.

/// Il pannello dell'attesa, sulla finestra di [ffi]. [id] è l'altro computer.
void mostraAttesa(FFI ffi, String id) => ffi.collegarsi.cerca();

/// Il collegamento di chi mostra le finestrelle con [da]. Null nella finestra
/// principale, sui telefoni e nel browser: lì resta l'aspetto di sempre.
Collegarsi? diCollegamento(OverlayDialogManager da) {
  final ffi = da.ffi;
  return isDesktop && ffi != null && ffi.id.isNotEmpty ? ffi.collegarsi : null;
}

class Collegarsi {
  Collegarsi(this.ffi);
  final FFI ffi;

  /// Gli avvisi sopra l'immagine: per etichetta, in ordine di arrivo.
  final avvisi = <String, Avviso>{}.obs;

  /// Quanto è alta la striscia dell'avviso: quello che sta intorno all'immagine
  /// le va sotto.
  final altoAvviso = 0.0.obs;

  // è sempre lo stesso pannello: quando cambia non riparte da capo
  final _pannello = GlobalKey();
  OverlayEntry? _saluto;
  Timer? _fineSaluto, _lento;
  int _giro = 0;

  /// Dell'altro computer si è già visto qualcosa, e adesso si è dentro.
  bool _visto = false, _dentro = false;

  /// Si è chiesto il permesso a chi è lì, o si è già mandata una password.
  bool _chiesto = false, _mandata = false;

  /// Si stava riavviando, o il collegamento era caduto.
  bool _riavvia = false, _caduto = false;

  /// È in questa rete: da qui si può accendere.
  bool _inRete = false;

  OverlayDialogManager get _da => ffi.dialogManager;
  String get nome => nomeScheda(ffi.id, ffi);
  bool get aperta => NellaScheda.aperta(_da);
  bool get conImmagine =>
      ffi.connType == ConnType.defaultConn ||
      ffi.connType == ConnType.viewCamera;
  bool get _mai => ffi.ffiModel.pi.isSet.isFalse;

  /// A un indirizzo (non a un ID) ci si collega solo in modo diretto.
  bool get _indirizzo => eIndirizzo(ffi.id);
  String get _aspetta => '${ffi.sessionId}-waiting-for-image';

  Tasto get _annulla => (translate('Cancel'), chiudi);
  Tasto get _chiudi => (translate('Close'), _lascia);
  Tasto get _riprova => (translate('Retry'), riprova);
  Tasto get _dalServer =>
      (translate('Go through the server'), () => riprova(dalServer: true));

  /// Un collegamento nuovo.
  Future<void> parte() async {
    _visto = _dentro = _chiesto = _mandata = false;
    _riavvia = _caduto = _inRete = false;
    NellaScheda.partito();
    final id = ffi.id;
    try {
      final trovati = jsonDecode(await bind.mainGetLanPeers()) as List;
      _inRete = trovati.any((p) => p['id'] == id);
    } catch (_) {
      // la rete non è mai stata guardata
    }
  }

  /// La scheda si chiude: il pannello sta sopra tutta la finestra e resterebbe.
  void fine() {
    _giro++;
    _lento?.cancel();
    _basta();
    _da.dismissAll();
    avvisi.clear();
  }

  /// Chiude questo collegamento, anche se si sta guardando un'altra scheda.
  void chiudi() {
    final id = ffi.id;
    ffi.ffiModel.nonRiprovare();
    _da.dismissAll();
    closeConnection(id: id);
  }

  /// La × della scheda con il pannello davanti: come Esc lì, che ha già il posto
  /// per la nota. Falso se non c'è; un terminale no, chiuderebbe anche gli altri.
  bool rinuncia() =>
      ffi.connType != ConnType.terminal &&
      _saluto == null &&
      Pannello.esci(_pannello);

  /// Un tunnel che non va non chiude la finestra: gli altri possono andare.
  void _lascia() =>
      desktopType == DesktopType.portForward ? _da.dismissAll() : chiudi();

  void riprova({bool dalServer = false}) =>
      ffi.ffiModel.reconnect(_da, ffi.sessionId, dalServer);

  void _mostra(Quadro quadro, {String etichetta = 'collegarsi'}) {
    if (ffi.closed || ffi.id.isEmpty) return;
    _giro++;
    _lento?.cancel();
    _basta();
    final pannello = Pannello(quadro,
        key: _pannello,
        id: ffi.id,
        nome: nome,
        // un tunnel non ha niente da aspettare: sotto c'è già il suo elenco
        dietro: !_visto && ffi.connType != ConnType.portForward);
    _da
      ..dismissAll()
      ..show((_, __, ___) => pannello, tag: etichetta, forceGlobal: true);
  }

  // --- finché non c'è

  /// Lo cerca, la prima volta e ogni volta che riprova.
  void cerca() {
    avvisi.clear();
    _dentro = false;
    _caduto = _caduto || !_mai;
    // un tunnel non cerca nessuno finché un programma non usa una porta
    if (ffi.connType == ConnType.portForward) return _da.dismissAll();
    _mostra(_riavvia
        ? Quadro(
            fase: Fase.cerca,
            titolo: traduci('{} is restarting', nome),
            sotto:
                translate('I will reconnect by myself as soon as it is back.'),
            grigio: _chiudi)
        : Quadro(
            fase: Fase.cerca,
            testo: translate('Looking for it'),
            grigio: _annulla));
  }

  void siRiavvia() => _riavvia = true;

  Future<void> password({bool sbagliata = false}) async {
    if (sbagliata) {
      _chiesto = false;
    } else if (_chiesto) {
      return consenso();
    }
    final giro = ++_giro;
    var ricorda =
        await bind.sessionGetRemember(sessionId: ffi.sessionId) ?? false;
    if (giro != _giro) return;
    _mostra(Quadro(
        campi: [_campoPassword()],
        aiuto: translate(
            'It is the RustDesk one: whoever is there can read it under their ID.'),
        sbagliato: sbagliata
            ? (
                0,
                translate(
                    'That is not the right password. Check it and try again.')
              )
            : null,
        altro: (aggiorna) => [
              _ricordala(ricorda, (v) => aggiorna(() => ricorda = v)),
            ],
        sinistra: (translate('Ask for permission'), consenso),
        grigio: _annulla,
        verde: (
          translate('Get in'),
          (v) => _entra(password: v[0], ricorda: ricorda)
        )));
  }

  Campo _campoPassword([String nome = 'Password']) =>
      Campo(translate(nome), segreto: true, manca: 'The password is missing');

  Widget _ricordala(bool si, void Function(bool) vai) =>
      Casella(translate('Remember it, if it is the permanent one'), si,
          vai: vai);

  /// Il terminale da amministratore chiede un account di quel computer, e con
  /// [password] anche la password di sempre; con [aspetta], dopo tocca a chi è lì.
  Future<void> accountTerminale(
      {bool password = false, bool aspetta = false}) async {
    final giro = ++_giro;
    var ricorda = password &&
        (await bind.sessionGetRemember(sessionId: ffi.sessionId) ?? false);
    if (giro != _giro) return;
    _mostra(Quadro(
        titolo: translate('Terminal as administrator'),
        sotto: traduci('It needs an administrator account of {}.', nome),
        campi: [
          Campo(translate('Username'), manca: 'Username missed'),
          Campo(translate(password ? 'Account password' : 'Password'),
              segreto: true, facoltativo: true),
          if (password) _campoPassword('RustDesk password')
        ],
        altro: (aggiorna) => [
              if (password)
                _ricordala(ricorda, (v) => aggiorna(() => ricorda = v)),
            ],
        grigio: _annulla,
        verde: (
          translate('Open it'),
          (v) => _entra(
              utente: v[0],
              parola: v[1],
              password: password ? v[2] : '',
              ricorda: ricorda,
              aspetta: aspetta)
        )));
  }

  Errore? _entra(
      {String utente = '',
      String parola = '',
      String password = '',
      bool ricorda = false,
      bool aspetta = false}) {
    _mandata = password.isNotEmpty;
    ffi.login(utente, parola.trim(), ffi.sessionId, password.trim(), ricorda);
    aspetta ? consenso() : _stoEntrando();
    return null;
  }

  void _stoEntrando() => _mostra(Quadro(
      fase: Fase.cerca, testo: translate('Logging in...'), grigio: _annulla));

  void codice({bool sbagliato = false}) {
    final sicuro =
        bind.sessionGetEnableTrustedDevices(sessionId: ffi.sessionId);
    var fidati = false;
    _mostra(Quadro(
        campi: [
          Campo(translate('Verification code'),
              esempio: '123 456',
              manca: 'The code is missing',
              verso: TextDirection.ltr,
              // a gruppi di tre, come un ID
              formati: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
                IDTextInputFormatter()
              ])
        ],
        aiuto: translate(
            'It is 6 digits: whoever manages that computer has it on their phone.'),
        sbagliato: sbagliato
            ? (
                0,
                translate('The verification code is incorrect or has expired')
              )
            : null,
        altro: (aggiorna) => [
              if (sicuro)
                Casella(translate('Do not ask again on this computer'), fidati,
                    vai: (v) => aggiorna(() => fidati = v))
            ],
        grigio: _annulla,
        verde: (
          translate('Get in'),
          (v) {
            final cifre = trimID(v[0]);
            if (cifre.length != 6) {
              return (0, translate('2FA code must be 6 digits.'));
            }
            ffi.send2FA(ffi.sessionId, cifre, fidati);
            _stoEntrando();
            return null;
          }
        )));
  }

  /// La richiesta è già comparsa a chi è lì appena ci si è collegati: si aspetta.
  void consenso() {
    _chiesto = true;
    _mostra(Quadro(
        testo: translate(
            'Please wait for the remote side to accept your session request...'),
        // se l'ha già avuta e chiede comunque di aspettare, non serve
        inPiu: _mandata || ffi.connType == ConnType.terminal
            ? null
            : (
                translate('I have the password'),
                () {
                  _chiesto = false;
                  password();
                }
              ),
        grigio: _annulla));
  }

  /// Su Windows ci può lavorare più di una persona, ognuna con il suo schermo.
  void persone(String elenco) {
    final voci = <(String, String)>[];
    try {
      for (final s in jsonDecode(elenco)) {
        voci.add((s['sid'], s['name']));
      }
    } catch (e) {
      debugPrint('Sessioni di Windows: $e');
    }
    if (voci.isEmpty) return;
    _mostra(Quadro(
        testo: translate(
            'Several people are working on this computer. Whose screen do you want to see?'),
        altro: (_) => [
              Gruppo([
                for (final (sid, chi) in voci)
                  RigaScelta(chiLavora(chi), () {
                    bind.sessionSendSelectedSessionId(
                        sessionId: ffi.sessionId, sid: sid);
                    conImmagine ? aspettaImmagine() : siVede();
                  })
              ])
            ],
        righe: voci.length,
        grigio: _annulla));
  }

  /// Dal nome che dà il nucleo («Console: laura (sid = 2) (running)») a chi è e
  /// da dove. Il numero c'è solo se due si chiamano allo stesso modo.
  static (String, String) chiLavora(String nome) {
    final m = RegExp(
            r'^(Console|RDP|ICA)[^:]*?(?:: (.*?))?(?: \(sid = (\d+)\))?(?: \(running\))?$')
        .firstMatch(nome);
    if (m == null) return (nome, '');
    final dove = translate(m[1] == 'Console'
        ? 'In front of the computer'
        : 'From afar, with Remote Desktop');
    final quale = m[3] == null ? '' : ' (${m[3]})';
    return m[2] == null ? ('$dove$quale', '') : ('${m[2]}$quale', dove);
  }

  // --- quando c'è

  /// È arrivato com'è fatto l'altro computer. [copia]: la scheda viene da
  /// un'altra finestra, il collegamento c'era già.
  void collegato({required bool copia}) {
    avvisi.clear();
    _dentro = true;
    _chiesto = _mandata = _riavvia = false;
    if (copia) {
      _visto = true;
      _da.dismissAll();
    } else {
      conImmagine ? aspettaImmagine() : siVede();
    }
  }

  void aspettaImmagine() {
    if (_da.existing(_aspetta)) return;
    // se cambia solo come si disegna, sotto c'è ancora l'immagine di prima
    if (!ffi.ffiModel.isRefreshing) {
      _mostra(
          Quadro(
              fase: Fase.unito,
              testo: translate('Connected'),
              grigio: _annulla),
          etichetta: _aspetta);
    }
    // di solito arriva subito: si spiega solo se ci mette troppo
    _lento?.cancel();
    _lento = Timer(const Duration(milliseconds: 2500), () {
      if (ffi.ffiModel.waitForFirstImage.isFalse) return;
      _mostra(
          Quadro(
              fase: Fase.unito,
              titolo: translate(kMsgboxTextWaitingForImage),
              sotto: translate(ffi.connType == ConnType.viewCamera
                  ? 'If it does not arrive, another app may be using the camera.'
                  : 'If it does not arrive, the other screen may be off.'),
              grigio: _chiudi),
          etichetta: _aspetta);
    });
  }

  /// L'altro computer si vede: il pannello se ne va.
  void siVede() {
    _visto = true;
    _lento?.cancel();
    _saluta();
    _da.dismissAll();
    if (_caduto && aperta) dici(translate('Connected again'));
    _caduto = false;
  }

  /// I due pezzi si uniscono mentre il pannello svanisce, e intanto quello che
  /// c'è sotto si può già usare.
  void _saluta() {
    final ora = _pannello.currentWidget, dove = _pannello.currentContext;
    final sopra = globalKey.currentState?.overlay;
    if (ora is! Pannello ||
        ora.svanisce ||
        dove == null ||
        sopra == null ||
        !aperta ||
        durata(dove, 1) == Duration.zero) return;
    final ultimo = Pannello(
        ora.quadro.fase == Fase.unito
            ? ora.quadro
            : Quadro(
                fase: Fase.unito,
                testo: translate('Connected'),
                grigio: _annulla),
        key: _pannello,
        id: ora.id,
        nome: ora.nome,
        dietro: ora.dietro,
        svanisce: true);
    sopra.insert(
        _saluto = OverlayEntry(builder: (_) => NellaScheda(_da, ultimo)));
    _fineSaluto = Timer(Pannello.saluto, _basta);
  }

  void _basta() {
    _fineSaluto?.cancel();
    _saluto?.remove();
    _saluto = null;
  }

  // --- quando qualcosa non va

  /// Un messaggio del nucleo che non è una domanda. [conto]: fra quanti secondi
  /// ci riprova da solo. [nota]: prima di chiudere si può lasciare una nota.
  void messaggio(String type, String title, String text, String link,
      {int conto = 0, bool nota = false}) {
    if (ffi.closed) return;
    if (type.contains('insecure-connection')) return _nonProtetto();
    // con «custom» e «nook» il collegamento va avanti
    if (type.contains('custom') || type.contains('nook')) {
      return _avvisa(type, title, text, link);
    }
    final q = _esito(title, text, link, conto);
    _mostra(
        !nota
            ? q
            : conto > 0
                // la nota si chiede solo a chi rinuncia: chi riprova la perderebbe
                ? q.con(grigio: (
                    q.grigio!.$1,
                    () {
                      ffi.ffiModel.nonRiprovare();
                      _mostra(_conNota(_esito(title, text, link, 0)));
                    }
                  ))
                : _conNota(q),
        etichetta: '${ffi.sessionId}-$type-$title-$text-$link');
  }

  /// Cosa è successo, detto a chi sta provando a collegarsi.
  Quadro _esito(String title, String text, String link, int conto) {
    final detto = translateText(text);
    // un tunnel non riprova da solo: il motivo serve
    final testo = _solito(text) && !_mai && ffi.connType != ConnType.portForward
        ? ''
        : text.contains('x11 expected')
            ? translate(
                'That computer uses Wayland, and from here its screen cannot be seen. With X11 it works.')
            // la rete che manca, detta in inglese dal sistema
            : title == 'Connection Error' &&
                    RegExp(r'deadline|\(os error ').hasMatch(detto)
                ? translate('Timeout')
                : detto;
    if (conto > 0) {
      return Quadro(
          fase: Fase.cerca,
          titolo: _titoloCaduto,
          testo: testo,
          conto: conto,
          sinistra:
              ffi.ffiModel.direct == true && !_indirizzo ? _dalServer : null,
          grigio: _chiudi,
          verde: (translate('Try now'), _senza(riprova)));
    }
    _riavvia = false;
    final porta = RegExp(r'^Failed to listen on (\d+)').firstMatch(text)?[1];
    if (porta != null) {
      return Quadro(
          titolo: traduci(
              'Port {} is not free on this computer: choose another one',
              porta),
          verde: (_chiudi.$1, _senza(_lascia)));
    }
    switch (text) {
      case 'Remote desktop is offline' || 'Offline':
        return Quadro(
            fase: Fase.spento,
            testo: translate('Remote desktop is offline'),
            sinistra: _inRete
                ? (translate('Turn it on from the network'), _accendi)
                : null,
            grigio: _chiudi,
            verde: (_riprova.$1, _senza(riprova)));
      case 'ID does not exist':
        return Quadro(
            titolo: testo,
            sotto: idIntero(ffi.id),
            testo: translate(
                'Check the numbers with whoever gave them to you, then try again.'),
            verde: (translate('Correct it'), _senza(_correggi)));
      case 'Closed manually by the peer' when !_dentro:
        return Quadro(
            testo: translate('Whoever is there did not accept.'),
            grigio: _chiudi,
            verde: (
              translate('Ask again'),
              _senza(() {
                _chiesto = true;
                riprova();
              })
            ));
      case 'Closed manually by the peer':
        return Quadro(
            titolo: testo,
            grigio: _chiudi,
            verde: (translate('Connect again'), _senza(riprova)));
      case 'Closed manually by web console':
        return Quadro(
            titolo: translate('You have used all your minutes for today'),
            sotto: traduci(
                'Tomorrow you get {} more. With the Pro plan you connect whenever you want, without limits.',
                gFFI.userModel.minutiFree.value),
            grigio: _chiudi,
            verde: (translate('Upgrade to Pro'), _senza(passaAPro)));
    }
    final vai = link.startsWith('http')
        ? (translate('JumpLink'), () => launchUrl(Uri.parse(link)))
        : null;
    // se è la rete vale la pena riprovare; se è l'altro computer che non vuole no
    final rete = title == 'Connection Error' && !_noInutile.hasMatch(text);
    return Quadro(
        titolo: rete ? _titoloCaduto : null,
        altro: testo.isEmpty ? null : (_) => [testoDelNucleo(testo)],
        sinistra: vai,
        grigio: rete ? _chiudi : null,
        verde: rete
            ? (_riprova.$1, _senza(riprova))
            : (_chiudi.$1, _senza(_lascia)));
  }

  String get _titoloCaduto => _riavvia
      ? traduci('{} is restarting', nome)
      : translate(_mai ? 'I cannot connect' : 'The connection dropped');

  static final _noInutile = RegExp(
      'mismatch|overuse|restricted|incoming only|not allowed|web console',
      caseSensitive: false);

  /// Le cadute di sempre: il motivo non aggiunge niente.
  static bool _solito(String text) =>
      const {'Timeout', 'Reset by the peer', 'Remote desktop is offline'}
          .contains(text) ||
      text.startsWith('Failed to connect to ') ||
      text.contains('deadline') ||
      text.contains('os error');

  /// Il sistema dice che l'altro ha chiuso di colpo: «os error 104» o 10054.
  static bool _reset(String text) =>
      text.contains('104') || text.contains('10054');

  static Errore? Function(List<String>) _senza(VoidCallback fai) => (_) {
        fai();
        return null;
      };

  /// Diretto non va: forse passando dal server sì. Con [ricevuto] prima aveva
  /// funzionato, e di solito basta riprovare.
  void forseDalServer(String type, String text, {bool nota = false}) {
    final ricevuto = type == 'relay-hint' || _indirizzo;
    final q = Quadro(
        titolo: _titoloCaduto,
        testo: [
          if (!_solito(text))
            translateText(text)
          else if (_indirizzo && _mai)
            nonRisponde(ffi.id),
          if (!_reset(text) && !_indirizzo)
            translate(
                'With some networks it works better through the server. If it happens often, choose Always go through the server in the three dots of that computer.')
        ].join('\n'),
        sinistra: _indirizzo
            ? null
            : ricevuto
                ? _dalServer
                : _riprova,
        grigio: _chiudi,
        verde: ricevuto
            ? (_riprova.$1, _senza(riprova))
            : (_dalServer.$1, _senza(() => riprova(dalServer: true))));
    _mostra(nota ? _conNota(q) : q, etichetta: '${ffi.sessionId}-$type');
  }

  /// Lo stesso pannello, con dove lasciare una nota prima di andarsene.
  Quadro _conNota(Quadro q) {
    final nota = NotaFinale(ffi);
    FutureOr<void> Function() prima(FutureOr<void> Function() fai) => () async {
          await nota.salva();
          await fai();
        };
    Tasto? con(Tasto? t) => t == null ? null : (t.$1, prima(t.$2));
    final verde = q.verde;
    return q.con(
        campi: [nota.campo],
        altro: (aggiorna) => [
              ...?q.altro?.call(aggiorna),
              ...nota.casella(aggiorna),
            ],
        sinistra: con(q.sinistra),
        grigio: con(q.grigio),
        verde: verde == null
            ? null
            : (
                verde.$1,
                (v) async {
                  await nota.salva();
                  return verde.$2(v);
                }
              ));
  }

  void _nonProtetto() {
    Future<void> rispondi(String si) => bind.sessionSetCommon(
        sessionId: ffi.sessionId,
        key: 'continue-insecure-connection',
        value: si);
    _mostra(Quadro(
        titolo: translate('The connection is not protected'),
        sotto: nome,
        avviso: translate('I cannot check that nobody can read it.'),
        testo: translate(
            'Try again in a while: if it goes on, better not to get in.'),
        sinistra: (
          translate('Get in anyway'),
          () {
            unawaited(rispondi('Y'));
            _stoEntrando();
          }
        ),
        // Invio ed Esc non entrano
        verde: (
          translate('Close'),
          (_) async {
            await rispondi('N');
            chiudi();
            return null;
          }
        )));
  }

  /// Una cosa da sapere: il collegamento va avanti.
  void _avvisa(String type, String title, String text, String link) {
    final testo = translateText(text);
    if (_da.existing(_aspetta) && title == 'Wayland') {
      _mostra(
          Quadro(
              fase: Fase.unito,
              titolo: translate(kMsgboxTextWaitingForImage),
              sotto: testo,
              grigio: _chiudi),
          etichetta: _aspetta);
      return;
    }
    final bene = type.contains('success') ||
        text == 'Enter privacy mode' ||
        text == 'Exit privacy mode';
    if (type.contains('success')) avvisi.clear();
    // sopra il pannello non si apre altro: due parole bastano
    if (bene || _pannello.currentWidget != null) {
      dici(testo, bene: bene, tempo: bene ? null : const Duration(seconds: 6));
      return;
    }
    _da.dismissAll();
    avvisoSemplice(
        _da,
        switch (title) {
          'Error' => translate('It did not work'),
          'Prompt' || 'info' || '' => translate('Warning'),
          _ => translate(title)
        },
        testo,
        link: link);
  }

  // --- sopra l'immagine

  String _etichetta(String tipo) => '${ffi.sessionId}-$tipo';

  /// Windows mostra una finestra che da qui non si può toccare.
  void protetta(String tipo) {
    if (avvisi.containsKey(_etichetta('wait-uac'))) return;
    avvisi[_etichetta(tipo)] = Avviso(
        translate(
            'The other computer is showing a protected window: for now mouse and keyboard are stopped.'),
        tasto: _chiedi('Ask for the permissions'));
  }

  (String, VoidCallback) _chiedi(String testo) =>
      (translate(testo), () => permessi(ffi));

  void aspettaSi() {
    avvisi.clear();
    avvisi[_etichetta('wait-uac')] =
        Avviso(translate('Waiting for whoever is there to press Yes.'));
  }

  void negato(String text) {
    if (text == 'No need to elevate') return dici(translate(text));
    final mai = text == 'No permission';
    avvisi[_etichetta('elevation-error')] =
        Avviso(translate('Permission denied.'),
            // 1223: chi è lì ha premuto No, e non c'è altro da spiegare
            sotto: mai || text.contains('1223') ? '' : translateText(text),
            tasto: mai ? null : _chiedi('Retry'));
  }

  void _accendi() {
    bind.mainWol(id: ffi.id);
    dici(translate('Signal sent: try again in a minute'));
  }

  /// Torna dove si scrive l'ID.
  void _correggi() {
    rustDeskWinManager.call(WindowType.Main, kWindowMainWindowOnTop, '');
    chiudi();
  }
}

void passaAPro() => launchUrl(Uri.parse('https://condividos.com/area.html'));
