import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show DesktopSettingPage, SettingsTabKey;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import 'finestrelle.dart';
import 'finestrelle_impostazioni.dart';
import 'impostazioni.dart';
import 'menu.dart';
import 'pezzi.dart';

// CondividOS: impostazioni, «Chi si collega a me». Riunisce le voci che erano
// in Sicurezza e quelle di chi riceve che erano in Generali e Stampante: ognuna
// c'è solo se c'era la sua pagina.

const _evento = 'install-printer-res';

class PaginaAccesso extends PaginaImp {
  PaginaAccesso()
      : super('Who connects to me', 'scudo',
            sotto:
                'How to get into this computer and what can be done once inside.',
            per: {
              SettingsTabKey.safety,
              if (!bind.isOutgoingOnly()) SettingsTabKey.general
            }) {
    gFFI.serverModel.addListener(aggiorna);
    _guarda = _spento.listen((_) => aggiorna());
    if (isWindows) {
      platformFFI.registerEventHandler(_evento, _evento, (evt) async {
        _installa = false;
        if (evt['success'] != true) {
          dici(
              [
                translate('It did not work: try again'),
                if ('${evt['msg'] ?? ''}'.isNotEmpty) evt['msg']
              ].join('\n'),
              bene: false,
              tempo: const Duration(seconds: 8));
        }
        await carica();
      }, replace: true);
    }
  }

  static bool _c(SettingsTabKey k) => DesktopSettingPage.tabKeys.contains(k);
  final _sicurezza = _c(SettingsTabKey.safety),
      _generali = _c(SettingsTabKey.general) && !bind.isOutgoingOnly(),
      _stampa = _c(SettingsTabKey.printer);

  final _spento = Get.find<RxBool>(tag: 'stop-service');
  late final StreamSubscription<bool> _guarda;

  // quello che si sa solo dopo averlo chiesto
  bool _fissa = false, _propria = false, _sfondo = false, _stampante = false;
  List<String> _suoni = const [];
  String _suono = '', _cartella = '';
  bool _registrato = false;

  /// Comandi che aspettano di aver finito: il servizio, la prova dello sfondo,
  /// l'installazione della stampante.
  bool _cambia = false, _provo = false, _installa = false;

  @override
  void dispose() {
    gFFI.serverModel.removeListener(aggiorna);
    _guarda.cancel();
    if (isWindows) platformFFI.unregisterEventHandler(_evento, _evento);
    super.dispose();
  }

  @override
  Future<void> carica() async {
    if (_stampa) {
      _stampante =
          bind.mainGetCommonSync(key: 'is-printer-installed') == 'true';
    }
    await _leggiFissa();
    if (!_generali) return;
    if (isWindows && bind.mainIsInstalled()) {
      _cartella = bind.mainVideoSaveDirectory(root: true);
      _registrato = Directory(_cartella).existsSync();
    }
    _sfondo = await bind.mainSupportRemoveWallpaper();
    final suoni = await AudioInput.getDevicesInfo(false, false);
    _suoni = suoni['devices'] as List<String>;
    _suono = suoni['current'] as String;
    aggiorna();
  }

  Future<void> _leggiFissa() async {
    Future<bool> si(String k) async =>
        await bind.mainGetCommon(key: k) == 'true';
    _fissa = await si('permanent-password-set');
    _propria = await si('local-permanent-password-set');
    aggiorna();
  }

  @override
  List<SezioneImp> sezioni(BuildContext context) => [
        SezioneImp(translate('Access'), _accesso(), protetta: true),
        SezioneImp(translate('What those who connect can do'), _permessi(),
            protetta: true),
        SezioneImp(translate('During the connection'), _durante(),
            protetta: true),
        SezioneImp(translate('More protection'), _protezione(), protetta: true)
      ];

  // --- accesso

