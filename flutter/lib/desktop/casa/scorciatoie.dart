import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/display.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/recording_dialog.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/shortcut_actions.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/shortcut_constants.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/shortcut_utils.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';

import 'finestrelle.dart';
import 'impostazioni.dart' show PaginaImp, senzaAccenti;
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: le scorciatoie dei comandi durante un collegamento. Sui telefoni
// e nel web resta la pagina di keyboard_shortcuts/page_body.dart.

/// L'elenco dei comandi: si preme la matita, poi i tasti nuovi.
void scegliScorciatoie() =>
    gestore().show((_, chiudi, __) => _Scorciatoie(chiudi));

/// Una combinazione come sta scritta sui tasti: ⇧ ⌥ ⌘ P sul Mac, altrove
/// Ctrl + Alt + Maiusc + P. Va mostrata sempre da sinistra a destra.
String scriviTasti(Iterable<String> mods, [String tasto = '']) {
  final mac = defaultTargetPlatform == TargetPlatform.macOS;
  final nomi = mac
      ? const {'ctrl': '⌃', 'shift': '⇧', 'alt': '⌥', 'primary': '⌘'}
      : {
          'primary': _tasto('Ctrl key', 'Ctrl'),
          'alt': 'Alt',
          'shift': _tasto('Shift key', 'Shift')
        };
  final nome = switch (tasto) {
    'enter' => _tasto('Enter key', 'Enter'),
    'space' => _tasto('Space bar', 'Space'),
    'delete' => mac ? '⌦' : _tasto('Delete key', 'Del'),
    'backspace' => mac ? '⌫' : 'Backspace',
    'tab' => 'Tab',
    'arrow_left' => '←',
    'arrow_right' => '→',
    'arrow_up' => '↑',
    'arrow_down' => '↓',
    'home' => 'Home',
    'end' => 'End',
    'page_up' => 'PgUp',
    'page_down' => 'PgDn',
    'insert' => 'Ins',
    _ => tasto.replaceFirst('digit', '').toUpperCase()
  };
  return [
    for (final m in nomi.entries)
      if (mods.contains(m.key)) m.value,
    if (nome.isNotEmpty) nome
  ].join(mac ? ' ' : ' + ');
}

/// La combinazione di un comando, se ne ha una e adesso funziona.
String? tastiDi(String azione) =>
    ShortcutDisplay.formatFor(azione, scrivi: scriviTasti);

/// Com'è scritto un tasto: in inglese senza «key», che nel testo da tradurre
/// serve a non confonderlo con altro.
String _tasto(String chiave, String inglese) {
  final t = translate(chiave);
  return t == chiave ? inglese : t;
}

