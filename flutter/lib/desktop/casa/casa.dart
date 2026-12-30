import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/autocomplete.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'computer.dart';
import 'due_meta.dart';
import 'finestrelle.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: la finestra principale per computer. In alto le due metà, sotto
// le raccolte dei computer. Le versioni solo ricezione e solo controllo, il
// telefono e il web restano su desktop_home_page.dart e peer_tab_page.dart.

const _urlRegistrati = 'https://condividos.com/area.html#registrati';

/// Quello che si può fare con un altro computer.
enum Modo { schermo, file, camera, terminale, amministratore, tunnel, rdp }

/// Quello che è scritto nel campo può essere un computer mai visto: un ID, un
/// ID scelto, un indirizzo, oppure le forme estese (ID@server, ID/r).
bool pareUnId(String testo) {
  final s = trimID(testo).replaceFirst(RegExp(r'[\\/]r$'), '');
  if (s.contains('@') || ':'.allMatches(s).length > 1) return true;
  return RegExp(r'^\d{6,}$').hasMatch(s) ||
      RegExp(r'^([a-z][\w-]{5,15}|\d{1,3}(\.\d{1,3}){3}(:\d+)?|[\w-]+(\.[\w-]+)+:\d+)$',
              caseSensitive: false)
          .hasMatch(testo.trim().replaceFirst(RegExp(r'[\\/]r$'), ''));
}

/// È proprio un ID intero, un indirizzo o una forma estesa: ci si collega a
/// quello che è scritto, anche se somiglia a un computer già visto.
bool eUnId(String testo) {
  final id = trimID(testo);
  return RegExp(r'^\d{9,}$').hasMatch(id) ||
      pareUnId(testo) && RegExp(r'[.:@\\/]').hasMatch(id);
}

bool _perNome(Peer p, String testo) {
  final parole =
      '${nomePc(p)} ${p.hostname} ${utentePc(p)} ${p.note}'.toLowerCase();
  final q = testo.toLowerCase(), cifre = trimID(q);
  // nel campo le cifre vanno a gruppi di tre, in un nome no
  return parole.contains(q) ||
      RegExp(r'^\d+$').hasMatch(cifre) && parole.contains(cifre);
}

/// Cerca in nome, utente, nota e ID, anche solo le ultime cifre.
bool corrisponde(Peer p, String testo) =>
    _perNome(p, testo) ||
    p.id.toLowerCase().contains(trimID(testo).toLowerCase());

/// A chi collegarsi con quello che è scritto, fra i computer trovati [l]: uno
/// di quelli, o un ID nuovo. Se non si capisce, il perché.
(Peer?, String) aChi(String testo, List<Peer> l) {
  final id = trimID(testo);
  final nuovo = Peer.fromJson({'id': id});
  final uguale = l.firstWhereOrNull((p) => p.id == id);
  if (uguale != null) return (uguale, '');
  final nome = testo.toLowerCase();
  final stesso = l.where((p) => nomePc(p).toLowerCase() == nome).toList();
  // anche un nome può avere la chiocciola
  if (eUnId(testo) && !(testo.contains('@') && stesso.length == 1)) {
    return (nuovo, '');
  }
  if (stesso.length == 1) return (stesso.single, '');
  // un ID scelto che è solo l'inizio di un altro («mario-pc1», «mario-pc12»)
  final parola = pareUnId(testo) && !RegExp(r'^\d+$').hasMatch(id);
  if (parola && !l.any((p) => _perNome(p, testo) && p.id != nomePc(p))) {
    return (nuovo, '');
  }
  if (l.length == 1) return (l.single, '');
  if (l.isNotEmpty) return (null, 'There is more than one: pick one below');
  if (pareUnId(testo)) return (nuovo, '');
  return (null, 'No computer has this name');
}

/// Le etichette scelte: ne basta una, oppure servono tutte.
bool conEtichette(Peer p, List<String> scelte, {required bool tutte}) {
  if (scelte.isEmpty) return true;
  final normali = scelte.where((t) => t != kUntagged);
  if (scelte.contains(kUntagged)) {
    if (p.tags.isEmpty) return true;
    if (normali.isEmpty) return false;
  }
  return tutte ? normali.every(p.tags.contains) : normali.any(p.tags.contains);
}

class Casa extends StatefulWidget {
  const Casa(
      {Key? key,
      required this.spento,
      required this.permessi,
      this.avviso,
      required this.invita})
      : super(key: key);

  /// Il servizio è fermo: nessuno può entrare in questo computer.
  final bool spento;

  /// Sul Mac, se mancano i permessi per ricevere assistenza: li apre.
  final VoidCallback? permessi;

  /// L'avviso in cima, uno alla volta; null se va tutto bene.
  final Striscia? avviso;

  /// Copia l'invito da mandare a chi aiuta.
  final VoidCallback invita;

  @override
  State<Casa> createState() => _CasaState();
}

class _CasaState extends State<Casa> with WindowListener {
  final _campo = TextEditingController();
  final _fuoco = FocusNode();
  final _scorri = ScrollController();
  final _tutti = AllPeersLoader();
  late final _accesi = _Accesi(() {
    if (mounted) setState(() {});
  });
  late final Listenable _ascolta;

  /// Gli ID scelti mentre si selezionano più computer; null altrimenti.
  Set<String>? _scelti;
  String? _ultimo;

  /// Tolti dall'elenco ma non ancora cancellati: si fa in tempo ad annullare.
  final _via = <(PeerTabIndex, String)>{};
  Future<void> Function()? _daCancellare;
  Timer? _cestino;

  bool _carica = false, _ridotta = false;

  /// Su Windows il server proprio può stare nel nome del file.
  bool _nelNome = false;

  /// La password fissa c'è davvero? Lo sa il servizio: si chiede solo quando può
  /// essere cambiata.
  bool _fissa = true;
  Worker? _schede;

  /// Recenti ha un ordine suo: prima non se ne poteva scegliere uno, e quello
  /// scelto per le altre raccolte lo rimescolerebbe.
  static const _kOrdineRecenti = 'peer-sorting-recent';
  final _ordineRecenti = bind.getLocalFlutterOption(k: _kOrdineRecenti).obs;

  /// L'ID a cui ci si sta collegando dal campo, che si svuota quando riesce.
  String? _inAttesa;
  (String, Modo, DateTime)? _appena;

  PeerTabIndex get _raccolta =>
      PeerTabIndex.values[gFFI.peerTabModel.currentTab];
  String get _testo => _campo.text.trim();
  bool get _cerca => _testo.isNotEmpty;

  /// Per collegarsi il nostro server vuole l'account; un server proprio no.
  bool get _fuori =>
      !gFFI.userModel.isLogin &&
      !bind.isDisableAccount() &&
      !_nelNome &&
      bind.mainGetOptionSync(key: 'custom-rendezvous-server').isEmpty;

