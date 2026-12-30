import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/kb_layout_type_chooser.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart'
    show ScreenAdjustor;
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/scale.dart';
import 'package:window_size/window_size.dart' as window_size;

import 'menu.dart';
import 'schede.dart';

/// Quello che la barra di un collegamento sa e fa. Le condizioni di ogni voce
/// sono quelle della barra di prima (toolbar.dart, remote_toolbar.dart): qui
/// si decide quando rileggerle e come dire che è andata.
class ComandiSessione extends ChangeNotifier {
  ComandiSessione(this.context, this.id, this.ffi) {
    modello.addListener(_cambiato);
    _ascolti = [
      PrivacyModeState.find(id).listen((_) => _ricarica()),
      BlockInputState.find(id).listen((_) => _ricarica()),
      CurrentDisplayState.find(id).listen((_) => _ricarica()),
      ffi.canvasModel.imageOverflow.listen((_) => _ricarica()),
      ffi.dialogManager.mobileActionsOverlayVisible
          .listen((_) => notifyListeners())
    ];
    carica();
  }

  /// Della barra, non del menu: quando un'azione parte il menu è già chiuso.
  final BuildContext context;
  final String id;
  final FFI ffi;

  late final List<StreamSubscription> _ascolti;
  bool _chiuso = false;

  FfiModel get modello => ffi.ffiModel;
  PeerInfo get pi => modello.pi;

  /// Un collegamento normale, non solo la telecamera.
  bool get normale => ffi.connType == ConnType.defaultConn;
  bool get guarda => modello.viewOnly;
  String get nome => nomeScheda(id, ffi);

  @override
  void notifyListeners() {
    if (!_chiuso) super.notifyListeners();
  }

  @override
  void dispose() {
    _chiuso = true;
    modello.removeListener(_cambiato);
    for (final a in _ascolti) {
      a.cancel();
    }
    _fra?.cancel();
    for (final t in _attese.values) {
      t.cancel();
    }
    super.dispose();
  }

  // Le scelte di adesso. Il menu le mostra tutte insieme, quindi si leggono
  // tutte insieme: all'inizio, quando qualcosa cambia, quando il menu si apre.

  Timer? _fra;
  int _giro = 0;
  Future<void>? _lettura;

  List<TRadioMenu<String>> _codec = [];
  List<TToggleMenu> _interruttori = [];
  String stile = '', scorrimento = '', qualita = '', modo = kKeyMapMode;
  int bordo = 100, scala = 100;
  double _nitidezza = kDefaultQuality, _fps = kDefaultFps;
  bool adattabile = false, _pubblico = false;
  (int, int)? _mio;

  void _cambiato() {
    // la conferma di un blocco chiesto da qui
    if (_blocco != null && modello.inputBlocked == _blocco) {
      dici(translate(_blocco!
          ? 'Whoever is there cannot use mouse and keyboard'
          : 'Whoever is there can use mouse and keyboard again'));
      _blocco = null;
    }
    _ricarica();
  }

  void _ricarica() {
    _fra?.cancel();
    _fra = Timer(const Duration(milliseconds: 100), carica);
  }

  /// Finisce quando le scelte sono quelle dell'ultima lettura cominciata.
  Future<void> carica() async {
    if (!_chiuso) await (_lettura = _leggi());
  }

