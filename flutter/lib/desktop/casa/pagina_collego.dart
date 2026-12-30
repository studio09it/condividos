import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show DesktopSettingPage, SettingsTabKey;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/printer_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:url_launcher/url_launcher.dart';

import 'impostazioni.dart';
import 'scorciatoie.dart';

// CondividOS: impostazioni, «Quando mi collego»: come si presentano gli altri
// computer. Con [parole] si trovano anche con i nomi che avevano prima.

const _qualitaMia = 'custom_image_quality', _immaginiMie = 'custom-fps';

class PaginaCollego extends PaginaImp {
  PaginaCollego()
      : super('When I connect', 'pc',
            sotto:
                'For computers already used, image and mouse are changed from the toolbar while you are connected.',
            per: const {SettingsTabKey.display, SettingsTabKey.printer});

  String _cartella = '';
  bool _cartellaEsiste = false;

  /// Solo dove le stampe possono arrivare (Windows).
  PrinterOptions? _stampe;

  /// Mentre si trascina: si scrive quando ci si ferma.
  double? _qualita, _immagini;
  bool? _oltre;

  @override
  Future<void> carica() async {
    if (DesktopSettingPage.tabKeys.contains(SettingsTabKey.printer)) {
      _stampe = PrinterOptions.load();
    }
    _cartella = bind.mainVideoSaveDirectory(root: false);
    _cartellaEsiste = await Directory(_cartella).exists();
    aggiorna();
  }