  @override
  void initState() {
    super.initState();
    final vista = bind.getLocalFlutterOption(k: kOptionPeerCardUiType);
    if (vista.isNotEmpty) {
      peerCardUiType.value = PeerUiType.values[
          (int.tryParse(vista) ?? 0).clamp(0, PeerUiType.values.length - 1)];
    }
    _ascolta = Listenable.merge([
      _campo,
      gFFI.peerTabModel,
      for (final r in PeerTabIndex.values) _modello(r)
    ]);
    _tutti.init((f) {
      if (mounted) setState(f);
    });
    gFFI.recentPeersModel.addListener(_recentiNuovi);
    _fuoco.addListener(_campoAttivo);
    windowManager.addListener(this);
    gFFI.serverModel.addListener(_guardaFissa);
    if (Get.isRegistered<DesktopTabController>()) {
      _schede =
          ever(Get.find<DesktopTabController>().state, (_) => _guardaFissa());
    }
    if (isWindows) {
      bind.mainGetLicense().then((l) {
        if (mounted && l.isNotEmpty) setState(() => _nelNome = true);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _guardaFissa();
      _tolti.isEmpty ? bind.mainLoadRecentPeers() : _togliRecenti(_tolti);
      bind.mainLoadFavPeers();
      _apri(_raccolta);
    });
  }

  @override
  void dispose() {
    _svuotaCestino();
    windowManager.removeListener(this);
    gFFI.serverModel.removeListener(_guardaFissa);
    _schede?.dispose();
    gFFI.recentPeersModel.removeListener(_recentiNuovi);
    _tutti.clear();
    _accesi.chiudi();
    _campo.dispose();
    _fuoco.dispose();
    _scorri.dispose();
    super.dispose();
  }

  // --- finestra (quello che faceva connection_page.dart)

  @override
  void onWindowEvent(String eventName) {
    if (eventName == 'minimize') {
      _ridotta = true;
    } else if (eventName == 'maximize' || eventName == 'restore') {
      // su Windows, ridotta a icona, la finestra non si ridisegna
      if (_ridotta && isWindows) Get.forceAppUpdate();
      _ridotta = false;
    }
  }

  @override
  void onWindowEnterFullScreen() => stateGlobal.resizeEdgeSize.value = 0;

  @override
  void onWindowLeaveFullScreen() => stateGlobal.resizeEdgeSize.value =
      stateGlobal.isMaximized.isTrue ? kMaximizeEdgeSize : windowResizeEdgeSize;

  @override
  void onWindowClose() {
    _svuotaCestino();
    bind.mainOnMainWindowClose();
  }

  @override
  void onWindowFocus() {
    // i minuti gratuiti intanto possono essere cambiati da un altro computer
    if (gFFI.userModel.piano.value == 'free') gFFI.userModel.aggiornaConto();
  }

  // --- elenco

  Peers _modello(PeerTabIndex r) => switch (r) {
        PeerTabIndex.recent => gFFI.recentPeersModel,
        PeerTabIndex.fav => gFFI.favoritePeersModel,
        PeerTabIndex.lan => gFFI.lanPeersModel,
        PeerTabIndex.ab => gFFI.abModel.peersModel,
        PeerTabIndex.group => gFFI.groupModel.peersModel
      };

  Future<void> _guardaFissa() async {
    final c = await bind.mainGetCommon(key: 'permanent-password-set');
    if (mounted && (c == 'true') != _fissa) {
      setState(() => _fissa = c == 'true');
    }
  }

  void _campoAttivo() {
    if (!_fuoco.hasFocus) return;
    if (_tutti.needLoad) _tutti.getAllPeers();
    _campo.selection =
        TextSelection(baseOffset: 0, extentOffset: _campo.text.length);
  }

  void _recentiNuovi() {
    final id = _inAttesa;
    if (id == null || !gFFI.recentPeersModel.peers.any((p) => p.id == id)) {
      return;
    }
    _inAttesa = null;
    if (trimID(_testo) == id) _campo.clear();
  }

  /// Mostra una raccolta e la ricarica; con [daCapo] la chiede di nuovo al server.
  Future<void> _apri(PeerTabIndex r, {bool daCapo = false}) async {
    if (r != _raccolta) {
      _svuotaCestino();
      _scelti = null;
      gFFI.peerTabModel.setCurrentTab(r.index);
      if (!isOptionFixed(kOptionPeerTabIndex)) {
        bind.setLocalFlutterOption(k: kOptionPeerTabIndex, v: '${r.index}');
      }
    }
    if (_cerca && !daCapo) _campo.clear();
    switch (r) {
      case PeerTabIndex.recent:
        await bind.mainLoadRecentPeers();
        break;
      case PeerTabIndex.fav:
        await bind.mainLoadFavPeers();
        break;
      case PeerTabIndex.lan:
        await bind.mainLoadLanPeers();
        await bind.mainDiscover();
        break;
      case PeerTabIndex.ab:
        await gFFI.abModel.pullAb(
            force: daCapo ? ForcePullAb.listAndCurrent : null, quiet: false);
        break;
      case PeerTabIndex.group:
        await gFFI.groupModel.pull(force: daCapo);
        break;
    }
  }

  Future<void> _rileggi() async {
    setState(() => _carica = true);
    _accesi.subito();
    await Future.wait([
      _apri(_raccolta, daCapo: true),
      Future.delayed(const Duration(milliseconds: 900))
    ]);
    if (!mounted) return;
    setState(() => _carica = false);
    final errori = switch (_raccolta) {
      PeerTabIndex.ab => [
          gFFI.userModel.networkError.value,
          gFFI.abModel.abPullError.value
        ],
      PeerTabIndex.group => [
          gFFI.userModel.networkError.value,
          gFFI.groupModel.groupLoadError.value
        ],
      _ => const <String>[]
    };
    if (errori.every((e) => e.isEmpty)) dici(translate('List updated'));
  }

  /// I computer da mostrare, filtrati e in ordine.
  List<Peer> _elenco() {
    final r = _raccolta, testo = _testo;
    final cerca = testo.isNotEmpty;
    final ab = gFFI.abModel, u = gFFI.userModel;
    Iterable<Peer> l;
    if (cerca) {
      // di quelli che sono anche nella raccolta aperta vale il nome che hanno
      // lì, se è quello cercato: in rubrica possono averne un altro
      final qui = {
        for (final p in _modello(r).peers)
          if (p.alias.isNotEmpty && corrisponde(p, testo)) p.id: p
      };
      l = _tutti.peers
          .map((p) => qui[p.id] ?? p)
          .where((p) => !_via.contains((r, p.id)) && corrisponde(p, testo));
    } else {
      final conAccount = r == PeerTabIndex.ab || r == PeerTabIndex.group;
      if (conAccount && (!u.isLogin || u.networkError.isNotEmpty)) return [];
      l = _modello(r).peers.where((p) => !_via.contains((r, p.id)));
      if (r == PeerTabIndex.ab) {
        final scelte = ab.selectedTags.toList();
        final tutte = ab.filterByIntersection.value;
        l = l.where((p) => conEtichette(p, scelte, tutte: tutte));
      }
      if (r == PeerTabIndex.group) l = l.where(MyGroupPeerView.filter);
    }
    final pc = l.toList();
    int perNome(Peer a, Peer b) {
      final x = nomePc(a).toLowerCase().compareTo(nomePc(b).toLowerCase());
      return x != 0 ? x : a.id.compareTo(b.id);
    }

    switch (_ordine) {
      case PeerSortType.remoteHost:
        pc.sort(perNome);
        break;
      case PeerSortType.username:
        pc.sort((a, b) {
          final x =
              utentePc(a).toLowerCase().compareTo(utentePc(b).toLowerCase());
          return x != 0 ? x : perNome(a, b);
        });
        break;
      case PeerSortType.status:
        final su = pc.where((p) => p.online).toList();
        final giu = pc.where((p) => !p.online).toList();
        pc
          ..clear()
          ..addAll(su)
          ..addAll(giu);
        break;
      default:
        if (cerca) {
          final posto = {
            for (final (i, p) in gFFI.recentPeersModel.peers.indexed) p.id: i
          };
          pc.sort((a, b) {
            final x =
                (posto[a.id] ?? 1 << 30).compareTo(posto[b.id] ?? 1 << 30);
            return x != 0 ? x : perNome(a, b);
          });
        }
    }
    return pc.length > 1000 ? pc.sublist(0, 1000) : pc;
  }

  /// "Usati di recente" ha senso solo dove si sa quando sono stati usati.
  bool get _conRecenti =>
      _cerca ||
      _raccolta == PeerTabIndex.recent ||
      _raccolta == PeerTabIndex.fav;

  RxString get _scelto =>
      _raccolta == PeerTabIndex.recent ? _ordineRecenti : peerSort;

  String get _ordine {
    final o = _scelto.value;
    if (!PeerSortType.values.contains(o) || o == PeerSortType.remoteId) {
      return _conRecenti ? PeerSortType.remoteId : PeerSortType.remoteHost;
    }
    return o;
  }

  // --- collegarsi

  Future<void> _collega(Peer p,
      {Modo modo = Modo.schermo, bool chiedi = false}) async {
    // un indirizzo o un ID di un altro server non passano dal nostro
    final nostro = !RegExp(r'[.:@]').hasMatch(p.id);
    if (nostro && _fuori) {
      await loginDialog();
      if (!mounted || !gFFI.userModel.isLogin) return;
    }
    // chi fa doppio clic, come nella versione di prima, non apre due finestre
    final ora = DateTime.now();
    final a = _appena;
    if (a != null &&
        a.$1 == p.id &&
        a.$2 == modo &&
        ora.difference(a.$3).inMilliseconds < 1000) {
      return;
    }
    _appena = (p.id, modo, ora);
    // con i minuti finiti il server chiuderebbe subito; prima però si chiede a
    // lui: intanto può essere cambiato giorno, o piano
    final u = gFFI.userModel;
    bool finiti() =>
        u.piano.value == 'free' &&
        u.secondiUsati.value >= u.minutiFree.value * 60;
    if (nostro &&
        finiti() &&
        await u
            .aggiornaConto()
            .timeout(const Duration(seconds: 4), onTimeout: () => false) &&
        finiti()) {
      minutiFiniti(p);
      return;
    }
    if (_cerca) _inAttesa = p.id;
    if (modo == Modo.amministratore) setEnvTerminalAdmin();
    // appena tolto dai recenti: prima si dimentica davvero, poi si ricomincia
    if (_via.contains((PeerTabIndex.recent, p.id))) await _svuotaCestino();
    if (!mounted) return;
    // anche cercando, se è nella rubrica aperta vale la password condivisa lì
    final qui = _qui(p);
    connectInPeerTab(
        context, qui ?? p, qui == null ? PeerTabIndex.recent : _raccolta,
        isFileTransfer: modo == Modo.file,
        isViewCamera: modo == Modo.camera,
        isTerminal: modo == Modo.terminale || modo == Modo.amministratore,
        isTcpTunneling: modo == Modo.tunnel,
        isRDP: modo == Modo.rdp,
        loginMethod: chiedi ? 'request-approval' : '');
  }

  /// Questo computer nella raccolta aperta, anche mentre si cerca (i risultati
  /// mescolano rubriche, recenti e rete); null se lì non c'è.
  Peer? _qui(Peer p) => _cerca
      ? _modello(_raccolta).peers.firstWhereOrNull((x) => x.id == p.id)
      : p;

  void _dalCampo({Modo modo = Modo.schermo, bool chiedi = false}) {
    if (!_cerca) {
      dici(translate('Type an ID or a name'), bene: false);
      _fuoco.requestFocus();
      return;
    }
    final (p, perche) = aChi(_testo, _elenco());
    if (p == null) return dici(translate(perche), bene: false);
    _collega(p, modo: modo, chiedi: chiedi);
  }

  /// Le voci per collegarsi in un modo o nell'altro; [p] null: dal campo.
  List<Voce> _modi(Peer? p, {bool chiedi = false, bool schermo = false}) {
    Voce voce(String testo, String icona, Modo modo) => Voce(translate(testo),
        icona: icona,
        vai: () => p == null
            ? _dalCampo(modo: modo, chiedi: chiedi)
            : _collega(p, modo: modo, chiedi: chiedi));
    return [
      if (schermo) voce('Connect', 'pc', Modo.schermo),
      voce('Exchange files', 'file', Modo.file),
      voce('Watch the camera', 'cam', Modo.camera),
      voce('Open a terminal', 'term', Modo.terminale),
      if (p?.platform != kPeerPlatformAndroid)
        voce('Create a tunnel', 'tunnel', Modo.tunnel),
      if (chiedi && p?.platform == kPeerPlatformWindows) ...[
        voce('Terminal as administrator', 'term', Modo.amministratore),
        if (isWindows) voce('Open with Remote Desktop', 'pc', Modo.rdp)
      ]
    ];
  }

  Voce _chiediPermesso(Peer? p) => Voce(translate('Ask for permission'),
      icona: 'mano',
      fine: translate('Ask for permission'),
      altre: () => _modi(p, chiedi: true, schermo: true));

  void _altriModi(Rect dove) {
    final q = _testo, id = trimID(q), l = _elenco();
    // un ID scelto uguale a un pezzo di un nome: «Connetti» andrebbe a quel
    // computer, da qui si arriva a quello scritto
    final altro =
        pareUnId(q) && !eUnId(q) && l.isNotEmpty && !l.any((p) => p.id == id);
    apriMenu(
        context,
        dove,
        () => [
              if (altro) ...[
                Voce(traduci('Connect to the ID {}', q),
                    icona: 'pc',
                    vai: () => _collega(Peer.fromJson({'id': id}))),
                Voce.linea
              ],
              ..._modi(null),
              Voce.linea,
              _chiediPermesso(null)
            ],
        aFine: true);
  }

  // --- un computer

  Future<void> _menuComputer(Peer scelto, Rect dove) async {
    final id = scelto.id, nome = nomePc(scelto);
    final ab = gFFI.abModel;
    // cercando valgono i dati e le voci della raccolta aperta, se è anche lì
    final qui = _qui(scelto), p = qui ?? scelto;
    final r = qui == null ? null : _raccolta;
    final rubrica = r == PeerTabIndex.ab;
    final scrive = !rubrica || ab.current.canWrite();
    final miei = r == PeerTabIndex.group && !_cerca;
    final rete = r == PeerTabIndex.lan;
    final windows = p.platform == kPeerPlatformWindows;
    final preferito = (await bind.mainGetFav()).contains(id);
    var relay = option2bool(kOptionForceAlwaysRelay,
        await bind.mainGetPeerOption(id: id, key: kOptionForceAlwaysRelay));
    final ricordata = rubrica
        ? ab.current.isPersonal() && p.hash.isNotEmpty
        : (_cerca || !rete && !miei) && await bind.mainPeerHasPassword(id: id);
    if (!mounted) return;
    final togli = _parole[r];
    final presente = ab.idExistIn(id);
    // solo dove il nome nuovo si vedrebbe: quello locale vale per i recenti, e
    // cercando vince quello di una rubrica, che si cambia se è solo in quella
    // aperta
    final nomeInRubrica =
        rubrica || _cerca && presente.length == 1 && ab.idContainByCurrent(id);
    final cambia = nomeInRubrica
        ? ab.current.canWrite()
        : _cerca
            ? presente.isEmpty &&
                gFFI.recentPeersModel.peers.any((x) => x.id == id)
            : r == PeerTabIndex.recent || r == PeerTabIndex.fav;
    final aperte = gFFI.userModel.isLogin &&
        !bind.isDisableAb() &&
        rubricheAperte(altrove: rubrica).isNotEmpty;

    List<Voce> altre() => [
          _chiediPermesso(p),
          if (windows)
            Voce(translate('Terminal as administrator'),
                icona: 'term',
                vai: () => _collega(p, modo: Modo.amministratore)),
          Voce(translate('Always go through the server'),
              icona: 'rete',
              fineIcona: relay ? 'ok' : null,
              resta: true, vai: () {
            relay = !relay;
            bind.mainSetPeerOption(
                id: id,
                key: kOptionForceAlwaysRelay,
                value: bool2option(kOptionForceAlwaysRelay, relay));
          }),
          if (rete)
            Voce(translate('Turn it on from the network'), icona: 'spegni',
                vai: () {
              bind.mainWol(id: id);
              dici(translate('Signal sent: try again in a minute'));
            }),
          if (ricordata && scrive)
            Voce(translate('Forget Password'),
                icona: 'lucchetto', vai: () => _dimentica(id, rubrica)),
          if (aperte || rubrica && (scrive || presente.length > 1)) Voce.linea,
          if (!aperte && rubrica && presente.length > 1)
            Voce(translate('Already in'),
                icona: 'rubrica',
                ferma: true,
                sotto: presente.map(ab.translatedName).join(', ')),
          if (aperte)
            Voce(
                translate(rubrica
                    ? 'Add to another address book'
                    : 'Add to address book'),
                icona: 'rubrica',
                sotto: presente.isEmpty
                    ? null
                    : '${translate('Already in')}: ${presente.map(ab.translatedName).join(', ')}',
                vai: () => inRubrica([p], altrove: rubrica)),
          if (rubrica && scrive) ...[
            Voce(translate('Tags'),
                icona: 'tag', vai: () => scegliEtichette([p])),
            Voce(translate('Note'), icona: 'doc', vai: () => scriviNota(p)),
            if (!ab.current.isPersonal())
              Voce(translate('Shared password'),
                  icona: 'lucchetto', vai: () => passwordCondivisa(p))
          ],
          Voce.linea,
          Voce(translate('Copy the ID'), icona: 'copia', vai: () {
            Clipboard.setData(ClipboardData(text: id));
            dici(translate('ID copied'));
          }),
          if (isWindows)
            Voce(translate('Put on the desktop'), icona: 'pc', vai: () {
              bind.mainCreateShortcut(id: id);
              dici(translate('Icon created on the desktop'));
            }),
          if (isWindows && windows)
            Voce(translate('Open with Remote Desktop'),
                icona: 'pc',
                vai: () => _collega(p, modo: Modo.rdp),
                accanto: (
                  'matita',
                  translate('Remote Desktop details'),
                  () => datiRdp(id)
                ))
        ];

    apriMenu(
        context,
        dove,
        () => [
              Voce(nome, fine: nome == idIntero(id) ? '' : idIntero(id)),
              ..._modi(p, schermo: true),
              Voce.linea,
              if ((_cerca || !rubrica && !miei) &&
                  (preferito || _preferibile(id)))
                Voce(
                    translate(preferito
                        ? 'Remove from Favorites'
                        : 'Add to Favorites'),
                    icona: 'stella',
                    vai: () => _preferiti([id], !preferito)),
              if (cambia)
                Voce(translate('Change the name'),
                    icona: 'matita',
                    vai: () => cambiaNome(p, inRubrica: nomeInRubrica)),
              Voce(translate('More options'),
                  icona: 'punti', fine: nome, altre: altre),
              if (togli != null && scrive) ...[
                Voce.linea,
                Voce(translate(togli.$1),
                    icona: 'cestino', rosso: true, vai: () => _togli([id]))
              ]
            ],
        aFine: true,
        accanto: true);
  }

  Future<void> _dimentica(String id, bool rubrica) async {
    final fatto = await gFFI.abModel.changePersonalHashPassword(id, '');
    await bind.mainForgetPassword(id: id);
    if (!mounted) return;
    dici(
        translate(fatto || !rubrica
            ? 'Password deleted'
            : 'It did not work: try again'),
        bene: fatto || !rubrica);
  }

  /// I Preferiti sanno leggere solo i recenti e la rete locale: chi è solo in
  /// una rubrica ci comparirebbe dopo il primo collegamento.
  bool _preferibile(String id) {
    final recenti = gFFI.recentPeersModel;
    return recenti.restPeerIds.contains(id) ||
        [...recenti.peers, ...gFFI.lanPeersModel.peers].any((p) => p.id == id);
  }

  Future<void> _preferiti(List<String> ids, bool metti) async {
    final l = (await bind.mainGetFav()).toList();
    for (final id in ids) {
      if (!metti) {
        l.remove(id);
      } else if (!l.contains(id)) {
        l.add(id);
      }
    }
    await bind.mainStoreFav(favs: l);
    await bind.mainLoadFavPeers();
    dici(translate(switch ((metti, ids.length > 1)) {
      (true, false) => 'Added to favorites',
      (true, true) => 'All added to favorites',
      (false, false) => 'Removed from favorites',
      (false, true) => 'All removed from favorites'
    }));
  }

  /// Dove si può togliere un computer: voce del menu, fatto (uno), fatto (più).
  static const _parole = {
    PeerTabIndex.recent: (
      'Remove from recents',
      'Removed from recents, password included',
      'All removed from recents, passwords included'
    ),
    PeerTabIndex.lan: (
      'Remove from the list',
      'Removed from the list',
      'All removed from the list'
    ),
    PeerTabIndex.ab: (
      'Remove from the address book',
      'Removed from the address book',
      'All removed from the address book'
    )
  };

  /// I recenti che si stanno togliendo, uno per riga. Stanno anche su disco:
  /// se l'app finisce prima del tempo (Cmd+Q non passa da qui) si cancellano,
  /// con le loro password, alla prossima apertura.
  /// ponytail: rubrica e rete locale no, lì il computer torna nell'elenco
  static const _kTolti = 'recents-to-remove';
  late String _tolti = bind.getLocalFlutterOption(k: _kTolti);
  Future<void> _scritto = Future.value();

  void _segna(String ids) {
    _tolti = ids;
    // uno alla volta, o potrebbe restare quello di prima
    _scritto =
        _scritto.then((_) => bind.setLocalFlutterOption(k: _kTolti, v: ids));
  }

  Future<void> _togliRecenti(String ids) async {
    for (final id in ids.split('\n')) {
      await bind.mainRemovePeer(id: id);
    }
    // intanto possono esserne stati tolti altri
    if (_tolti == ids) _segna('');
    await bind.mainLoadRecentPeers();
  }

  /// Sparisce subito, ma si cancella davvero dopo il tempo per annullare.
  void _togli(List<String> ids) {
    _svuotaCestino();
    final r = _raccolta;
    final chiavi = {for (final id in ids) (r, id)};
    setState(() {
      _via.addAll(chiavi);
      _scelti = null;
    });
    if (r == PeerTabIndex.recent) _segna(ids.join('\n'));
    _daCancellare = () async {
      switch (r) {
        case PeerTabIndex.recent:
          await _togliRecenti(ids.join('\n'));
          break;
        case PeerTabIndex.lan:
          for (final id in ids) {
            await bind.mainRemoveDiscovered(id: id);
          }
          await bind.mainLoadLanPeers();
          break;
        case PeerTabIndex.ab:
          if (!await gFFI.abModel.deletePeers(ids)) {
            dici(translate('It did not work: try again'), bene: false);
          }
          break;
        default:
      }
      if (mounted) setState(() => _via.removeAll(chiavi));
    };
    _cestino = Timer(const Duration(milliseconds: 6200),
        () => _svuotaCestino(scaduto: true));
    final parole = _parole[r]!;
    dici(translate(ids.length == 1 ? parole.$2 : parole.$3), annulla: () {
      if (_daCancellare == null) return;
      _cestino?.cancel();
      _daCancellare = null;
      if (r == PeerTabIndex.recent) _segna('');
      if (mounted) setState(() => _via.removeAll(chiavi));
    });
  }

  /// Cancella davvero quello che aspettava. Se il tempo non era scaduto, il
  /// messaggio con «Annulla» non vale più: se ne va anche lui.
  Future<void> _svuotaCestino({bool scaduto = false}) async {
    _cestino?.cancel();
    final fai = _daCancellare;
    if (fai == null) return;
    _daCancellare = null;
    if (!scaduto) zitto();
    await fai();
  }

  void _tocca(Peer p, List<Peer> l) {
    final s = _scelti;
    if (s == null) {
      _collega(p);
      return;
    }
    final da = l.indexWhere((x) => x.id == _ultimo);
    setState(() {
      if (HardwareKeyboard.instance.isShiftPressed && da >= 0) {
        final a = l.indexWhere((x) => x.id == p.id);
        s.addAll(l.sublist(min(da, a), max(da, a) + 1).map((x) => x.id));
      } else if (!s.remove(p.id)) {
        s.add(p.id);
      }
      _ultimo = p.id;
    });
  }

  // --- menu della testata

  void _menuRaccolte(Rect dove) => apriMenu(
      context,
      dove,
      () => [
            for (final r in _raccolte)
              Voce(_nomeRaccolta(r),
                  icona: _icone[r],
                  fineIcona: !_cerca && r == _raccolta ? 'ok' : null,
                  vai: () => _apri(r))
          ]);

  void _menuVista(Rect dove) {
    // chi nella versione di prima aveva scelto le tessere piccole
    final elenco = peerCardUiType.value != PeerUiType.grid;
    void vista(PeerUiType v) {
      peerCardUiType.value = v;
      if (!isOptionFixed(kOptionPeerCardUiType)) {
        bind.setLocalFlutterOption(k: kOptionPeerCardUiType, v: '${v.index}');
      }
    }

    void ordina(String o) {
      final recenti = _raccolta == PeerTabIndex.recent;
      _scelto.value = o;
      bind.setLocalFlutterOption(
          k: recenti ? _kOrdineRecenti : kOptionPeerSorting, v: o);
    }

    apriMenu(
        context,
        dove,
        () => [
              Voce(translate('Show as')),
              Voce(translate('Tiles'),
                  scelta: !elenco, vai: () => vista(PeerUiType.grid)),
              Voce(translate('List'),
                  scelta: elenco, vai: () => vista(PeerUiType.list)),
              Voce.linea,
              Voce(translate('Sort by')),
              for (final (o, nome) in [
                if (_conRecenti) (PeerSortType.remoteId, 'Recently used'),
                (PeerSortType.remoteHost, 'Name'),
                (PeerSortType.username, 'User'),
                (PeerSortType.status, 'Switched on first')
              ])
                Voce(translate(nome),
                    scelta: _ordine == o, vai: () => ordina(o)),
              Voce.linea,
              Voce(translate('Select several computers'),
                  icona: 'spunte',
                  vai: () => setState(() {
                        _scelti = {};
                        _ultimo = null;
                      })),
              Voce(translate('Update the list'), icona: 'giro', vai: _rileggi),
              if (!isOptionFixed(kOptionPeerTabVisible))
                Voce(translate('Collections to show'), icona: 'occhio',
                    vai: () async {
                  final prima = _raccolta;
                  await raccolteDaMostrare();
                  // nascosta quella aperta ne prende il posto un'altra
                  if (mounted && _raccolta != prima) _apri(_raccolta);
                })
            ],
        aFine: true);
  }

  void _menuRubrica(Rect dove) {
    final ab = gFFI.abModel;
    apriMenu(context, dove, () {
      final scrive = ab.current.canWrite();
      return [
        Voce(translate('Which address book')),
        for (final n in ab.addressBookNames())
          Voce(ab.translatedName(n),
              sotto: descriviRubrica(n),
              scelta: ab.currentName.value == n, vai: () async {
            _svuotaCestino();
            // un «Annulla» rimasto scriverebbe nella rubrica nuova
            zitto();
            setState(() => _scelti = null);
            await bind.setLocalFlutterOption(k: kOptionCurrentAbName, v: n);
            await ab.setCurrentName(n);
          }),
        if (scrive) ...[
          Voce.linea,
          Voce(translate('New tag'), icona: 'piu', vai: () => etichetta()),
          if (ab.currentAbTags.isNotEmpty)
            Voce(translate('Change names and colors'),
                icona: 'matita', vai: nomiEColori)
        ],
        Voce.linea,
        Voce(translate('If you pick several tags')),
        for (final (tutte, nome) in [
          (false, 'One is enough'),
          (true, 'All are needed')
        ])
          Voce(translate(nome), scelta: ab.filterByIntersection.value == tutte,
              vai: () {
            bind.mainSetLocalOption(
                key: filterAbTagOption, value: tutte ? 'Y' : defaultOptionNo);
            ab.filterByIntersection.value = tutte;
          }),
        if (scrive) ...[
          Voce.linea,
          Voce(translate('Update the details from recents'),
              icona: 'giro',
              fineIcona: shouldSyncAb() ? 'ok' : null,
              resta: true,
              vai: () => ab.setShouldAsync(!shouldSyncAb())),
          if (!ab.legacyMode.value)
            Voce(translate('Manage from the browser'), icona: 'fuori',
                vai: () async {
              final url = await bind.mainGetApiServer();
              if (url.trim().isEmpty) return;
              launchUrl(Uri.parse(url));
              dici(translate('It opens in the browser'));
            })
        ]
      ];
    }, aFine: true);
  }

  List<PeerTabIndex> get _raccolte =>
      gFFI.peerTabModel.visibleEnabledOrderedIndexs
          .map((i) => PeerTabIndex.values[i])
          .toList();

  static String _nomeRaccolta(PeerTabIndex r) => translate(nomiRaccolte[r]!);

  static const _icone = {
    PeerTabIndex.recent: 'orologio',
    PeerTabIndex.fav: 'stella',
    PeerTabIndex.lan: 'rete',
    PeerTabIndex.ab: 'rubrica',
    PeerTabIndex.group: 'pc'
  };

  // --- pagina

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return ColoredBox(
        color: c.bg,
        child: Stack(fit: StackFit.expand, children: [
          // è lui ad aggiornare ogni secondo lo stato della rete
          const Offstage(child: ExcludeFocus(child: OnlineStatusWidget())),
          AnimatedBuilder(
              animation: _ascolta,
              builder: (context, _) => Obx(() => _pagina(context, c)))
        ]));
  }