  List<Imp> _accesso() {
    final m = gFFI.serverModel;
    final accetta = m.approveMode == 'click';
    final quale = m.verificationMethod;
    final monouso = quale != kUsePermanentPassword;
    final nascosto = !_spento.value &&
        bind.mainGetBuildinOption(key: kOptionHideStopService) == 'Y';
    return [
      if (_generali && !nascosto)
        Imp.libera(interruttore(translate('Others can connect'), !_spento.value,
            sotto: translate(
                'If you turn it off, nobody can get into this computer.'),
            cambia: _cambia ? null : _accendi)),
      if (_sicurezza) ...[
        scelta<String>(
            translate('How to get in'),
            [
              ('password', translate('Password')),
              ('click', translate('I accept')),
              (defaultOptionApproveMode, translate('Either one'))
            ],
            const ['password', 'click'].contains(m.approveMode)
                ? m.approveMode
                : defaultOptionApproveMode,
            sotto: translate(switch (m.approveMode) {
              'password' => 'Whoever has the password gets in right away.',
              'click' => 'Whoever connects waits for your yes, every time.',
              _ => 'They get in with the password, or with your yes.'
            }),
            cambia: isOptionFixed(kOptionApproveMode)
                ? null
                : (v) => _scrivi(() => m.setApproveMode(v))),
        if (!accetta) ...[
          scelta<String>(
              translate('Which password works'),
              [
                (kUseTemporaryPassword, translate('One-time')),
                (kUsePermanentPassword, translate('Permanent')),
                (kUseBothPasswords, translate('Both'))
              ],
              quale,
              sotto: translate(
                  'The one-time password changes after each access. The permanent one stays.'),
              cambia: isOptionFixed(kOptionVerificationMethod) ? null : _vale),
          if (quale != kUseTemporaryPassword &&
              !isChangePermanentPasswordDisabled())
            pulsante(translate('Permanent password'),
                translate(_fissa ? 'Change' : 'Set'),
                sotto: translate(_fissa
                    ? 'There is already one. For safety it cannot be read again.'
                    : 'You choose it and it always stays the same.'),
                vai: _scegliFissa),
          if (monouso) ...[
            scelta<String>(
                translate('One-time password length'),
                [
                  for (final n in const ['6', '8', '10']) (n, n)
                ],
                m.temporaryPasswordLength,
                cambia: isOptionFixed('temporary-password-length')
                    ? null
                    : (v) => _scrivi(() => m.setTemporaryPasswordLength(v))),
            opzione(translate('Numeric one-time password'),
                kOptionAllowNumericOneTimePassword,
                sotto: translate('Easier to dictate over the phone.'),
                poi: (_) => _scrivi(() {}))
          ]
        ]
      ]
    ];
  }

  Future<void> _accendi(bool v) async {
    _cambia = true;
    aggiorna();
    await start_service(v);
    // il servizio ci mette un momento, e l'app se ne accorge ogni secondo
    Timer(const Duration(seconds: 1), () {
      _cambia = false;
      aggiorna();
    });
  }

  /// Le scelte sulla password si vedono anche nella finestra principale: chi le
  /// tiene le rilegge subito.
  Future<void> _scrivi(FutureOr<void> Function() scrivi) async {
    await scrivi();
    await gFFI.serverModel.updatePasswordModel();
  }

  Future<void> _vale(String quale) async {
    Future<void> metti() =>
        _scrivi(() => gFFI.serverModel.setVerificationMethod(quale));
    await _leggiFissa();
    if (quale == kUsePermanentPassword &&
        !_fissa &&
        !isChangePermanentPasswordDisabled()) {
      // senza averne una non entrerebbe più nessuno: prima la si sceglie
      return _scegliFissa(metti);
    }
    await metti();
  }

  Future<void> _scegliFissa([Future<void> Function()? poi]) async {
    await _leggiFissa(); // può essere cambiata dalla finestra principale
    passwordFissa(
        prima: (propria: _propria, preimpostata: _fissa && !_propria),
        poi: () async {
          await poi?.call();
          await _leggiFissa();
        },
        // resta la monouso, altrimenti non entrerebbe più nessuno; a meno che
        // non ce ne sia una messa da chi ha preparato l'app
        tolta: () async {
          await _leggiFissa();
          if (!_fissa && !isOptionFixed(kOptionVerificationMethod)) {
            await _vale(kUseTemporaryPassword);
          }
        });
  }

  // --- permessi