  Future<void> _leggi() async {
    final giro = ++_giro, s = ffi.sessionId;
    // se una cosa non si riesce a leggere, le altre ci sono lo stesso
    Future<T> o<T>(Future<T> f, T prima) => f.catchError((e) {
          debugPrint('Barra: $e');
          return prima;
        });
    final stile = await o(
        bind.sessionGetViewStyle(sessionId: s).then((v) => v ?? ''),
        this.stile);
    final scorrimento = await o(
        bind.sessionGetScrollStyle(sessionId: s).then((v) => v ?? ''),
        this.scorrimento);
    final bordo = await o(
        bind
            .sessionGetEdgeScrollEdgeThickness(sessionId: s)
            .then((v) => v ?? 100),
        this.bordo);
    final scala = await o(getSessionCustomScalePercent(s), this.scala);
    final qualita = await o(
        bind.sessionGetImageQuality(sessionId: s).then((v) => v ?? ''),
        this.qualita);
    final nitidezza = await o(
        bind
            .sessionGetCustomImageQuality(sessionId: s)
            .then((v) => (v?.firstOrNull ?? kDefaultQuality).toDouble()),
        _nitidezza);
    final fps = await o(
        bind
            .sessionGetOption(sessionId: s, arg: 'custom-fps')
            .then((v) => double.tryParse(v ?? '') ?? kDefaultFps),
        _fps);
    final pubblico = await o(bind.mainIsUsingPublicServer(), _pubblico);
    final modo = await o(
        bind
            .sessionGetKeyboardMode(sessionId: s)
            .then((v) => v ?? kKeyLegacyMode),
        this.modo);
    final codec = await o(toolbarCodec(context, id, ffi), _codec);
    final interruttori = [
      ...await o(toolbarDisplayToggle(context, id, ffi), const <TToggleMenu>[]),
      if (normale)
        ...await o(toolbarCursor(context, id, ffi), const <TToggleMenu>[])
    ];
    final adattabile = await o(_finestra.isWindowCanBeAdjusted(), false);
    final mio = await o(_mioSchermo(), _mio);
    if (_chiuso) return;
    // intanto ne è cominciata un'altra: vale quella
    if (giro != _giro) return _lettura;
    this
      ..stile = stile
      ..scorrimento = scorrimento
      ..bordo = bordo
      ..scala = scala
      ..qualita = qualita
      .._nitidezza = nitidezza
      .._fps = fps
      .._pubblico = pubblico
      ..modo = modo
      .._codec = codec
      .._interruttori = interruttori
      ..adattabile = adattabile
      .._mio = mio;
    notifyListeners();
  }

  /// Il menu si sta aprendo.
  void apre() {
    // un cursore lasciato a metà da un menu chiuso da solo
    _scelte.removeWhere((chiave, _) => !_attese.containsKey(chiave));
    carica();
  }

  // Quello che si è appena scelto si vede subito, anche se il computer di là
  // risponde dopo; passato un po', vale quello che c'è davvero.

  final _scelte = <String, Object>{};
  final _attese = <String, Timer>{};

  T ora<T>(String chiave, T letto) => _scelte[chiave] as T? ?? letto;

  /// Mentre si scorre un cursore: resta finché non lo si lascia.
  void tieni(String chiave, Object valore) {
    _attese.remove(chiave)?.cancel();
    _scelte[chiave] = valore;
    notifyListeners();
  }

  void mostra(String chiave, Object valore, {int ms = 400}) {
    if (_chiuso) return;
    tieni(chiave, valore);
    late final Timer t;
    t = Timer(Duration(milliseconds: ms), () async {
      await carica();
      if (_chiuso || _attese[chiave] != t) return;
      _attese.remove(chiave);
      _scelte.remove(chiave);
      notifyListeners();
    });
    _attese[chiave] = t;
  }

  /// Gli interruttori che valgono qui, con il nome che hanno in toolbar.dart.
  Map<String, TToggleMenu> get interruttori => {
        for (final t in [
          ..._interruttori,
          if (normale) ...toolbarKeyboardToggles(ffi)
        ])
          t.nome ?? t.actionId!: t
      };

  // Usare o solo guardare

  bool get conModo => normale && modello.keyboard;

  /// Chi è lì non fa usare mouse e tastiera.
  bool get soloGuarda => normale && !modello.keyboard;

  Future<bool?> _opzione(String nome) async {
    await bind.sessionToggleOption(sessionId: ffi.sessionId, value: nome);
    return _leggiOpzione(nome);
  }

  Future<bool?> _leggiOpzione(String nome) =>
      bind.sessionGetToggleOption(sessionId: ffi.sessionId, arg: nome);

  /// null con le versioni che non lo sanno fare.
  void Function(bool)? get scegliGuarda => versionCmp(pi.version, '1.2.0') < 0
      ? null
      : (v) async {
          modello.setViewOnly(id, await _opzione(kOptionToggleViewOnly) ?? v);
          modello.setShowMyCursor(
              await _leggiOpzione(kOptionToggleShowMyCursor) ?? v);
          notifyListeners();
        };

  bool get conMioPuntatore => const [
        kPeerPlatformWindows,
        kPeerPlatformMacOS,
        kPeerPlatformLinux
      ].contains(pi.platform);

  Future<void> mostraMioPuntatore(bool v) async {
    final si = await _opzione(kOptionToggleShowMyCursor) ?? v;
    modello.setShowMyCursor(si);
    // indicare va insieme a guardare: mouse e tastiera restano di chi è lì
    if (si && !guarda) {
      modello.setViewOnly(id, await _opzione(kOptionToggleViewOnly) ?? v);
    }
    notifyListeners();
  }