  /// Gli osservabili si leggono tutti qui: dentro LayoutBuilder non contano.
  Widget _pagina(BuildContext context, Colori c) {
    // tornando dalle impostazioni qualcosa può essere cambiato
    if (Get.isRegistered<DesktopTabController>()) {
      Get.find<DesktopTabController>().state.value.selected;
    }
    final stato = stateGlobal.svcStatus.value;
    final rete = widget.spento
        ? Rete.spento
        : switch (stato) {
            SvcStatus.connecting => Rete.collegamento,
            SvcStatus.notReady => Rete.internet,
            SvcStatus.ready =>
              widget.permessi == null ? Rete.pronto : Rete.nonPronto
          };
    final u = gFFI.userModel, ab = gFFI.abModel;
    final dentro = u.isLogin, fuori = _fuori;
    final r = _raccolta, cerca = _cerca;
    final rubrica = r == PeerTabIndex.ab && !cerca;
    final l = _elenco();
    final senza = rete == Rete.internet;
    final ignoto = senza || rete == Rete.collegamento;
    final vistaElenco = peerCardUiType.value != PeerUiType.grid;
    final conAccount = r == PeerTabIndex.ab || r == PeerTabIndex.group;
    final guasto = conAccount && dentro && u.networkError.isNotEmpty;
    // finché non è arrivato la prima volta, l'elenco non è vuoto: non si sa
    final aspetta = l.isEmpty &&
        !cerca &&
        dentro &&
        !senza &&
        !guasto &&
        (rubrica && ab.loading ||
            r == PeerTabIndex.group &&
                (gFFI.groupModel.groupLoading.value ||
                    !gFFI.groupModel.initialized));
    final scrive = !rubrica || !dentro || ab.current.canWrite();
    final etichette = rubrica && dentro && !guasto
        ? (
            ab.currentAbTags.toList(),
            ab.selectedTags.toList(),
            ab.addressbooks.isNotEmpty
          )
        : null;
    if (ab.sortTags.value) etichette?.$1.sort();
    ab.current.tagColors.length;
    u.minutiFree.value;

    final g = gFFI.groupModel;
    final gruppo = r == PeerTabIndex.group && dentro && !cerca && !guasto;
    // «I miei computer» possono essere anche di altri: si sceglie di chi
    final diAltri = gruppo && g.users.length + g.deviceGroups.length > 1;
    final nonCaricati = gruppo && g.groupLoadError.value.isNotEmpty ||
        rubrica && dentro && !guasto && ab.abPullError.value.isNotEmpty;

    // uno alla volta: quello della raccolta aperta passa avanti
    var avviso = widget.avviso;
    if (nonCaricati ||
        rubrica &&
            dentro &&
            !guasto &&
            ab.currentAbPushError.value.isNotEmpty) {
      avviso = Striscia(
          icona: 'avviso',
          testo: translate(rubrica
              ? 'The address book cannot be updated.'
              : 'The list cannot be updated.'),
          pulsante: translate('Retry'),
          vai: () {
            // con la rubrica unica dei server vecchi non si azzera da solo
            ab.currentAbPushError.value = '';
            _apri(r, daCapo: true);
          });
    }
    sottoMessaggi = _scelti == null ? 12 : 84;

    return LayoutBuilder(builder: (context, spazio) {
      final w = spazio.maxWidth;
      final lato = w >= 700 ? 24.0 : 16.0;
      final fondo = _scelti != null ? 92.0 : (w >= 700 ? 32.0 : 24.0);
      final corpoNome = w >= 900 ? 17.0 : (w >= 480 ? 16.5 : 15.5);

      Widget pc(Peer p, Widget Function(bool? acceso, bool? scelto) fai) =>
          _InVista(
              key: ValueKey('${r.name}${p.id}'),
              id: p.id,
              accesi: _accesi,
              child: fai(
                  ignoto || !(p.online || _accesi.noto(p.id)) ? null : p.online,
                  _scelti?.contains(p.id)));

      Widget elenco;
      if (l.isEmpty) {
        elenco = SliverLayoutBuilder(
            builder: (context, s) => SliverToBoxAdapter(
                child: aspetta
                    ? const Batte(ms: 450, figlio: Spenti())
                    : _vuoto(
                        r,
                        cerca,
                        dentro,
                        fuori,
                        senza || guasto,
                        etichette?.$2.isNotEmpty ?? false,
                        diAltri || nonCaricati,
                        // quello che resta sotto, senza scorrere
                        s.viewportMainAxisExtent - s.precedingScrollExtent)));
      } else if (vistaElenco) {
        final colonne = Colonne(w);
        elenco = SliverMainAxisGroup(slivers: [
          SliverToBoxAdapter(child: _colonne(c, colonne)),
          SliverFixedExtentList.builder(
              itemExtent: 56,
              itemCount: l.length,
              itemBuilder: (context, i) => pc(
                  l[i],
                  (acceso, scelto) => Riga(l[i],
                      acceso: acceso,
                      scelto: scelto,
                      vai: () => _tocca(l[i], l),
                      menu: (dove) => _menuComputer(l[i], dove),
                      pallini: rubrica,
                      nota: rubrica || (r == PeerTabIndex.group && !cerca),
                      corpoNome: corpoNome,
                      colonne: colonne)))
        ]);
      } else {
        final largo = w - lato * 2;
        final (minimo, tra, sotto) = w >= 900
            ? (212.0, 18.0, 24.0)
            : w >= 480
                ? (200.0, 16.0, 20.0)
                : (largo / 2 - 6, 12.0, 18.0);
        final n = max(1, ((largo + tra) / (minimo + tra)).floor());
        final colonna = (largo - tra * (n - 1)) / n;
        elenco = SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: n,
                mainAxisSpacing: sotto,
                crossAxisSpacing: tra,
                mainAxisExtent: colonna / 1.6 + Riquadro.sotto(corpoNome)),
            itemCount: l.length,
            itemBuilder: (context, i) => pc(
                l[i],
                (acceso, scelto) => Riquadro(l[i],
                    acceso: acceso,
                    scelto: scelto,
                    vai: () => _tocca(l[i], l),
                    menu: (dove) => _menuComputer(l[i], dove),
                    pallini: rubrica,
                    corpoNome: corpoNome)));
      }

      return CallbackShortcuts(
          bindings: {
            if (_scelti != null)
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  setState(() => _scelti = null)
          },
          child: Stack(children: [
            CustomScrollView(controller: _scorri, slivers: [
              SliverPadding(
                  padding: EdgeInsets.fromLTRB(lato, w >= 700 ? 4 : 0, lato, 0),
                  sliver: SliverToBoxAdapter(
                      child: Column(children: [
                    if (avviso != null) avviso,
                    DueMeta(
                        finestra: w,
                        rete: rete,
                        permessi: widget.permessi,
                        fissa: _fissa,
                        fuori: fuori,
                        campo: _campo,
                        fuoco: _fuoco,
                        invita: widget.invita,
                        scegliPassword: bind.isDisableSettings()
                            ? null
                            : () => DesktopSettingPage.switch2page(
                                SettingsTabKey.safety),
                        riaccendi: () async {
                          await start_service(true);
                          if (!mainGetBoolOptionSync(kOptionStopService)) {
                            dici(translate('Now you can receive connections'));
                          }
                        },
                        vai: _dalCampo,
                        modi: _altriModi,
                        accedi: loginDialog,
                        crea: () => launchUrl(Uri.parse(_urlRegistrati)))
                  ]))),
              SliverPersistentHeader(
                  pinned: true,
                  delegate: _Fissa(
                      w >= 700 ? 62 : 58,
                      _testata(
                          context,
                          c,
                          w,
                          lato,
                          scrive &&
                              !bind.isDisableAb() &&
                              !bind.isDisableAccount()))),
              if (etichette != null || diAltri)
                SliverToBoxAdapter(
                    child: Padding(
                        padding: EdgeInsets.fromLTRB(lato, 6, lato, 12),
                        child: etichette == null
                            ? _diChi()
                            : _pastiglie(etichette.$1, etichette.$2))),
              SliverPadding(
                  padding: EdgeInsets.fromLTRB(lato, 6, lato, fondo),
                  sliver:
                      SliverOpacity(opacity: _carica ? .55 : 1, sliver: elenco))
            ]),
            if (_scelti != null) _barraScelti(c, w, l, r, cerca, dentro)
          ]));
    });
  }

  /// Raccolte a sinistra, comandi a destra. Se non ci stanno, le raccolte
  /// diventano un menu e i comandi perdono le parole: niente resta nascosto.
  Widget _testata(
      BuildContext context, Colori c, double w, double lato, bool aggiungi) {
    final corpo = w >= 900 ? 18.0 : 17.0, tra = w >= 900 ? 22.0 : 18.0;
    TextStyle stile(bool si) => bricolage(corpo,
        peso: w600, alto: 1, stretto: -.01, colore: si ? c.t : c.t2);
    final raccolte = _raccolte;
    final nomi = raccolte.map(_nomeRaccolta).toList();
    final vista = translate('View mode'), piu = translate('Add');
    double comando(String t) => larghezza(t, inter(14, peso: w600)) + 52;
    final comandi = comando(vista) + (aggiungi ? comando(piu) + 4 : 0);
    final voci = nomi.fold(0.0, (x, n) => x + larghezza(n, stile(true))) +
        tra * (nomi.length - 1);
    final largo = w - lato * 2;
    final inFila = w >= 760 && voci + 16 + comandi <= largo;
    final corrente = translate(_cerca ? 'Results' : nomiRaccolte[_raccolta]!);
    final menu = larghezza(corrente, inter(15, peso: w600)) + 53;
    final parole = (inFila ? voci : menu) + 8 + comandi <= largo;

    Widget premi(String testo, String icona, void Function(Rect) vai) =>
        Builder(
            builder: (context) => Pulsante(parole ? testo : '',
                icona: icona,
                tono: Tono.testo,
                colore: c.t,
                alto: 36,
                lati: EdgeInsets.symmetric(horizontal: parole ? 12 : 8),
                raggio: 11,
                dire: testo,
                aiuto: parole ? null : testo,
                vai: () => vai(rettangolo(context))));

    return Container(
        color: c.bg,
        padding: EdgeInsets.fromLTRB(
            lato, w >= 700 ? 18 : 16, lato, w >= 700 ? 8 : 6),
        child: Row(children: [
          if (inFila) ...[
            for (final (i, r) in raccolte.indexed) ...[
              if (i > 0) SizedBox(width: tra),
              Tocco(
                  vai: () => _apri(r),
                  scelto: !_cerca && r == _raccolta,
                  raggio: 8,
                  preme: false,
                  figlio: (context, sopra, _) {
                    final si = !_cerca && r == _raccolta;
                    return SizedBox(
                        height: 36,
                        child: Stack(children: [
                          Align(
                              widthFactor: 1,
                              child: Text(nomi[i],
                                  maxLines: 1, style: stile(si || sopra))),
                          if (si)
                            Positioned(
                                left: 0,
                                right: 0,
                                bottom: 1,
                                child: Container(
                                    height: 2.5,
                                    decoration: BoxDecoration(
                                        color: Colori.v,
                                        borderRadius:
                                            BorderRadius.circular(2))))
                        ]));
                  })
            ],
            const Spacer()
          ] else
            Expanded(
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Builder(
                        builder: (context) => Pulsante(corrente,
                            dopo: 'giu',
                            alto: 36,
                            corpo: 15,
                            raggio: 11,
                            lati: const EdgeInsetsDirectional.only(
                                start: 14, end: 9),
                            vai: () => _menuRaccolte(rettangolo(context)))))),
          premi(vista, 'vista', _menuVista),
          if (aggiungi) ...[
            const SizedBox(width: 4),
            premi(piu, 'piu', (_) async {
              if (!gFFI.userModel.isLogin) {
                await loginDialog();
                if (!mounted || !gFFI.userModel.isLogin) return;
              }
              // rubrica che non si è caricata: lì si vede perché, con «Riprova»
              if (rubricheAperte().isEmpty) {
                return _apri(PeerTabIndex.ab, daCapo: true);
              }
              final rubrica = _raccolta == PeerTabIndex.ab;
              nuovoComputer(
                  etichette: rubrica
                      ? gFFI.abModel.selectedTags
                          .where((t) => t != kUntagged)
                          .toList()
                      : const [],
                  poi: () => _apri(PeerTabIndex.ab));
            })
          ]
        ]));
  }

  Widget _pastiglie(List<String> tutte, List<String> scelte) {
    final ab = gFFI.abModel;
    void tocca(String t) {
      final l = ab.selectedTags;
      if (l.contains(t)) {
        l.remove(t);
      } else if (t == kUntagged) {
        l.value = [t];
      } else {
        l.value = [...l.where((x) => x != kUntagged), t];
      }
    }

    final voci = <Widget>[
      Pastiglia(translate('All'),
          scelta: scelte.isEmpty, vai: ab.unsetSelectedTags),
      if (tutte.isNotEmpty) ...[
        for (final t in tutte)
          Pastiglia(t,
              colore: ab.getCurrentAbTagColor(t),
              scelta: scelte.contains(t),
              destro:
                  ab.current.canWrite() ? () => etichetta(vecchia: t) : null,
              vai: () => tocca(t)),
        Pastiglia(translate('Without tags'),
            scelta: scelte.contains(kUntagged), vai: () => tocca(kUntagged))
      ]
    ];
    return Wrap(spacing: 7, runSpacing: 7, children: [
      ...voci.take(voci.length - 1),
      // i tre puntini vanno a capo insieme all'ultima pastiglia
      Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: voci.last),
        const SizedBox(width: 7),
        Builder(
            builder: (context) => PulsanteIcona('punti',
                lato: 32,
                dire: translate('Address book options'),
                vai: () => _menuRubrica(rettangolo(context))))
      ])
    ]);
  }

  /// In «I miei computer», di chi mostrarli: di tutti, di una persona o di un
  /// gruppo. Un menu, e non pastiglie, perché possono essere tanti.
  Widget _diChi() {
    final g = gFFI.groupModel, io = gFFI.userModel.userName.value;
    final nome = g.selectedAccessibleItemName, gruppo = g.isSelectedDeviceGroup;
    void scegli(String n, {bool diGruppo = false}) {
      gruppo.value = diGruppo;
      nome.value = n;
      setState(() => _scelti = null);
    }

    final chi =
        g.users.firstWhereOrNull((u) => !gruppo.value && u.name == nome.value);
    final testo = nome.value.isEmpty
        ? translate("Everyone's computers")
        : gruppo.value
            ? '${translate('Group')} ${nome.value}'
            : traduci('Computers of {}', chi?.displayNameOrName ?? nome.value);
    return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Builder(
            builder: (context) => Pulsante(testo,
                dopo: 'giu',
                alto: 34,
                raggio: 11,
                lati: const EdgeInsetsDirectional.only(start: 14, end: 9),
                vai: () => apriMenu(
                    context,
                    rettangolo(context),
                    () => [
                          Voce(translate("Everyone's computers"),
                              scelta: nome.value.isEmpty,
                              vai: () => scegli('')),
                          if (g.deviceGroups.isNotEmpty) ...[
                            Voce.linea,
                            Voce(translate('Groups'))
                          ],
                          for (final d in g.deviceGroups)
                            Voce(d.name,
                                scelta: gruppo.value && nome.value == d.name,
                                vai: () => scegli(d.name, diGruppo: true)),
                          if (g.users.isNotEmpty) ...[
                            Voce.linea,
                            Voce(translate('People'))
                          ],
                          for (final u in g.users)
                            Voce(u.displayNameOrName,
                                // due persone possono chiamarsi uguale
                                fine: u.name == io
                                    ? translate('Me')
                                    : u.displayNameOrName == u.name
                                        ? null
                                        : '@${u.name}',
                                scelta: !gruppo.value && nome.value == u.name,
                                vai: () => scegli(u.name))
                        ]))));
  }

  Widget _colonne(Colori c, Colonne colonne) {
    Widget t(String s) => Text(translate(s),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: inter(12.5, peso: w600, colore: c.t2));
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ExcludeSemantics(
            child: colonne.riga(
                t('Name'), t('ID'), t('User'), t('Status'), null)));
  }

  Widget _vuoto(PeerTabIndex r, bool cerca, bool dentro, bool fuori, bool senza,
      bool filtro, bool altri, double posto) {
    final conAccount = r == PeerTabIndex.ab || r == PeerTabIndex.group;
    final u = gFFI.userModel;
    final (
      String testo,
      String sotto,
      String? pulsante,
      VoidCallback? vai
    ) = cerca
        ? eUnId(_testo)
            ? (
                'A new computer',
                traduci('Press Connect to reach {}.', idIntero(trimID(_testo))),
                null,
                null
              )
            : (
                'No computer found',
                'If it is a new ID, type all of it and press Connect.',
                null,
                null
              )
        : conAccount && !dentro
            ? (
                'Your computers, wherever you are',
                'Log in with your account to find them here.',
                'Login',
                loginDialog
              )
            : senza
                ? (
                    'I cannot connect',
                    u.networkErrorFromServer.value && conAccount
                        ? u.networkError.value
                        : 'Check the Internet connection: I will keep trying.',
                    'Retry',
                    _riprova
                  )
                : fuori
                    ? (
                        'Do you need help?',
                        'You do not need an account for that: send the invite above to whoever helps you.',
                        null,
                        null
                      )
                    : filtro
                        ? (
                            'No computers here',
                            'Try another tag.',
                            'Show all',
                            gFFI.abModel.unsetSelectedTags
                          )
                        : switch (r) {
                            PeerTabIndex.recent => (
                                'Start your first connection above',
                                'Type the ID of the other computer. Next time you will find it here.',
                                null,
                                null
                              ),
                            PeerTabIndex.fav => (
                                'Keep the ones you use most here',
                                'Open the three dots of a computer and choose Add to Favorites.',
                                null,
                                null
                              ),
                            PeerTabIndex.lan => (
                                'No computers on this network',
                                'They show up here by themselves, if they have RustDesk open.',
                                null,
                                null
                              ),
                            // di quella persona, o non si sono caricati
                            PeerTabIndex.ab ||
                            PeerTabIndex.group when altri =>
                              ('No computers here', '', null, null),
                            PeerTabIndex.ab => (
                                'There is nothing here yet',
                                'You will find the computers you add wherever you log in.',
                                gFFI.abModel.current.canWrite()
                                    ? 'Add a computer'
                                    : null,
                                nuovoComputer
                              ),
                            PeerTabIndex.group => (
                                'For now there is only this one',
                                'Log in with the same account on another computer and you will find it here.',
                                null,
                                null
                              )
                          };
    return Vuoto(
        testo: translate(testo),
        sotto: translate(sotto),
        pulsante: pulsante == null ? null : translate(pulsante),
        vai: vai,
        // gli schermi solo se il resto si vede tutto
        schermi: !cerca && posto > (pulsante == null ? 242 : 302),
        aria: posto < (pulsante == null ? 90 : 150) ? 4 : 28);
  }

  Future<void> _riprova() async {
    gFFI.userModel.refreshCurrentUser();
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;
    if (stateGlobal.svcStatus.value == SvcStatus.notReady ||
        gFFI.userModel.networkError.isNotEmpty) {
      dici(translate('Nothing yet: check the Wi-Fi or the cable'), bene: false);
    }
  }

  Widget _barraScelti(Colori c, double w, List<Peer> l, PeerTabIndex r,
      bool cerca, bool dentro) {
    // quelli che si vedono: un filtro può averne nascosti altri
    final pc = l.where((p) => _scelti!.contains(p.id)).toList();
    final ids = [for (final p in pc) p.id];
    VoidCallback? poi(VoidCallback f) => ids.isEmpty
        ? null
        : () {
            setState(() => _scelti = null);
            f();
          };

    // cercando, le azioni della raccolta aperta valgono se sono tutti anche lì
    final qui = pc.every((p) => _qui(p) != null);
    final rubrica = r == PeerTabIndex.ab && qui;
    final preferiti = r == PeerTabIndex.fav && qui;
    final voci = [
      (
        'spunte',
        'All of them',
        'Select all of them',
        () => setState(() => _scelti = {for (final p in l) p.id})
      ),
      if (!rubrica && !preferiti && (cerca || r != PeerTabIndex.group))
        (
          'stella',
          'Favorites',
          'Add to Favorites',
          ids.every(_preferibile) ? poi(() => _preferiti(ids, true)) : null
        ),
      if (dentro &&
          !bind.isDisableAb() &&
          rubricheAperte(altrove: rubrica).isNotEmpty)
        (
          'rubrica',
          'Address book',
          rubrica ? 'Add to another address book' : 'Add to address book',
          poi(() => inRubrica(pc, altrove: rubrica))
        ),
      if (rubrica && gFFI.abModel.current.canWrite())
        ('tag', 'Tags', 'Tags', poi(() => scegliEtichette(pc))),
      if (preferiti)
        (
          'cestino',
          'Remove',
          'Remove from Favorites',
          poi(() => _preferiti(ids, false))
        )
      else if (qui &&
          _parole.containsKey(r) &&
          (!rubrica || gFFI.abModel.current.canWrite()))
        (
          'cestino',
          'Remove',
          'Remove the selected ones',
          poi(() => _togli(ids))
        )
    ];
    final quanti = translate('Selected: {${ids.length}}');
    final fine = translate('Finish');
    final stile = inter(14, peso: w600);
    final intera =
        voci.fold(0.0, (x, v) => x + larghezza(translate(v.$2), stile) + 54) +
                larghezza(quanti, stile) +
                larghezza(fine, stile) +
                80 <=
            w - 24;
    return Positioned(
        left: 12,
        right: 12,
        bottom: 18,
        child: Center(
            child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: c.mio,
                    borderRadius: BorderRadius.circular(17),
                    boxShadow: [
                      BoxShadow(
                          color: c.ombra,
                          blurRadius: 50,
                          offset: const Offset(0, 18))
                    ]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Padding(
                      padding:
                          const EdgeInsetsDirectional.only(start: 12, end: 10),
                      child: Semantics(
                          liveRegion: true,
                          child: Text(quanti,
                              style: inter(14, peso: w700, colore: c.mt)))),
                  for (final (icona, testo, dire, vai) in voci) ...[
                    Pulsante(intera ? translate(testo) : '',
                        icona: icona,
                        tono: Tono.testo,
                        alto: 38,
                        lati: const EdgeInsets.symmetric(horizontal: 12),
                        fondo: c.mp.withOpacity(0),
                        sopra: c.mp,
                        colore: c.mt,
                        coloreFuoco: c.mv,
                        dire: translate(dire),
                        aiuto: intera ? null : translate(dire),
                        vai: vai),
                    const SizedBox(width: 2)
                  ],
                  const SizedBox(width: 4),
                  Pulsante(fine,
                      tono: Tono.verde,
                      alto: 38,
                      lati: const EdgeInsets.symmetric(horizontal: 16),
                      coloreFuoco: c.mv,
                      // così Esc arriva qui anche a chi usa solo il mouse
                      autofocus: true,
                      vai: () => setState(() => _scelti = null))
                ]))));
  }
}