  List<Imp> _permessi() {
    final scritto = bind.mainGetOptionSync(key: kOptionAccessMode);
    // con un profilo le voci si vedono, ferme sul suo valore
    final bool? tutte =
        switch (scritto) { 'full' => true, 'view' => false, _ => null };
    Imp voce(String titolo, String chiave, {String sotto = ''}) => tutte == null
        ? opzione(titolo, chiave, sotto: sotto)
        : interruttore(titolo, tutte, sotto: sotto, cambia: null);
    final stampa = translate('Print on their printer');
    return [
      if (_sicurezza) ...[
        _profili(tutte == null ? defaultOptionAccessMode : scritto),
        voce(translate('Use the mouse and keyboard'), kOptionEnableKeyboard),
        voce(translate('Use copy and paste'), kOptionEnableClipboard),
        voce(translate('Send and receive files'), kOptionEnableFileTransfer),
        voce(translate('Hear the sound'), kOptionEnableAudio),
        voce(translate('See my camera'), kOptionEnableCamera),
        if (bind.mainSupportedPrivacyModeImpls() != '[]')
          voce(translate('Black out my screen'), kOptionEnablePrivacyMode),
        voce(translate('Record on video'), kOptionEnableRecordSession),
        voce(translate('Restart the computer'), kOptionEnableRemoteRestart),
        if (isWindows) ...[
          voce(translate('Block the mouse and keyboard of whoever is here'),
              kOptionEnableBlockInput),
          voce(stampa, kOptionEnableRemotePrinter,
              sotto: translate(
                  'What is printed from here comes out of the printer of whoever is connected.')),
        ],
      ],
      if (_stampa &&
          (!_sicurezza ||
              (tutte ?? mainGetBoolOptionSync(kOptionEnableRemotePrinter))))
        Imp.libera(_driver()),
      if (_sicurezza) ...[
        voce(translate('Use a terminal'), kOptionEnableTerminal),
        voce(translate('Create tunnels'), kOptionEnableTunnel),
        voce(translate('Change these settings'),
            kOptionAllowRemoteConfigModification)
      ]
    ];
  }