  // Schermi dell'altro computer, o le sue telecamere

  bool get piuSchermi =>
      (_oscurato.isEmpty || allowDisplaySwitchInPrivacyMode(pi, _oscurato)) &&
      pi.displaysCount.value > 1;

  int get schermo => CurrentDisplayState.find(id).value;

  /// Numero e nome; per ultimo tutti insieme, se si può.
  List<(int, String)> get schermi => [
        for (var i = 0; i < pi.displays.length; i++) (i, nomeSchermo(i)),
        if (pi.isSupportMultiDisplay && pi.displays.length > 1)
          (kAllDisplayValue, nomeSchermo(kAllDisplayValue))
      ];

  String nomeSchermo(int i) => i == kAllDisplayValue
      ? translate(normale ? 'All' : 'All cameras')
      : (normale
          ? traduci('#{} monitor', i + 1)
          : '${translate('Camera')} ${i + 1}');

  bool get finestreSeparate =>
      pi.isSupportMultiDisplay &&
      bind.sessionGetDisplaysAsIndividualWindows(sessionId: ffi.sessionId) ==
          'Y';

  void cambiaFinestreSeparate() {
    final v = !ora('separate', finestreSeparate);
    mostra('separate', v);
    bind.sessionSetDisplaysAsIndividualWindows(
        sessionId: ffi.sessionId, value: v ? 'Y' : 'N');
  }

  /// [seguimi] falso dai pulsanti della barra: il puntatore di là resta dov'è.
  void vaiASchermo(int i, {bool seguimi = true}) {
    if (i == schermo) return;
    if (finestreSeparate) {
      openMonitorInNewTabOrWindow(i, ffi.id, pi);
    } else {
      openMonitorInTheSameTab(i, ffi, pi, updateCursorPos: seguimi);
    }
  }

  /// «1/2», per il pulsante che passa allo schermo dopo.
  String get quale {
    final n = pi.displays.length;
    return '${schermo >= 0 && schermo < n ? schermo + 1 : '*'}/$n';
  }

  void schermoDopo() {
    final n = pi.displays.length;
    if (n < 2) return;
    vaiASchermo((schermo >= 0 && schermo < n ? schermo + 1 : 0) % n,
        seguimi: false);
  }

  // Dimensione e scorrimento

  Future<void> scegliStile(String v) async {
    mostra('stile', v);
    await bind.sessionSetViewStyle(sessionId: ffi.sessionId, value: v);
    await ffi.canvasModel.updateViewStyle();
  }

  Future<void> scegliScala(int v) async {
    final s = ffi.sessionId;
    mostra('scala', v.toDouble());
    await bind.sessionSetFlutterOption(
        sessionId: s, k: kCustomScalePercentKey, v: '$v');
    await scegliStile(kRemoteViewStyleCustom);
  }

  /// Con l'immagine intera nella finestra non c'è niente da scorrere.
  bool get scorre => ffi.canvasModel.imageOverflow.value;

  Future<void> scegliScorrimento(String v) async {
    mostra('scorrimento', v);
    await bind.sessionSetScrollStyle(sessionId: ffi.sessionId, value: v);
    await ffi.canvasModel.updateScrollStyle();
  }

  Future<void> scegliBordo(int v) async {
    mostra('bordo', v.toDouble());
    await bind.sessionSetEdgeScrollEdgeThickness(
        sessionId: ffi.sessionId, value: v);
    ffi.canvasModel.updateEdgeScrollEdgeThickness(v);
  }

  late final _finestra = ScreenAdjustor(
      id: id,
      ffi: ffi,
      cbExitFullscreen: () => stateGlobal.setFullscreen(false));

  void adattaFinestra() => _finestra.doAdjustWindow();

  // Qualità

  /// Sul server di tutti non si può chiedere di più, tranne se i due computer
  /// si parlano direttamente.
  bool get _limitato {
    bool? diretto;
    try {
      diretto =
          ConnectionTypeState.find(id).direct.value == ConnectionType.strDirect;
    } catch (_) {
      // non ancora collegato
    }
    return _pubblico && diretto != true;
  }

  bool get conFps => !_limitato && versionCmp(pi.version, '1.2.0') >= 0;
  bool get conOltre => !_limitato && versionCmp(pi.version, '1.2.2') >= 0;

  bool get oltre => conOltre && ora('oltre', _nitidezza > kMaxQuality);
  double get finoA => oltre ? kMaxMoreQuality : kMaxQuality;