  @override
  List<SezioneImp> sezioni(BuildContext context) {
    // queste stavano in «Generale»: spente di fabbrica quella, spente loro
    final generali =
        DesktopSettingPage.tabKeys.contains(SettingsTabKey.general);
    return [
      SezioneImp(translate('Image'), _immagine()),
      SezioneImp(translate('Mouse and keyboard'), [
        _voce('Show remote cursor', kOptionShowRemoteCursor,
            trova: ['desc-show_remote_cursor', 'cursor, pointer, arrow']),
        _voce('Zoom cursor', kOptionZoomCursor,
            trova: ['desc-zoom-cursor', 'cursor, pointer, arrow']),
        _voce('Reverse mouse wheel', kKeyReverseMouseWheel,
            trova: ['desc-reverse_mouse_wheel']),
        _voce('swap-left-right-mouse', kOptionSwapLeftRightMouse,
            trova: ['desc-swap-left-right-mouse']),
        _numero('Trackpad speed', kKeyTrackpadSpeed, '%', kMinTrackpadSpeed,
            kMaxTrackpadSpeed, kDefaultTrackpadSpeed,
            parole: 'touchpad'),
        if (generali) ..._scorciatoie()
      ]),
      SezioneImp(translate('Windows and toolbar'), [
        if (generali) ...[
          _voce('Open connection in new tab', kOptionOpenNewConnInTabs,
              dove: Dove.app),
          _voce('Confirm before closing multiple tabs',
              kOptionEnableConfirmClosingTabs,
              dove: Dove.app)
        ],
        _voce('Collapse toolbar', kOptionCollapseToolbar,
            trova: ['desc-collapse_toolbar']),
        if (generali)
          _voce('allow-remote-toolbar-docking-any-edge',
              kOptionAllowMultiEdgeToolbarDock,
              dove: Dove.app, poi: (_) async => reloadAllWindows()),
        _voce('show_monitors_tip', kKeyShowMonitorsToolbar,
            trova: ['desc-show_monitors_toolbar', 'Monitor']),
        if (generali) ...[
          _voce('Show monitor switch button on the main toolbar',
              kOptionAllowMonitorSwitchMainToolbar,
              dove: Dove.app, trova: ['Monitor'], poi: (si) async {
            if (!si) {
              await Dove.app.scrivi(kOptionAllowMonitorSwitchMinToolbar, false);
            }
            reloadAllWindows();
          }),
          if (Dove.app.leggi(kOptionAllowMonitorSwitchMainToolbar))
            _voce('Show on the minimized toolbar',
                kOptionAllowMonitorSwitchMinToolbar,
                dove: Dove.app,
                trova: ['Monitor'],
                poi: (_) async => reloadAllWindows())
        ],
        _voce('Show displays as individual windows',
            kKeyShowDisplaysAsIndividualWindows,
            trova: ['desc-displays_as_individual_windows', 'Monitor']),
        _voce('Use all my displays for the remote session',
            kKeyUseAllMyDisplaysForTheRemoteSession, trova: [
          'desc-use_all_my_displays_for_the_remote_session',
          'Monitor'
        ]),
        _voce('Follow remote cursor', kOptionFollowRemoteCursor,
            trova: ['desc-follow_remote_cursor', 'cursor, pointer, arrow']),
        _voce('Follow remote window focus', kOptionFollowRemoteWindow,
            trova: ['desc-follow_remote_window']),
        _voce('Show quality monitor', kOptionShowQualityMonitor,
            trova: ['desc-show_quality_monitor'])
      ]),
      SezioneImp(translate('During and after'), [
        _voce('Watch only', kOptionViewOnly,
            sotto: 'See the screen without using mouse and keyboard.',
            trova: ['View Mode', 'desc-view_only']),
        _voce('Hear the audio of the other computer', kOptionDisableAudio,
            alContrario: true, trova: ['Mute', 'desc-disable_audio']),
        _voce('Copy and paste between the computers', kOptionDisableClipboard,
            alContrario: true,
            trova: ['Disable clipboard', 'desc-disable_clipboard']),
        _voce('Copy and paste files too', kOptionEnableFileCopyPaste, trova: [
          'Enable file copy and paste',
          'desc-enable-file-copy-paste'
        ]),
        if (generali)
          _voce('Sync clipboard between sessions',
              kOptionAllowSyncClipboardBetweenSessions,
              dove: Dove.app, trova: ['sync-clipboard-between-sessions-tip']),
        _voce('Black out the screen of the other computer', kOptionPrivacyMode,
            sotto: 'Whoever is there cannot see and cannot step in.',
            trova: ['Privacy mode', 'desc-privacy_mode']),
        _voce('Lock after session end', kOptionLockAfterSessionEnd,
            trova: ['desc-lock_after_session_end']),
        if (generali) ...[
          if (!bind.isDisableAccount()) _nota(),
          _voce('Keep my screen on', kOptionKeepAwakeDuringOutgoingSessions,
              dove: Dove.app,
              trova: ['keep-awake-during-outgoing-sessions-label']),
          _voce('Always record video', kOptionAllowAutoRecordOutgoing,
              dove: Dove.app,
              trova: ['Automatically record outgoing sessions', 'Recording']),
          _registrazioni()
        ]
      ]),
      if (_stampe != null) SezioneImp(translate('Printing'), _stampa(_stampe!))
    ];
  }

  // --- pezzi

  static String _anche(List<String> chiavi) => chiavi.map(translate).join(' ');

  static String _leggi(String chiave) =>
      bind.mainGetUserDefaultOption(key: chiave);

  /// Null: decisa da chi ha preparato l'app, si vede e basta.
  static Future<void> Function(String)? _scrivi(String chiave) =>
      isOptionFixed(chiave)
          ? null
          : (v) => bind.mainSetUserDefaultOption(key: chiave, value: v);

  static double _letto(
      String chiave, double min, double max, double altrimenti) {
    final v = double.tryParse(_leggi(chiave)) ?? altrimenti;
    return v < min || v > max ? altrimenti : v;
  }

  Imp _voce(String titolo, String chiave,
          {Dove dove = Dove.collegamenti,
          String sotto = '',
          List<String> trova = const [],
          bool alContrario = false,
          Future<void> Function(bool)? poi}) =>
      opzione(translate(titolo), chiave,
          dove: dove,
          sotto: translate(sotto),
          parole: _anche(trova),
          alContrario: alContrario,
          poi: poi);

