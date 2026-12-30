import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/setting_widgets.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show DesktopSettingPage, SettingsTabKey;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:intl/intl.dart' show Intl, NumberFormat;

import 'computer.dart';
import 'finestrelle_impostazioni.dart';
import 'impostazioni.dart';
import 'menu.dart';
import 'pezzi.dart';

// CondividOS: impostazioni, «Avanzate». Riunisce Rete e le voci per esperti che
// erano in Sicurezza, Schermo e Generali: ognuna c'è solo se c'era la sua
// pagina.

class PaginaAvanzate extends PaginaImp {
  PaginaAvanzate()
      : super('Advanced', 'ingranaggio',
            sotto: 'Change these only if you know what they do.',
            per: const {
              SettingsTabKey.network,
              SettingsTabKey.safety,
              SettingsTabKey.display,
              SettingsTabKey.general
            }) {
    // l'ID e se il servizio è in linea
    gFFI.serverModel.addListener(aggiorna);
  }

  static bool _c(SettingsTabKey k) => DesktopSettingPage.tabKeys.contains(k);
  final _rete = _c(SettingsTabKey.network),
      _sicurezza = _c(SettingsTabKey.safety),
      _schermo = _c(SettingsTabKey.display),
      _generali = _c(SettingsTabKey.general);

  // chi riceve soltanto, o si collega soltanto, non ha le voci dell'altro
  final _riceve = !bind.isOutgoingOnly(), _siCollega = !bind.isIncomingOnly();

  // quello che si sa solo dopo averlo chiesto
  bool _pubblico = true, _scheda = false;
  String _server = '', _proxy = '', _wayland = '';

  @override
  void dispose() {
    gFFI.serverModel.removeListener(aggiorna);
    super.dispose();
  }

  @override
  Future<void> carica() async {
    _server = await bind.mainGetOption(key: 'custom-rendezvous-server');
    _proxy = (await bind.mainGetSocks()).firstOrNull ?? '';
    _pubblico = await bind.mainIsUsingPublicServer();
    _wayland = await bind.mainHandleWaylandScreencastRestoreToken(
        key: kWaylandRestoreToken, value: 'get');
    _scheda = isLinux &&
        bind.mainGetCommonSync(key: 'is-drm-capture-supported') == 'true';
    aggiorna();
  }

  @override
  List<SezioneImp> sezioni(BuildContext context) => [
        SezioneImp(translate('Server and network'), _reti(), protetta: true),
        SezioneImp(translate('Direct connection'), _diretto()),
        SezioneImp(translate('Access from the network'), _daFuori(),
            protetta: true),
        SezioneImp(translate('Your Desktop'), _questo(), protetta: true),
        SezioneImp(translate('Terminal'), _terminale()),
        SezioneImp(translate('Video and graphics'), _video())
      ];

  // --- server e rete

  List<Imp> _reti() {
    bool nascosto(String k) => bind.mainGetBuildinOption(key: k) == 'Y';
    final server = !nascosto(kOptionHideServerSetting),
        proxy = !nascosto(kOptionHideProxySetting),
        web = !nascosto(kOptionHideWebSocketSetting);
    return [
      if (_rete && (server || proxy || web)) ...[
        if (server)
          Imp(translate('Server'),
              parole: 'relay API ID',
              valore: _server.isEmpty ? appName : _server,
              vai: () => finestraServer(carica)),
        if (proxy)
          Imp(translate('Proxy'),
              parole: 'socks5 http',
              valore: _proxy.isEmpty ? translate('None') : _proxy,
              vai: () => finestraProxy(carica)),
        if (web)
          opzione(translate('Use WebSocket'), kOptionAllowWebSocket,
              sotto: translate('websocket_tip')),
        // con i server dell'app non servono
        if (!_pubblico) ...[
          opzione(translate('Allow insecure TLS fallback'),
              kOptionAllowInsecureTLSFallback,
              parole: 'TLS',
              sotto: translate('allow-insecure-tls-fallback-tip')),
          if (_riceve)
            interruttore(translate('Disable UDP'),
                bind.mainGetOptionSync(key: kOptionDisableUdp) == 'Y',
                sotto: translate('disable-udp-tip'),
                cambia: isOptionFixed(kOptionDisableUdp)
                    ? null
                    : (v) => bind.mainSetOption(
                        key: kOptionDisableUdp, value: v ? 'Y' : 'N'))
        ]
      ]
    ];
  }

  // --- collegamento diretto