/// Tre schermi spenti che sfumano: qui non c'è niente.
class Spenti extends StatelessWidget {
  const Spenti({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Row(children: [
                for (final (i, o) in [1.0, .6, .3].indexed) ...[
                  if (i > 0) const SizedBox(width: 16),
                  Expanded(
                      child: Opacity(opacity: o, child: const Schermo(null)))
                ]
              ]))));
}

class Vuoto extends StatelessWidget {
  const Vuoto(
      {Key? key,
      required this.testo,
      required this.sotto,
      this.pulsante,
      this.vai,
      this.schermi = true,
      this.aria = 28})
      : super(key: key);
  final String testo, sotto;
  final String? pulsante;
  final VoidCallback? vai;
  final bool schermi;

  /// Quanto resta vuoto sopra il testo, senza gli schermi.
  final double aria;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Column(children: [
      if (schermi) const Spenti() else SizedBox(height: aria),
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 44),
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: LayoutBuilder(builder: (context, spazio) {
                final titolo =
                    bricolage(22, alto: 1.3, stretto: -.01, colore: c.t);
                final sua = inter(14, colore: c.t2);
                return Column(children: [
                  Text(inDueRighe(testo, titolo, spazio.maxWidth),
                      textAlign: TextAlign.center, style: titolo),
                  const SizedBox(height: 6),
                  if (sotto.isNotEmpty)
                    Text(inDueRighe(sotto, sua, spazio.maxWidth),
                        textAlign: TextAlign.center, style: sua),
                  if (pulsante != null) ...[
                    const SizedBox(height: 18),
                    Pulsante(pulsante!, tono: Tono.verde, vai: vai)
                  ]
                ]);
              })))
    ]);
  }
}