  double get nitidezza {
    final v = ora('nitidezza', _nitidezza);
    return v < kMinQuality || v > (conOltre ? kMaxMoreQuality : kMaxQuality)
        ? kDefaultQuality
        : v;
  }

  double get fps {
    final v = ora('fps', _fps);
    return v < kMinFps || v > kMaxFps ? kDefaultFps : v;
  }

  Future<void> scegliQualita(String v) async {
    mostra('qualita', v);
    await bind.sessionSetImageQuality(sessionId: ffi.sessionId, value: v);
    if (v != kRemoteImageQualityCustom) return;
    // i due valori valgono da subito, anche se poi non si toccano
    await scegliNitidezza(nitidezza.round());
    if (conFps) await scegliFps(fps.round());
  }

  Future<void> scegliNitidezza(int v) async {
    mostra('nitidezza', v.toDouble());
    await bind.sessionSetCustomImageQuality(sessionId: ffi.sessionId, value: v);
  }

  Future<void> scegliFps(int v) async {
    mostra('fps', v.toDouble());
    await bind.sessionSetCustomFps(sessionId: ffi.sessionId, fps: v);
  }

  Future<void> scegliOltre(bool v) async {
    tieni('oltre', v);
    if (!v && nitidezza > kMaxQuality) {
      await scegliNitidezza(kMaxQuality.round());
    }
  }

  /// Vuoto se di là si può usare solo quello di sempre.
  List<(String, String)> get codec =>
      [for (final v in _codec) (v.value, (v.child as Text).data!)];

  String get codecScelto => ora('codec', _codec.firstOrNull?.groupValue ?? '');

  void scegliCodec(String v) {
    mostra('codec', v);
    _codec.first.onChanged?.call(v);
  }

  // Risoluzione

  bool get conMisura =>
      normale &&
      modello.keyboard &&
      (modello.isVirtualDisplayResolution || pi.resolutions.length > 1) &&
      pi.currentDisplay != kAllDisplayValue;

  /// Uno schermo aggiunto prende qualsiasi misura.
  bool get misuraLibera => modello.isVirtualDisplayResolution;

  (int, int)? get misuraDiAdesso {
    final r = modello.rect, x = pi.scaleOfDisplay(pi.currentDisplay);
    return r == null ? null : (r.width ~/ x, r.height ~/ x);
  }

  /// Chiave, testo, larghezza, altezza. Se due sono la stessa vale la prima.
  List<(String, String, int, int)> get misure {
    final d = pi.tryGetDisplayIfNotAllDisplay(), mio = _mio;
    bool ce(int w, int h) =>
        pi.resolutions.any((e) => e.width == w && e.height == h);
    return [
      if (d != null &&
          modello.isOriginalResolutionSet &&
          ce(d.originalWidth, d.originalHeight))
        (
          'sua',
          translate('resolution_original_tip'),
          d.originalWidth,
          d.originalHeight
        ),
      if (mio != null && (misuraLibera || ce(mio.$1, mio.$2)))
        ('mia', translate('resolution_fit_local_tip'), mio.$1, mio.$2),
      for (final e in pi.resolutions)
        (
          '${e.width}x${e.height}',
          '${e.width} × ${e.height}',
          e.width,
          e.height
        )
    ];
  }

  String get misura => ora(
      'misura',
      [
        for (final m in misure)
          if ((m.$3, m.$4) == misuraDiAdesso) m.$1,
        ''
      ].first);

  Future<(int, int)?> _mioSchermo() async {
    if (bind.mainCurrentIsWayland()) {
      final r = (await window_size.getWindowInfo()).screen?.frame;
      return r == null ? null : (r.width.toInt(), r.height.toInt());
    }
    final d = bind.mainGetMainDisplay();
    if (d.isEmpty) return null;
    final Map m = jsonDecode(d);
    final w = m['w'], h = m['h'];
    return w is int && h is int ? (w, h) : null;
  }

  Future<void> scegliMisura(int w, int h, [String? chiave]) async {
    final schermo = pi.currentDisplay;
    if (schermo == kAllDisplayValue || (w, h) == misuraDiAdesso) return;
    mostra('misura', chiave ?? '${w}x$h', ms: 3000);
    await bind.sessionChangeResolution(
        sessionId: ffi.sessionId, display: schermo, width: w, height: h);
    // cambiata davvero: la finestra prende la misura nuova
    Future.delayed(const Duration(seconds: 3), () async {
      final r = modello.rect;
      if (r == null || r.width.toInt() != w || r.height.toInt() != h) return;
      if (!await _finestra.isWindowCanBeAdjusted()) return;
      if (_finestra.isFullscreen) return;
      if (await _finestra.isWindowMaximized() == false) {
        _finestra.doAdjustWindow();
      }
    });
  }