  List<Imp> _diretto() => [
        if (_generali && _siCollega) ...[
          for (final (nome, chiave) in const [
            ('Try over TCP', kOptionEnableTcpPunch),
            ('Try over UDP', kOptionEnableUdpPunch),
            ('Try over IPv6', kOptionEnableIpv6Punch),
            ('Try over WebRTC', kOptionEnableWebrtc)
          ])
            opzione(translate(nome), chiave, dove: Dove.app),
          if (Dove.app.leggi(kOptionEnableWebrtc)) _attesa(),
          opzione(translate('Reuse one connection for port forwarding'),
              kOptionEnablePortForwardMux,
              sotto: translate('port-forward-mux-tip'), dove: Dove.app)
        ]
      ];

  /// Si salva col punto, si legge con il segno dei decimali della lingua.
  Imp _attesa() {
    final lingua = bind.mainGetLocalOption(key: kCommConfKeyLang);
    final virgola = NumberFormat.decimalPattern(Intl.verifiedLocale(
        lingua.isEmpty ? localeName : lingua, NumberFormat.localeExists,
        onFailure: (_) => 'en')).symbols.DECIMAL_SEP;
    final scritta = double.tryParse(
            bind.mainGetLocalOption(key: kOptionRelayFallbackDelay)) ??
        0;
    String testo(double n) => n == n.roundToDouble() ? '${n.round()}' : '$n';
    return cifra(translate('Wait before going through the server'),
        testo(scritta == 0 ? 2.5 : scritta).replaceFirst('.', virgola),
        parole: 'relay',
        unita: translate('seconds'),
        formati: [
          // fino a 99,9; un tasto di troppo non fa niente
          TextInputFormatter.withFunction((prima, dopo) =>
              RegExp(r'^\d{0,2}([.,]\d?)?$').hasMatch(dopo.text) ? dopo : prima)
        ],
        scrivi: isOptionFixed(kOptionRelayFallbackDelay)
            ? null
            : (v) {
                final n = double.tryParse(v.replaceFirst(',', '.')) ?? 0;
                return bind.mainSetLocalOption(
                    key: kOptionRelayFallbackDelay,
                    value: n == 0 ? '' : testo(n));
              });
  }

  // --- accesso dalla rete

  List<Imp> _daFuori() => [
        if (_sicurezza) ...[
          opzione(translate('Enable LAN discovery'), kOptionEnableLanDiscovery,
              parole: 'LAN'),
          opzione(translate('Enable direct IP access'), kOptionDirectServer,
              accanto: (ferma) => [
                    if (mainGetBoolOptionSync(kOptionDirectServer))
                      _porta(ferma)
                  ]),
          Imp(translate('Allowed IP addresses'),
              valore: inElenco(kOptionWhitelist),
              vai: () => ipAmmessi(aggiorna)),
          if (isWindows && bind.mainIsInstalled())
            interruttore(
                translate('Enable RDP session sharing'), bind.mainIsShareRdp(),
                parole: 'RDP', cambia: (v) => bind.mainSetShareRdp(enable: v))
        ]
      ];