  Imp _profili(String scelto) {
    final voci = [
      (
        'full',
        translate('Full Access'),
        translate('They can do everything, even change these settings.')
      ),
      (
        'view',
        translate('Screen Share'),
        translate('They see the screen and nothing else.')
      ),
      (
        defaultOptionAccessMode as String,
        translate('My choice'),
        translate('You decide item by item.')
      )
    ];
    final nome = translate('What those who connect can do');
    return Imp.pezzo(
        nome,
        (context, ferma) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Carte<String>(voci,
                dire: nome,
                scelta: scelto,
                vai: ferma || isOptionFixed(kOptionAccessMode)
                    ? null
                    : (v) async {
                        await bind.mainSetOption(
                            key: kOptionAccessMode, value: v);
                        aggiorna();
                      })),
        parole: voci.map((v) => '${v.$2} ${v.$3}').join(' '));
  }

  /// Senza la stampante installata qui non si può stampare a distanza.
  Imp _driver() {
    final nome = translate('RustDesk printer');
    if (bind.mainGetCommonSync(key: 'is-support-printer-driver') != 'true') {
      return Imp(nome, sotto: translate('printer-os-requirement-tip'));
    }
    if (!bind.mainIsInstalled()) {
      return Imp(nome,
          sotto: translate('printer-requires-installed-{$appName}-client-tip'));
    }
    if (_stampante) return Imp(nome, sotto: translate('Installed and ready.'));
    return pulsante(nome, translate('Install'),
        sotto: translate('It is needed for remote printing.'),
        vai: _installa
            ? null
            : () {
                _installa = true;
                aggiorna();
                bind.mainSetCommon(key: 'install-printer', value: '');
              });
  }

  // --- durante il collegamento

  List<Imp> _durante() => [
        if (_generali && isMacOS)
          Imp.libera(opzione(translate('hide-screen-during-sessions-label'),
              'allow-hide-screen-during-incoming-sessions',
              sotto: translate('hide-screen-during-sessions-tip'))),
        if (_generali && _sfondo)
          Imp.libera(opzione(
              translate('Remove wallpaper during incoming sessions'),
              kOptionAllowRemoveWallpaper,
              sotto: translate('Less data to send, faster image.'),
              accanto: (ferma) => [
                    if (mainGetBoolOptionSync(kOptionAllowRemoveWallpaper))
                      PaginaImp.piccolo(translate('Try it'),
                          ferma || _provo ? null : _provaSfondo)
                  ])),
        if (_sicurezza)
          opzione(translate('keep-awake-during-incoming-sessions-label'),
              kOptionKeepAwakeDuringIncomingSessions),
        if (_generali) ...[
          Imp.libera(opzione(
              translate('Automatically record incoming sessions'),
              kOptionAllowAutoRecordIncoming)),
          // la cartella nasce con la prima registrazione
          if (_cartella.isNotEmpty &&
              (_registrato ||
                  mainGetBoolOptionSync(kOptionAllowAutoRecordIncoming)))
            Imp.libera(pulsante(
                translate('Folder of these recordings'), translate('Open it'),
                // un percorso si legge da sinistra in tutte le lingue
                sotto: '\u2066$_cartella\u2069',
                vai:
                    _registrato ? () => launchUrl(Uri.file(_cartella)) : null)),
          if (_suoni.isNotEmpty)
            Imp.libera(tendina<String>(translate('Audio Input Device'),
                [for (final s in _suoni) (s, s)], _suono,
                altrimenti: _suono.isEmpty ? translate('Auto') : _suono,
                cambia: (s) async {
              await AudioInput.setDevice(s, false, false);
              _suono = s;
            }))
        ],
        if (_sicurezza) ...[
          opzione(translate('auto_disconnect_option_tip'),
              kOptionAllowAutoDisconnect,
              accanto: (ferma) => [
                    if (mainGetBoolOptionSync(kOptionAllowAutoDisconnect))
                      _minuti(ferma)
                  ]),
          if (bind.mainIsInstalled())
            opzione(translate('allow-only-conn-window-open-tip'),
                'allow-only-conn-window-open')
        ]
      ];

  void _provaSfondo() {
    _provo = true;
    aggiorna();
    bind.mainTestWallpaper(second: 5);
    dici(translate('Background removed for 5 seconds'));
    Timer(const Duration(seconds: 5), () {
      _provo = false;
      aggiorna();
    });
  }

  Widget _minuti(bool ferma) {
    final scritti = int.tryParse(
            bind.mainGetOptionSync(key: kOptionAutoDisconnectTimeout)) ??
        0;
    return Cifra(scritti == 0 ? '10' : '$scritti', // come il servizio
        dire: translate('auto_disconnect_option_tip'),
        unita: translate('minutes'),
        formati: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5)
        ],
        scrivi: ferma || isOptionFixed(kOptionAutoDisconnectTimeout)
            ? null
            : (v) async {
                final n = (int.tryParse(v) ?? 0).clamp(0, 65535);
                await bind.mainSetOption(
                    key: kOptionAutoDisconnectTimeout,
                    value: n == 0 ? '' : '$n');
                aggiorna();
              });
  }

  // --- protezione in più

  List<Imp> _protezione() {
    if (!_sicurezza) return const [];
    final due = bind.mainHasValid2FaSync();
    final fidati = mainGetBoolOptionSync(kOptionEnableTrustedDevices);
    final giorni = bind.mainGetOptionSync(key: kOptionTrustedDeviceExpiration);
    return [
      interruttore(translate('enable-2fa-title'), due,
          sotto: translate(
              'Besides the password you need a code from your phone.'),
          cambia: (v) async =>
              v ? await attivaVerifica(aggiorna) : togliVerifica(aggiorna)),
      if (due) ...[
        interruttore(translate('Telegram bot'), bind.mainHasValidBotSync(),
            sotto: translate('enable-bot-tip'),
            cambia: (v) async =>
                v ? collegaTelegram(aggiorna) : scollegaTelegram(aggiorna)),
        interruttore(translate('Enable trusted devices'), fidati,
            cambia: isOptionFixed(kOptionEnableTrustedDevices)
                ? null
                : (v) => riesce(() async =>
                    await mainSetBoolOption(kOptionEnableTrustedDevices, v)),
            accanto: (ferma) => [
                  if (fidati)
                    PaginaImp.piccolo(
                        translate('Manage'), ferma ? null : dispositiviFidati)
                ]),
        if (fidati)
          tendina<String>(
              translate('They stay trusted for'),
              [
                ('1', translate('1 day')),
                for (final n in const ['7', '30', '90'])
                  (n, traduci('{} days', n)),
                ('0', translate('Forever'))
              ],
              const ['1', '7', '30', '90', '0'].contains(giorni)
                  ? giorni
                  : '90',
              cambia: isOptionFixed(kOptionTrustedDeviceExpiration)
                  ? null
                  : (v) => riesce(() => bind.mainSetOption(
                      key: kOptionTrustedDeviceExpiration, value: v)))
      ],
      Imp(translate('Who can connect'),
          valore: inElenco(kOptionIdWhitelist), vai: () => idAmmessi(aggiorna))
    ];
  }
}