  // Schermi aggiunti, per i computer senza monitor

  bool get conAggiunti => normale && showVirtualDisplayMenu(ffi);

  /// I loro numeri; quelli di Amyuni si contano e basta.
  List<int> get aggiunti => ora(
      'aggiunti',
      pi.isRustDeskIdd
          ? pi.RustDeskVirtualDisplays
          : List.generate(pi.amyuniVirtualDisplayCount, (i) => i + 1));

  VoidCallback? get aggiungiSchermo {
    final ci = aggiunti;
    if (_oscurato.isNotEmpty || ci.length >= kMaxVirtualDisplayCount) {
      return null;
    }
    final n = [
      for (var i = 1; i <= kMaxVirtualDisplayCount; i++)
        if (!ci.contains(i)) i
    ].first;
    return () => _schermiAggiunti(n, true, [...ci, n]);
  }

  VoidCallback? get togliSchermo {
    final ci = aggiunti;
    if (_oscurato.isNotEmpty || ci.isEmpty) return null;
    final n = ci.reduce(max);
    return () => _schermiAggiunti(n, false, [...ci]..remove(n));
  }

  VoidCallback? get togliTuttiGliSchermi =>
      _oscurato.isNotEmpty || aggiunti.isEmpty
          ? null
          : () => _schermiAggiunti(kAllVirtualDisplay, false, const []);

  void _schermiAggiunti(int n, bool si, List<int> dopo) {
    bind.sessionToggleVirtualDisplay(
        sessionId: ffi.sessionId,
        index: pi.isRustDeskIdd || n == kAllVirtualDisplay ? n : 0,
        on: si);
    // quando ha finito, di là, non arriva nessun avviso
    mostra('aggiunti', dopo, ms: 3000);
  }

  // Schermo oscurato

  String get _oscurato => PrivacyModeState.find(id).value;

  /// Il modo in uso, vuoto se lo schermo si vede.
  String get oscurato => ora('oscurato', _oscurato);

  /// I modi di oscurarlo che il computer sa usare.
  List<TToggleMenu> get modiOscuro => normale &&
          (pi.features.privacyMode || _oscurato.isNotEmpty) &&
          (modello.keyboard || _oscurato.isNotEmpty)
      ? toolbarPrivacyMode(PrivacyModeState.find(id), context, id, ffi)
      : const [];

  String _comeOscurare = '';

  /// Quello in uso, quello scelto, oppure il primo.
  TToggleMenu? get modoOscuro {
    final l = modiOscuro;
    TToggleMenu? cerca(String nome) =>
        l.where((t) => t.nome == nome).firstOrNull;
    return cerca(oscurato) ?? cerca(_comeOscurare) ?? l.firstOrNull;
  }

  void oscura(TToggleMenu modo, bool si) {
    modo.onChanged?.call(si);
    // se prima bisogna passare allo Schermo 1, lo dice una finestrella
    if (ffi.dialogManager.aperto) return;
    mostra('oscurato', si ? modo.nome! : '', ms: 3000);
  }

  void scegliModoOscuro(TToggleMenu modo) {
    _comeOscurare = modo.nome!;
    oscurato.isEmpty ? notifyListeners() : oscura(modo, true);
  }

  // Tastiera

  /// I modi che vanno bene qui: stesso tasto, stessa lettera, modo semplice.
  List<String> get modi {
    bool sa(String m) =>
        bind.sessionIsKeyboardModeSupported(sessionId: ffi.sessionId, mode: m);
    // se i tasti li legge la finestra ne funziona uno solo
    final solo = !isInputSourceFlutter
        ? null
        : (sa(kKeyMapMode)
            ? kKeyMapMode
            : (sa(kKeyLegacyMode) ? kKeyLegacyMode : null));
    return [
      for (final m in const [kKeyMapMode, kKeyTranslateMode, kKeyLegacyMode])
        if ((solo == null || m == solo) &&
            sa(m) &&
            (!pi.isWayland || m == kKeyMapMode))
          m
    ];
  }