/// I comandi con il nome che hanno nella barra, prima i più usati.
Map<String, String> _nomi() {
  String voce(String gruppo, String nome) =>
      '${translate(gruppo)}: ${translate(nome)}';
  return {
    kShortcutActionSendCtrlAltDel: translate('Insert Ctrl + Alt + Del'),
    kShortcutActionToggleFullscreen: translate('Fullscreen'),
    kShortcutActionSwitchDisplayNext: translate('Switch to next display'),
    kShortcutActionSwitchDisplayPrev: translate('Switch to previous display'),
    kShortcutActionScreenshot: translate('Take screenshot'),
    kShortcutActionToggleBlockInput: translate('Block user input'),
    kShortcutActionToggleShowRemoteCursor: translate('Show its cursor'),
    kShortcutActionToggleMute: translate('Mute'),
    kShortcutActionToggleChat: translate('Chat'),
    kShortcutActionSwitchDisplayAll: translate('All monitors'),
    kShortcutActionInsertLock: translate('Insert Lock'),
    kShortcutActionToggleRecording: translate('Record'),
    kShortcutActionToggleToolbar: translate('Hide Toolbar'),
    kShortcutActionViewModeAdaptive: translate('Fit to the window'),
    kShortcutActionImageQualityBest: translate('Sharp image'),
    kShortcutActionToggleViewOnly: translate('Watch only'),
    kShortcutActionKeyboardModeTranslate: translate('Keys: same letter'),
    kShortcutActionToggleDisableClipboard: translate('Copy and paste'),
    kShortcutActionToggleVoiceCall: translate('Start a voice call'),
    kShortcutActionCloseTab: translate('Disconnect'),
    // da qui quelli che si usano di rado
    kShortcutActionPinToolbar: translate('Pin Toolbar'),
    kShortcutActionSwitchTabNext: translate('Switch to next tab'),
    kShortcutActionSwitchTabPrev: translate('Switch to previous tab'),
    kShortcutActionRefresh: translate('Reload the image'),
    kShortcutActionViewModeOriginal: voce('Size', 'Actual size'),
    kShortcutActionViewModeCustom: voce('Size', 'My choice'),
    kShortcutActionImageQualityBalanced: translate('Balanced image'),
    kShortcutActionImageQualityLow: translate('Fast image'),
    kShortcutActionKeyboardModeMap: translate('Keys: same key'),
    kShortcutActionKeyboardModeLegacy: translate('Keys: simple mode'),
    kShortcutActionToggleEnableFileCopyPaste: translate('Copy and paste files'),
    kShortcutActionSendClipboardKeystrokes:
        translate('Send clipboard keystrokes'),
    kShortcutActionPrivacyMode1:
        voce('Black out its screen', 'privacy_mode_impl_mag_tip'),
    kShortcutActionPrivacyMode2:
        voce('Black out its screen', 'privacy_mode_impl_virtual_display_tip'),
    kShortcutActionToggleLockAfterSessionEnd:
        translate('Lock the computer at the end'),
    kShortcutActionToggleShowMyCursor: translate('Show my cursor'),
    kShortcutActionToggleFollowRemoteCursor: translate('Follow its cursor'),
    kShortcutActionToggleFollowRemoteWindow:
        translate('Follow remote window focus'),
    kShortcutActionToggleZoomCursor: translate('Zoom cursor'),
    kShortcutActionToggleReverseMouseWheel: translate('Reverse mouse wheel'),
    kShortcutActionToggleSwapLeftRightMouse: translate('swap-left-right-mouse'),
    kShortcutActionToggleSwapCtrlCmd: translate('Swap control-command key'),
    kShortcutActionToggleRelativeMouseMode: translate('Mouse for games and 3D'),
    kShortcutActionToggleQualityMonitor: translate('Show quality monitor'),
    kShortcutActionToggleTrueColor: translate('True color (4:4:4)'),
    kShortcutActionCodecAuto: voce('Codec', 'Auto'),
    kShortcutActionCodecVp8: voce('Codec', 'VP8'),
    kShortcutActionCodecVp9: voce('Codec', 'VP9'),
    kShortcutActionCodecAv1: voce('Codec', 'AV1'),
    kShortcutActionCodecH264: voce('Codec', 'H264'),
    kShortcutActionCodecH265: voce('Codec', 'H265'),
    kShortcutActionPlugOutAllVirtualDisplays:
        voce('Added screens', 'Plug out all'),
    kShortcutActionSwitchSides: translate('Switch Sides'),
    kShortcutActionRestartRemote: translate('Restart remote device')
  };
}

class _Scorciatoie extends StatefulWidget {
  const _Scorciatoie(this.chiudi);
  final VoidCallback chiudi;

  @override
  State<_Scorciatoie> createState() => _ScorciatoieState();
}

class _ScorciatoieState extends State<_Scorciatoie> {
  final _cerca = TextEditingController();

  /// Chi riceve i tasti nuovi, e la matita da cui si è partiti.
  final _ascolta = FocusNode(), _matita = FocusNode();

  /// Decise da chi ha preparato l'app: si leggono e basta.
  final _ferme = isOptionFixed(kShortcutLocalConfigKey);

  /// Il comando di cui si aspettano i tasti; quello toccato per ultimo.
  String? _nuova, _ultima;
  Set<String> _mods = const {};
  String _tasto = '', _sbaglio = '';

  /// Il comando che usa già quei tasti.
  String? _gia;

  @override
  void dispose() {
    _cerca.dispose();
    _ascolta.dispose();
    _matita.dispose();
    super.dispose();
  }

  Future<void> _metti(List<Map<String, dynamic>> scorciatoie) async {
    final ora = ShortcutModel.config();
    await bind.mainSetLocalOption(
        key: kShortcutLocalConfigKey,
        value: jsonEncode({
          'enabled': ora.enabled,
          'pass_through': ora.passThrough,
          'bindings': scorciatoie
        }));
    bind.mainReloadKeyboardShortcuts();
    if (mounted) setState(() {});
  }

  void _poi(FocusNode fuoco) => WidgetsBinding.instance
      .addPostFrameCallback((_) => mounted ? fuoco.requestFocus() : null);

  void _inizia(String id) {
    // ⌘Z ora è una combinazione come le altre, non «Annulla»
    zitto();
    setState(() {
      _nuova = _ultima = id;
      _mods = const {};
      _tasto = _sbaglio = '';
      _gia = null;
    });
    _poi(_ascolta);
  }