class _Fissa extends SliverPersistentHeaderDelegate {
  const _Fissa(this.alta, this.figlio);
  final double alta;
  final Widget figlio;

  @override
  double get minExtent => alta;
  @override
  double get maxExtent => alta;
  @override
  Widget build(BuildContext context, double giu, bool sopra) =>
      SizedBox.expand(child: figlio);
  @override
  bool shouldRebuild(_Fissa prima) => true;
}

/// Chiede quali computer in vista sono accesi. Come l'elenco di prima
/// (_PeersViewState): appena cambia quello che si vede, poi ogni 20 secondi per
/// tre volte (ogni 6, senza limite, col server proprio); a finestra non attiva
/// si ferma.
class _Accesi with WindowListener {
  _Accesi(this._cambiato) {
    windowManager.addListener(this);
    // finché non arriva la prima risposta, lo stato non si sa
    platformFFI.registerEventHandler(_evento, 'casa', (evt) async {
      final prima = _noti.length;
      for (final k in ['onlines', 'offlines']) {
        _noti.addAll('${evt[k] ?? ''}'.split(',').where((x) => x.isNotEmpty));
      }
      if (_noti.length != prima) _cambiato();
    });
    () async {
      _pubblico = await bind.mainIsUsingPublicServer();
      if (_chiuso) return;
      _ogni = Timer.periodic(Duration(seconds: _pubblico ? 20 : 6), (_) {
        if (_davanti && (!_pubblico || _volte++ < 3)) _chiedi();
      });
    }();
  }