  /// Un numero intero fra [min] e [max]: fuori si prende il più vicino.
  Imp _numero(String titolo, String chiave, String unita, int min, int max,
      int altrimenti,
      {String parole = ''}) {
    final scrivi = _scrivi(chiave);
    return cifra(translate(titolo),
        '${_letto(chiave, min + .0, max + .0, altrimenti + .0).round()}',
        unita: unita,
        parole: parole,
        scrivi: scrivi == null
            ? null
            : (v) async {
                final n = int.tryParse(v);
                if (n != null) await scrivi('${n.clamp(min, max)}');
              });
  }

  List<Imp> _immagine() {
    final qualita = _leggi(kOptionImageQuality);
    final scorre = _leggi(kOptionScrollStyle);
    return [
      scelta(
          translate('Size'),
          [
            (kRemoteViewStyleAdaptive, translate('Fit to the window')),
            (kRemoteViewStyleOriginal, translate('Actual size'))
          ],
          _leggi(kOptionViewStyle),
          parole: translate('desc-view-style'),
          cambia: _scrivi(kOptionViewStyle)),
      scelta(
          translate('Quality'),
          [
            (kRemoteImageQualityBest, translate('Sharp')),
            (kRemoteImageQualityBalanced, translate('Balanced')),
            (kRemoteImageQualityLow, translate('Fast')),
            (kRemoteImageQualityCustom, translate('My choice'))
          ],
          qualita,
          parole: translate('desc-image-quality'),
          cambia: _scrivi(kOptionImageQuality)),
      if (qualita == kRemoteImageQualityCustom) ..._sceltaMia(),
      tendina(
          translate('If the screen is bigger'),
          [
            (kRemoteScrollStyleAuto, translate('ScrollAuto')),
            (kRemoteScrollStyleBar, translate('Scrollbar')),
            (kRemoteScrollStyleEdge, translate('ScrollEdge'))
          ],
          scorre,
          parole: translate('desc-scroll-style'),
          cambia: _scrivi(kOptionScrollStyle)),
      if (scorre == kRemoteScrollStyleEdge)
        // gli stessi estremi del cursore di prima (EdgeThicknessControl)
        _numero('Edge width', kOptionEdgeScrollEdgeThickness,
            translate('pixels'), 20, 150, 100)
    ];
  }

  List<Imp> _sceltaMia() {
    final qualita = _qualita ??
        _letto(_qualitaMia, kMinQuality, kMaxMoreQuality, kDefaultQuality);
    final oltre = _oltre ?? qualita > kMaxQuality;
    final scriviQualita = _scrivi(_qualitaMia);
    final scriviImmagini = _scrivi(_immaginiMie);
    return [
      cursore(translate('Quality of my choice'), qualita,
          parole: _anche(['Custom Image Quality', 'Bitrate']),
          da: kMinQuality,
          a: oltre ? kMaxMoreQuality : kMaxQuality,
          passo: oltre ? 10 : 5,
          scritto: (v) => '${v.round()}%',
          cambia: scriviQualita == null ? null : (v) => _qualita = v,
          fine: (v) => scriviQualita?.call('$v')),
      cursore(translate('Images per second'),
          _immagini ?? _letto(_immaginiMie, kMinFps, kMaxFps, kDefaultFps),
          parole: translate('FPS'),
          da: kMinFps,
          a: kMaxFps,
          passo: 5,
          scritto: (v) => '${v.round()}',
          cambia: scriviImmagini == null ? null : (v) => _immagini = v,
          fine: (v) => scriviImmagini?.call('$v')),
      interruttore(translate('Also above 100%'), oltre,
          cambia: scriviQualita == null
              ? null
              : (si) async {
                  _oltre = si;
                  if (si || qualita <= kMaxQuality) return;
                  _qualita = kMaxQuality;
                  await scriviQualita('$kMaxQuality');
                })
    ];
  }