  Widget _porta(bool ferma) {
    final scritta =
        int.tryParse(bind.mainGetOptionSync(key: kOptionDirectAccessPort)) ?? 0;
    return Cifra(scritta == 0 ? '21118' : '$scritta', // come il servizio
        dire: translate('Enable direct IP access'),
        unita: translate('port'),
        prima: true,
        formati: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5)
        ],
        scrivi: ferma || isOptionFixed(kOptionDirectAccessPort)
            ? null
            : (v) async {
                final n = int.tryParse(v) ?? 0;
                if (n > 65535) {
                  return dici(translate('The port goes up to 65535'),
                      bene: false);
                }
                await bind.mainSetOption(
                    key: kOptionDirectAccessPort, value: n == 0 ? '' : '$n');
                aggiorna();
              });
  }

  // --- questo computer

  List<Imp> _questo() {
    final m = gFFI.serverModel;
    final pin = bind.mainGetUnlockPin().isNotEmpty;
    return [
      if (_sicurezza) ...[
        if (!isChangeIdDisabled())
          pulsante(translate('ID of this computer'), translate('Change'),
              sotto: idIntero(m.serverId.text),
              // l'ID lo dà il server: senza collegamento non si può cambiare
              vai: m.connectStatus > 0 ? () => cambiaId(aggiorna) : null),
        if (bind.mainIsInstalled() && !isUnlockPinDisabled())
          interruttore(translate('Unlock with PIN'), pin,
              cambia: (v) async {
                if (v) return impostaPin(aggiorna);
                final no = bind.mainSetUnlockPin(pin: '');
                dici(translate(no.isEmpty ? 'PIN removed' : no),
                    bene: no.isEmpty);
              },
              accanto: (ferma) => [
                    if (pin)
                      PaginaImp.piccolo(translate('Change'),
                          ferma ? null : () => impostaPin(aggiorna))
                  ])
      ]
    ];
  }

  // --- terminale

  /// Un'opzione di partenza per i collegamenti nuovi, con le sue eccezioni.
  Imp _perTutti(String titolo, String chiave, {String sotto = ''}) =>
      interruttore(titolo, getOtherDefaultSettingOption(chiave) == 'Y',
          sotto: sotto,
          cambia: isOtherDefaultSettingReadOnly(chiave)
              ? null
              : (v) => setOtherDefaultSettingOption(
                  chiave, v ? 'Y' : defaultOptionNo));

  List<Imp> _terminale() => [
        if (_schermo) ...[
          _perTutti(translate('Keep the terminals open when you disconnect'),
              kOptionTerminalPersistent),
          _perTutti(translate('Allow terminal apps to copy to clipboard'),
              kOptionAllowTerminalClipboardWrite)
        ]
      ];

  // --- video e grafica

  List<Imp> _video() => [
        if (_schermo) _codec(),
        if (_generali && (bind.mainHasHwcodec() || bind.mainHasVram()))
          opzione(translate('Enable hardware codec'), kOptionEnableHwcodec,
              parole: 'H264 H265', poi: (v) async {
            if (v) bind.mainCheckHwcodec();
          }),
        if (_generali && _riceve)
          opzione(translate('Adaptive bitrate'), kOptionEnableAbr),
        if (_schermo)
          _perTutti(translate('True color (4:4:4)'), kOptionI444,
              sotto: translate('desc-i444')),
        if (_generali && _siCollega) ...[
          interruttore(translate('Use texture rendering'),
              bind.mainGetUseTextureRender(),
              sotto: translate('texture_render_tip'),
              cambia: isOptionFixed(kOptionTextureRender)
                  ? null
                  : (v) => bind.mainSetLocalOption(
                      key: kOptionTextureRender, value: v ? 'Y' : 'N')),
          if (isWindows)
            opzione(translate('Use D3D rendering'), kOptionD3DRender,
                dove: Dove.app, sotto: translate('d3d_render_tip'))
        ],
        if (_generali && isWindows && _riceve)
          opzione(
              translate('Capture screen using DirectX'), kOptionDirectxCapture),
        if (_schermo) ..._oscurare(),
        if (_generali && isLinux && _siCollega)
          opzione(translate('Always use software rendering'),
              kOptionAllowAlwaysSoftwareRender,
              sotto: translate('software_render_tip')),
        if (_generali &&
            _scheda &&
            bind.mainIsInstalled() &&
            _riceve &&
            !bind.isDisableSettings())
          opzione(translate('Use DRM screen capture'), kOptionAllowDrmCapture,
              sotto: translate('drm-capture-tip')),
        if (_generali && _wayland.isNotEmpty)
          pulsante(
              translate('Screen chosen on Wayland'), translate('Forget it'),
              sotto: translate('clear_Wayland_screen_selection_tip'),
              vai: () => dimenticaSchermo(carica))
      ];

  Imp _codec() {
    var schede = const <String>[];
    try {
      final Map puo = jsonDecode(bind.mainSupportedHwdecodings());
      schede = [
        for (final k in const ['h264', 'h265'])
          if (puo[k] == true) k
      ];
    } catch (e) {
      debugPrint('mainSupportedHwdecodings: $e');
    }
    final ora = bind.mainGetUserDefaultOption(key: kOptionCodecPreference);
    return tendina<String>(
        translate('Codec'),
        [
          ('auto', translate('Auto')),
          for (final k in ['vp8', 'vp9', 'av1', ...schede]) (k, k.toUpperCase())
        ],
        ora,
        altrimenti: ora.toUpperCase(),
        sotto: translate('desc-codec'),
        cambia: isOptionFixed(kOptionCodecPreference)
            ? null
            : (v) => bind.mainSetUserDefaultOption(
                key: kOptionCodecPreference, value: v));
  }

  /// Il metodo per oscurare lo schermo, dove ce n'è più di uno.
  List<Imp> _oscurare() {
    const chiave = 'privacy-mode-impl-key';
    var modi = const <(String, String)>[];
    try {
      modi = [
        for (final m in jsonDecode(bind.mainSupportedPrivacyModeImpls()))
          (m[0] as String, translate(m[1] as String))
      ];
    } catch (e) {
      debugPrint('mainSupportedPrivacyModeImpls: $e');
    }
    if (modi.length < 2) return const [];
    final scelto = bind.mainGetOptionSync(key: chiave);
    return [
      scelta<String>(translate('How to black out the screen'), modi,
          scelto.isEmpty ? bind.mainDefaultPrivacyModeImpl() : scelto,
          sotto: translate('desc-privacy-mode-impl'),
          cambia: (v) => bind.mainSetOption(key: chiave, value: v))
    ];
  }
}