  static const _evento = 'callback_query_onlines';
  final VoidCallback _cambiato;
  final _vista = <String, int>{};
  final _noti = <String>{};
  Timer? _ogni, _presto;
  bool _pubblico = true, _davanti = true, _chiuso = false;
  int _volte = 0;
  DateTime _ripresa = DateTime(0);

  bool noto(String id) => _noti.contains(id);

  void vede(String id) {
    _vista[id] = (_vista[id] ?? 0) + 1;
    // un computer nuovo si chiede quasi subito; insieme a quelli che arrivano con lui
    if (!noto(id)) {
      _presto?.cancel();
      _presto = Timer(const Duration(milliseconds: 60), subito);
    } else if (_presto == null || !_presto!.isActive) {
      _presto = Timer(const Duration(seconds: 1), subito);
    }
  }

  void lascia(String id) {
    final n = (_vista[id] ?? 1) - 1;
    n > 0 ? _vista[id] = n : _vista.remove(id);
  }

  void subito() {
    _volte = 0;
    _chiedi();
  }

  void _chiedi() {
    if (_vista.isNotEmpty && !_chiuso) {
      bind.queryOnlines(ids: _vista.keys.toList(growable: false));
    }
  }

  void chiudi() {
    _chiuso = true;
    _ogni?.cancel();
    _presto?.cancel();
    windowManager.removeListener(this);
    platformFFI.unregisterEventHandler(_evento, 'casa');
  }

  @override
  void onWindowFocus() {
    _volte = 0;
    _davanti = true;
  }

  @override
  void onWindowBlur() {
    // su Windows, ripristinando la finestra, arriva anche un falso "blur"
    if (isWindows && DateTime.now().difference(_ripresa).inMilliseconds < 300) {
      return;
    }
    _davanti = false;
  }

  @override
  void onWindowRestore() {
    if (!isWindows) return;
    _ripresa = DateTime.now();
    onWindowFocus();
  }
}

class _InVista extends StatefulWidget {
  const _InVista(
      {Key? key, required this.id, required this.accesi, required this.child})
      : super(key: key);
  final String id;
  final _Accesi accesi;
  final Widget child;

  @override
  State<_InVista> createState() => _InVistaState();
}

class _InVistaState extends State<_InVista> {
  @override
  void initState() {
    super.initState();
    widget.accesi.vede(widget.id);
  }

  @override
  void dispose() {
    widget.accesi.lascia(widget.id);
    super.dispose();
  }

  // con Tab: il computer, i suoi tre puntini, poi il computer dopo
  @override
  Widget build(BuildContext context) =>
      FocusTraversalGroup(child: widget.child);
}