  Future<void> scegliModo(String v) async {
    mostra('modo', v);
    await bind.sessionSetKeyboardMode(sessionId: ffi.sessionId, value: v);
    await ffi.inputModel.updateKeyboardMode();
  }

  /// La forma della tastiera serve solo verso un Mac, da un altro sistema.
  bool get conForma => getLocalPlatformForKBLayoutType(pi.platform) != '';

  Future<void> scegliForma(String v) async {
    await bind.setLocalKbLayoutType(kbLayoutType: v);
    KBLayoutType.value = bind.getLocalKbLayoutType();
    notifyListeners();
  }

  /// Chi legge i tasti: chiave e testo; vuoto se non si può scegliere.
  List<(String, String)> get lettori {
    try {
      final l = [
        for (final e in jsonDecode(bind.mainSupportedInputSource()) as List)
          (
            e[0] as String,
            translate(switch (e[0]) {
              'Input source 1' => 'From the system',
              'Input source 2' => 'From the window',
              _ => e[1]
            })
          )
      ];
      return l.length < 2 ? const [] : l;
    } catch (_) {
      return const [];
    }
  }

  Future<void> scegliLettore(String v) async {
    await stateGlobal.setInputSource(ffi.sessionId, v);
    // lascia i tasti al sistema: vedi remote_page
    if (isMacOS) ffi.inputModel.enterOrLeave(false);
    await modello.checkDesktopKeyboardMode();
    await ffi.inputModel.updateKeyboardMode();
    await carica();
  }

  Future<void> scegliTrackpad(int v) async {
    mostra('trackpad', v.toDouble());
    await bind.sessionSetTrackpadSpeed(sessionId: ffi.sessionId, value: v);
    await ffi.inputModel.updateTrackpadSpeed();
  }

  // Azioni

  /// Quelle che valgono adesso, con il nome che hanno in toolbar.dart; null
  /// quelle che ci sono ma vanno aspettate.
  Map<String, VoidCallback?> get azioni => {
        for (final v in toolbarControls(context, id, ffi))
          if ((v.nome ?? v.actionId) case final nome?) nome: v.onPressed
      };

  void inviato(VoidCallback fai) {
    fai();
    dici(traduci('Sent to {}', nome));
  }

  Future<void> password(VoidCallback fai) async {
    // senza, prima la si scrive in una finestrella
    final ce = await bind.sessionGetOption(
            sessionId: ffi.sessionId, arg: 'os-password') ??
        '';
    fai();
    if (ce.isNotEmpty) dici(translate('Password sent'));
  }

  void cambiaPassword() =>
      showSetOSPassword(ffi.sessionId, false, ffi.dialogManager, null, null);

  Future<void> testoCopiato(VoidCallback fai) async {
    final t = await Clipboard.getData(Clipboard.kTextPlain);
    if (t?.text?.isNotEmpty != true) {
      dici(translate('Nothing has been copied yet'), bene: false);
      return;
    }
    fai();
    // con Wayland prima chiede se va bene
    if (!ffi.dialogManager.aperto) dici(traduci('Text sent to {}', nome));
  }

  void blocca(VoidCallback fai) {
    fai();
    dici(traduci('Screen locked on {}', nome));
  }

  bool? _blocco;

  void fermaMouse(VoidCallback fai) {
    fai();
    _blocco = BlockInputState.find(id).value;
  }

  void fotografa(VoidCallback fai) {
    if (pi.currentDisplay == kAllDisplayValue) {
      dici(translate('Choose a single screen to take the screenshot'),
          bene: false);
    } else {
      fai();
    }
  }

  void ricaricaImmagine(VoidCallback fai) {
    fai();
    dici(translate('Image reloaded'));
  }

  // Il resto della barra

  void chat() {
    ffi.chatModel.changeCurrentKey(MessageKey(ffi.id, ChatModel.clientModeID));
    ffi.chatModel.toggleChatOverlay();
  }

  bool get conRegistra =>
      bind.mainGetLocalOption(key: kOptionHideRecordingButton) != 'Y' &&
      (ffi.recordingModel.start || modello.permissions['recording'] != false);

  Future<void> registra() async {
    final ferma = ffi.recordingModel.start;
    await ffi.recordingModel.toggle();
    if (ferma) dici(translate('Recording saved'));
  }

  Future<void> scollega() async {
    // la nota di fine collegamento, se è stata chiesta
    if (await showConnEndAuditDialogCloseCanceled(ffi: ffi)) return;
    closeConnection(id: id);
  }
}