  void _smetti() {
    if (_nuova == null) return;
    setState(() => _nuova = null);
    _poi(_matita);
  }

  void _scrivi() {
    final id = _nuova!, scorciatoie = ShortcutModel.readBindings();
    _metti([
      for (final b in scorciatoie)
        if (b['action'] != id && b['action'] != _gia) b,
      {'action': id, 'mods': canonicalShortcutModsForSave(_mods), 'key': _tasto}
    ]);
    _smetti();
  }

  void _togli(String id, String nome) {
    final prima = ShortcutModel.readBindings();
    _ultima = id;
    _metti([
      for (final b in prima)
        if (b['action'] != id) b
    ]);
    // la «x» non c'è più
    _poi(_matita);
    dici(translate('Shortcut removed'), annulla: () => _metti(prima));
  }

  void _originali() {
    final prima = ShortcutModel.readBindings();
    _metti(filterDefaultBindingsForPlatform(
        jsonDecode(bind.mainGetDefaultKeyboardShortcuts()) as List,
        ShortcutModel.currentPlatformCapabilities()));
    dici(translate('Original shortcuts'), annulla: () => _metti(prima));
  }

  KeyEventResult _premuto(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) {
      if (_sbaglio.isEmpty && _gia == null) {
        setState(() => _mods = heldShortcutMods());
      }
      return KeyEventResult.handled;
    }
    final (:mods, :key, :unsupported) = recordedChord(e);
    final k = e.logicalKey;
    // Esc smette, Tab va ai pulsanti, Invio è «Sostituisci»
    if (k == LogicalKeyboardKey.escape ||
        mods.isEmpty && k == LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (mods.isEmpty && key == 'enter' && _gia != null) {
      _scrivi();
      return KeyEventResult.handled;
    }
    setState(() {
      _mods = mods;
      _tasto = key ?? '';
      _gia = null;
      _sbaglio = '';
      if (unsupported != null) {
        _nonVa(unsupported);
      } else if (key != null && mods.isEmpty) {
        _sbaglio = translate('shortcut-must-include-modifiers').replaceFirst(
            '{}',
            scriviTasti(const {'primary', 'ctrl', 'alt', 'shift'})
                .replaceAll(' + ', ', '));
      } else if (key != null) {
        _gia = conflictingShortcutAction(
            ShortcutModel.readBindings(), mods, key, _nuova!);
      }
    });
    if (key != null && _sbaglio.isEmpty && _gia == null) _scrivi();
    return KeyEventResult.handled;
  }