  List<Imp> _scorciatoie() {
    final ferme = isOptionFixed(kShortcutLocalConfigKey);
    return [
      interruttore(translate('App shortcuts'), ShortcutModel.isEnabled(),
          sotto: translate('Quick keys for RustDesk commands.'),
          parole: translate('Keyboard shortcuts'),
          cambia: ferme ? null : ShortcutModel.setEnabled),
      if (ShortcutModel.isEnabled()) ...[
        interruttore(
            translate('Pass-through to remote'), ShortcutModel.isPassThrough(),
            sotto: translate('shortcut-passthrough-tip'),
            cambia: ferme ? null : ShortcutModel.setPassThrough),
        Imp(translate('Configure shortcuts...'),
            parole: translate('Keyboard shortcuts'), vai: scegliScorciatoie)
      ]
    ];
  }

  Imp _nota() {
    const chiave = kOptionAllowAskForNoteAtEndOfConnection;
    return interruttore(
        translate('Let me write a note at the end'), Dove.app.leggi(chiave),
        parole: translate('note-at-conn-end-tip'),
        cambia: isOptionFixed(chiave)
            ? null
            : (si) async {
                // le note stanno nell'account
                if (si &&
                    !gFFI.userModel.isLogin &&
                    await loginDialog() != true) {
                  return;
                }
                await Dove.app.scrivi(chiave, si);
              });
  }

  Imp _registrazioni() =>
      pulsante(translate('Recordings folder'), translate('Change'),
          // un percorso si legge sempre da sinistra
          sotto: '\u2066$_cartella\u2069',
          parole: _anche(['Directory', 'Recording']),
          altro: _cartellaEsiste
              ? (translate('Open it'), () => launchUrl(Uri.file(_cartella)))
              : null,
          vai: isOptionFixed(kOptionVideoSaveDirectory)
              ? null
              : () async {
                  final scelta = await FilePicker.platform.getDirectoryPath(
                      initialDirectory: _cartellaEsiste ? _cartella : null);
                  if (scelta == null) return;
                  await bind.mainSetLocalOption(
                      key: kOptionVideoSaveDirectory, value: scelta);
                  await carica();
                });

  List<Imp> _stampa(PrinterOptions s) {
    Future<void> scrivi(String chiave, String v) =>
        bind.mainSetLocalOption(key: chiave, value: v);
    return [
      tendina(
          translate('Incoming Print Jobs'),
          [
            (kValuePrinterIncomingJobDismiss, translate('Dismiss')),
            (
              kValuePrinterIncomingJobDefault,
              translate('use-the-default-printer-tip')
            ),
            if (s.printerNames.isNotEmpty)
              (
                kValuePrinterIncomingJobSelected,
                translate('use-the-selected-printer-tip')
              )
          ],
          s.action,
          parole: translate('Printer'), cambia: (v) async {
        // senza una stampante scelta PrinterOptions torna a quella predefinita
        if (v == kValuePrinterIncomingJobSelected &&
            !s.printerNames.contains(s.printerName)) {
          await scrivi(kKeyPrinterSelected, s.printerNames.first);
        }
        await scrivi(kKeyPrinterIncomingJobAction, v);
        _stampe = PrinterOptions.load();
      }),
      if (s.action == kValuePrinterIncomingJobSelected)
        tendina(translate('Printer'), [for (final n in s.printerNames) (n, n)],
            s.printerName, cambia: (v) async {
          await scrivi(kKeyPrinterSelected, v);
          _stampe = PrinterOptions.load();
        }),
      if (s.action != kValuePrinterIncomingJobDismiss)
        _voce('auto-print-tip', kKeyPrinterAllowAutoPrint,
            dove: Dove.app, trova: ['Printer'])
    ];
  }
}