  void _nonVa(String tasto) => _sbaglio =
      translate('shortcut-key-not-supported').replaceFirst('{}', tasto);

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final nomi = _nomi();
    final etichette = {
      for (final e in allActionEntries(kKeyboardShortcutActionGroups))
        e.id: translate(e.labelKey)
    };
    final qui = {
      for (final e in allActionEntries(
          filterKeyboardShortcutActionGroupsForPlatform(
              ShortcutModel.currentPlatformCapabilities())))
        e.id
    };
    final tasti = {
      for (final b in ShortcutModel.readBindings()) b['action'] as String: b
    };
    final cerca = senzaAccenti(_cerca.text.trim());
    final righe = [
      // in fondo quelli nuovi, che nei nomi qui sopra non ci sono ancora
      for (final id in {...nomi.keys.where(qui.contains), ...qui})
        if (senzaAccenti('${nomi[id]} ${etichette[id]}').contains(cerca))
          id == _nuova
              ? _aspetta(c, nomi[id] ?? etichette[id]!,
                  _gia == null ? '' : nomi[_gia] ?? etichette[_gia] ?? _gia!)
              : _riga(c, id, nomi[id] ?? etichette[id]!, tasti[id])
    ];
    return ConEsc(widget.chiudi,
        child: Finestrella(
            titolo: Text(translate('Shortcuts'), textAlign: TextAlign.start),
            corpo: SizedBox(
                width: Finestrella.larga,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CampoCerca(_cerca,
                          dire: translate('Search a command'),
                          esempio: translate('Search a command'),
                          alto: 40,
                          fondo: c.campo,
                          autofocus: true,
                          cambia: (_) => setState(() {}),
                          esc: widget.chiudi),
                      const SizedBox(height: 14),
                      // alto sempre uguale: cercando, il campo non si
                      // sposta; 240 è tutto il resto, margini compresi
                      DefaultTextStyle.merge(
                          style: TextStyle(color: c.t),
                          child: Container(
                              height: (MediaQuery.of(context).size.height - 240)
                                  .clamp(120, 320),
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                  color: c.p2,
                                  borderRadius: BorderRadius.circular(20)),
                              child: righe.isEmpty
                                  ? Center(
                                      child: Text(translate('No command found'),
                                          style: inter(14, colore: c.t2)))
                                  : SingleChildScrollView(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 18, vertical: 4),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            for (final (i, r) in righe.indexed)
                                              Container(
                                                  constraints:
                                                      const BoxConstraints(
                                                          minHeight: 54),
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 7),
                                                  decoration: i == 0
                                                      ? null
                                                      : BoxDecoration(
                                                          border: Border(
                                                              top: BorderSide(
                                                                  color:
                                                                      c.ln))),
                                                  child: r)
                                          ]))))
                    ])),
            sinistra: _ferme
                ? null
                : (translate('Restore the original ones'), _originali),
            azioni: [
              Pulsante(translate('Close'), alto: 44, vai: widget.chiudi)
            ]));
  }

  Widget _riga(Colori c, String id, String nome,
          Map<String, dynamic>? scorciatoia) =>
      Row(children: [
        Expanded(
            child: _testi(
                c,
                nome,
                Semantics(
                    // dopo averla cambiata si dice com'è adesso
                    liveRegion: id == _ultima,
                    child: scorciatoia == null
                        ? Text(translate('No shortcut'),
                            style: inter(13, colore: c.t2))
                        : Text(
                            scriviTasti(shortcutModSetFrom(scorciatoia['mods']),
                                scorciatoia['key']),
                            textDirection: TextDirection.ltr,
                            style: inter(13, colore: c.t2))))),
        const SizedBox(width: 18),
        PulsanteIcona('matita',
            grande: 18,
            fuoco: id == _ultima ? _matita : null,
            dire: traduci(
                scorciatoia == null
                    ? 'Choose the keys for {}'
                    : 'Change the keys for {}',
                nome),
            vai: _ferme ? null : () => _inizia(id)),
        if (scorciatoia != null) ...[
          const SizedBox(width: 8),
          PulsanteIcona('x',
              grande: 17,
              dire: traduci('Remove the shortcut for {}', nome),
              vai: _ferme ? null : () => _togli(id, nome))
        ]
      ]);

  static Widget _testi(Colori c, String nome, Widget sotto) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(nome, style: inter(14.5, peso: w600, colore: c.t)),
            sotto
          ]);

  /// La riga di cui si aspettano i tasti. [gia] è il nome di chi li usa già.
  Widget _aspetta(Colori c, String nome, String gia) {
    final Widget testo;
    if (_sbaglio.isNotEmpty) {
      testo = Text(_sbaglio, style: inter(13, colore: c.rosso));
    } else if (gia.isNotEmpty) {
      testo = Text(traduci('{} already uses these keys.', '\u2068$gia\u2069'),
          style: inter(13, colore: c.rosso));
    } else if (_mods.isNotEmpty) {
      testo = Text('${scriviTasti(_mods)} …',
          textDirection: TextDirection.ltr, style: inter(13, colore: c.vt));
    } else {
      testo =
          Text(translate('Press the new keys'), style: inter(13, colore: c.vt));
    }
    final annulla =
        PaginaImp.piccolo(translate('Cancel'), _smetti, tono: Tono.testo);
    return Focus(
        canRequestFocus: false,
        skipTraversal: true,
        // chi va altrove ha cambiato idea, e il fuoco resta dov'è andato
        onFocusChange: (si) => si ? null : setState(() => _nuova = null),
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) {
            return KeyEventResult.ignored;
          }
          _smetti();
          return KeyEventResult.handled;
        },
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Focus(
                    focusNode: _ascolta,
                    onKeyEvent: _premuto,
                    onKey: (_, e) {
                      if (!isGtkAltGraph(e)) return KeyEventResult.ignored;
                      setState(
                          () => _nonVa(LogicalKeyboardKey.altGraph.keyLabel));
                      return KeyEventResult.handled;
                    },
                    child: _testi(
                        c, nome, Semantics(liveRegion: true, child: testo)))),
            if (gia.isEmpty) ...[const SizedBox(width: 8), annulla]
          ]),
          if (gia.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  Pulsante(translate('Replace'),
                      alto: 36, tono: Tono.verde, vai: _scrivi),
                  annulla
                ]))
        ]));
  }
}
