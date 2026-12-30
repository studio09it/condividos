import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/kb_layout_type_chooser.dart';
import 'package:flutter_hbb/models/state_model.dart';

import 'comandi_sessione.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'scorciatoie.dart';
import 'stile.dart';

// CondividOS: cosa c'è nei menu della barra di un collegamento. Una voce che
// per quel computer non vale non compare; una che ora non si può usare resta
// spenta.

/// Una scelta in vista, larga quanto il menu.
Voce sceltaVoce<T>(
        String dire, List<(T, String)> voci, T scelto, void Function(T)? vai,
        {double sopra = 0}) =>
    Voce.pezzo((_) => Padding(
        padding: EdgeInsets.fromLTRB(8, sopra, 8, 6),
        child: Segmenti<T>(voci,
            dire: translate(dire),
            scelto: scelto,
            vai: vai,
            lati: 6,
            intero: true)));

Voce _tendina(String nome, List<(String, String)> voci, String scelto,
        void Function(String)? vai, {String altrimenti = ''}) =>
    Voce.pezzo((_) => _Riga(
        translate(nome),
        Tendina(voci,
            dire: translate(nome),
            scelto: scelto,
            altrimenti: altrimenti,
            vai: vai),
        ferma: vai == null));

Voce _cursore(ComandiSessione s, String chiave, String nome, num letto,
        {required num da,
        required num a,
        num passo = 5,
        num? terzo,
        String Function(int)? scritto,
        required void Function(int)? vai}) =>
    Voce.pezzo((_) => Cursore(
        nome: translate(nome),
        dire: translate(nome),
        valore: s.ora(chiave, letto.toDouble()),
        da: da.toDouble(),
        a: a.toDouble(),
        passo: passo.toDouble(),
        terzo: terzo?.toDouble(),
        scritto: (v) => scritto?.call(v.round()) ?? '${v.round()}%',
        vai: vai == null ? null : (v) => s.tieni(chiave, v),
        // al computer lo si dice quando il cursore si ferma
        fine: (v) => vai?.call(v.round())));

/// Gli interruttori di questo menu che valgono qui: nome in toolbar.dart,
/// testo, spiegazione, e se di là l'opzione dice il contrario («Muto»).
List<Voce> _interruttori(ComandiSessione s,
    List<(String nome, String testo, String? sotto, bool contrario)> quali) {
  final tutti = s.interruttori;
  return [
    for (final (nome, testo, sotto, contrario) in quali)
      if (tutti[nome] case final t?)
        Voce(translate(testo),
            sotto: sotto == null ? null : translate(sotto),
            fine: tastiDi(nome),
            acceso: s.ora(nome, t.value) != contrario,
            vai: t.onChanged == null
                ? null
                : () {
                    final v = !s.ora(nome, t.value);
                    t.onChanged!(v);
                    s.mostra(nome, v);
                  })
  ];
}

List<Voce> vociAzioni(ComandiSessione s) {
  final azioni = s.azioni, pi = s.pi, tasti = s.ffi.inputModel;
  Voce? voce(String nome, String icona, String testo,
      {void Function(VoidCallback fai)? come,
      (String, String, VoidCallback)? accanto}) {
    if (!azioni.containsKey(nome)) return null;
    final fai = azioni[nome];
    return Voce(translate(testo),
        icona: icona,
        fine: tastiDi(nome),
        ferma: fai == null,
        accanto: accanto,
        vai: fai == null || come == null ? fai : () => come(fai));
  }

  final fermi = BlockInputState.find(s.id).value;
  final telefono = s.modello.isPeerAndroid;
  final suImmagine = s.ffi.dialogManager.mobileActionsOverlayVisible.value;
  final gruppi = <(String, List<Voce?>)>[
    (
      'Also open',
      [
        voce('Transfer file', 'file', 'Exchange files'),
        voce('View camera', 'cam', 'Camera'),
        voce('Terminal', 'term', 'Terminal'),
        voce('TCP tunneling', 'tunnel', 'Tunnel')
      ]
    ),
    (
      'Send',
      [
        voce(kShortcutActionSendCtrlAltDel, 'tasti', 'Insert Ctrl + Alt + Del',
            come: s.inviato),
        voce('OS Password', 'lucchetto', 'OS Password',
            come: s.password,
            accanto: (
              'matita',
              translate('Change the system password'),
              s.cambiaPassword
            )),
        voce(kShortcutActionSendClipboardKeystrokes, 'appunti', 'Copied text',
            come: s.testoCopiato)
      ]
    ),
    (
      telefono ? 'Phone' : 'Other computer',
      [
        if (telefono &&
            s.normale &&
            s.modello.keyboard &&
            versionCmp(pi.version, '1.2.7') >= 0) ...[
          Voce(translate('Back'), icona: 'sx', vai: tasti.onMobileBack),
          Voce(translate('Home'), icona: 'casa', vai: tasti.onMobileHome),
          Voce(translate('Open apps'), icona: 'punti', vai: tasti.onMobileApps),
          // il volume si tocca più volte di fila
          Voce(translate('Volume up'),
              icona: 'piu', resta: true, vai: tasti.onMobileVolumeUp),
          Voce(translate('Volume down'),
              icona: 'meno', resta: true, vai: tasti.onMobileVolumeDown),
          Voce(translate('Power'), icona: 'spegni', vai: tasti.onMobilePower)
        ],
        voce(kShortcutActionInsertLock, 'lucchetto', 'Insert Lock',
            come: s.blocca),
        voce(kShortcutActionToggleBlockInput, 'mouse',
            fermi ? 'Unblock user input' : 'Block user input',
            come: s.fermaMouse),
        voce('Request Elevation', 'scudo', 'Administrator permissions'),
        voce(kShortcutActionRestartRemote, 'spegni', 'Restart'),
        voce(kShortcutActionSwitchSides, 'scambia', 'Switch Sides'),
        if (telefono)
          Voce(translate('Show its buttons over the image'),
              acceso: suImmagine,
              vai: () => s.ffi.dialogManager
                  .setMobileActionsOverlayVisible(!suImmagine))
      ]
    ),
    (
      'This connection',
      [
        voce(kShortcutActionScreenshot, 'foto', 'Take screenshot',
            come: s.fotografa),
        voce('Note', 'matita', 'Write a note'),
        voce(kShortcutActionRefresh, 'giro', 'Reload the image',
            come: s.ricaricaImmagine),
        voce('wayland-keyboard-input-reset-choice-tip', 'tasti',
            'wayland-keyboard-input-reset-choice-tip')
      ]
    )
  ];
  return [
    for (final (titolo, voci) in gruppi)
      if (voci.any((v) => v != null)) ...[
        Voce(translate(titolo)),
        ...voci.whereType<Voce>()
      ]
  ];
}

List<Voce> vociSchermo(ComandiSessione s) {
  final stile = s.ora('stile', s.stile);
  final qualita = s.ora('qualita', s.qualita);
  final oscuro = s.modoOscuro;
  return [
    Voce(translate('Size')),
    sceltaVoce(
        'Size',
        [
          (kRemoteViewStyleAdaptive, translate('Fit')),
          (kRemoteViewStyleOriginal, translate('Actual size')),
          (kRemoteViewStyleCustom, translate('My choice'))
        ],
        stile,
        s.scegliStile),
    if (stile == kRemoteViewStyleCustom)
      _cursore(s, 'scala', 'Size', s.scala,
          da: kScaleCustomMinPercent,
          a: kScaleCustomMaxPercent,
          passo: 1,
          terzo: kScaleCustomPivotPercent,
          vai: s.scegliScala),
    if (stile == kRemoteViewStyleOriginal && s.adattabile)
      Voce(translate('Adjust Window'), icona: 'vista', vai: s.adattaFinestra),
    Voce(translate('Quality')),
    sceltaVoce(
        'Quality',
        [
          (kRemoteImageQualityBest, translate('Sharp')),
          (kRemoteImageQualityBalanced, translate('Balanced')),
          (kRemoteImageQualityLow, translate('Fast')),
          (kRemoteImageQualityCustom, translate('My choice'))
        ],
        qualita,
        s.scegliQualita),
    if (qualita == kRemoteImageQualityCustom) ...[
      _cursore(s, 'nitidezza', 'Quality', s.nitidezza,
          da: kMinQuality, a: s.finoA, vai: s.scegliNitidezza),
      if (s.conFps)
        _cursore(s, 'fps', 'Images per second', s.fps,
            da: kMinFps, a: kMaxFps, scritto: (v) => '$v', vai: s.scegliFps),
      if (s.conOltre)
        Voce(translate('Also above 100%'),
            acceso: s.oltre, vai: () => s.scegliOltre(!s.oltre))
    ],
    ..._interruttori(s, const [
      (kShortcutActionToggleMute, 'Audio', null, true),
      (kShortcutActionToggleDisableClipboard, 'Copy and paste', null, true),
      (
        kShortcutActionToggleEnableFileCopyPaste,
        'Copy and paste files',
        null,
        false
      ),
      (kShortcutActionToggleShowRemoteCursor, 'Show its cursor', null, false)
    ]),
    if (oscuro != null)
      Voce(translate('Black out its screen'),
          acceso: s.oscurato.isNotEmpty,
          vai: oscuro.onChanged == null
              ? null
              : () => s.oscura(oscuro, s.oscurato.isEmpty)),
    ..._interruttori(s, const [
      (
        kShortcutActionToggleLockAfterSessionEnd,
        'Lock after session end',
        null,
        false
      )
    ]),
    Voce(translate('Advanced'),
        fine: translate('Advanced'),
        coda: Builder(
            builder: (context) => ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                // la telecamera non ha una risoluzione da scegliere
                child: Text(
                    s.conMisura
                        ? translate('codec, resolution')
                        : translate('codec, resolution')
                            .split(RegExp('[,،、，]'))
                            .first,
                    textAlign: TextAlign.end,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: inter(13, colore: Colori.di(context).t2)))),
        altre: () => _avanzate(s))
  ];
}

List<Voce> _avanzate(ComandiSessione s) {
  final stile = s.ora('stile', s.stile);
  final siSposta =
      stile == kRemoteViewStyleOriginal || stile == kRemoteViewStyleCustom;
  final scorrimento = s.ora('scorrimento', s.scorrimento);
  final oscuri = s.modiOscuro, aggiunti = s.aggiunti.length;
  final adesso = s.misuraDiAdesso;
  return [
    if (s.codec.isNotEmpty)
      _tendina('Codec', s.codec, s.codecScelto, s.scegliCodec,
          altrimenti: translate('Auto')),
    if (s.conMisura)
      _tendina('Resolution', [for (final m in s.misure) (m.$1, m.$2)], s.misura,
          (v) {
        final m = s.misure.firstWhere((m) => m.$1 == v);
        s.scegliMisura(m.$3, m.$4, v);
      }, altrimenti: adesso == null ? '' : '${adesso.$1} × ${adesso.$2}'),
    if (s.conMisura && s.misuraLibera)
      Voce.pezzo((_) => _Riga(translate('resolution_custom_tip'),
          _MisuraAMano(adesso ?? (0, 0), s.scegliMisura))),
    if (siSposta)
      _tendina(
          'If the screen is bigger',
          [
            (kRemoteScrollStyleAuto, translate('ScrollAuto')),
            (kRemoteScrollStyleBar, translate('Scrollbar')),
            (kRemoteScrollStyleEdge, translate('ScrollEdge'))
          ],
          scorrimento,
          s.scorre ? s.scegliScorrimento : null),
    if (oscuri.length > 1)
      _tendina(
          'How to black it out',
          [for (final m in oscuri) (m.nome!, (m.child as Text).data!)],
          s.modoOscuro!.nome!,
          oscuri.every((m) => m.onChanged == null)
              ? null
              : (v) =>
                  s.scegliModoOscuro(oscuri.firstWhere((m) => m.nome == v))),
    if (siSposta && scorrimento == kRemoteScrollStyleEdge)
      _cursore(s, 'bordo', 'Edge width', s.bordo,
          da: 20,
          a: 150,
          scritto: (v) => traduci('{} pixels', v),
          vai: s.scorre ? s.scegliBordo : null),
    if (s.conAggiunti) ...[
      Voce.pezzo((_) => _Riga(
          translate('Added screens'),
          Passi(aggiunti,
              meno: s.togliSchermo,
              piu: s.aggiungiSchermo,
              direMeno: translate('Remove a screen'),
              direPiu: translate('Add a screen')),
          sotto: translate('For computers without a monitor.'))),
      if (aggiunti > 1)
        Voce(translate('Plug out all'),
            resta: true,
            ferma: s.togliTuttiGliSchermi == null,
            vai: s.togliTuttiGliSchermi)
    ],
    ..._interruttori(s, const [
      (kShortcutActionToggleTrueColor, 'True color (4:4:4)', null, false),
      (kShortcutActionToggleZoomCursor, 'Zoom cursor', null, false),
      (
        kShortcutActionToggleFollowRemoteCursor,
        'Follow its cursor',
        null,
        false
      ),
      (
        kShortcutActionToggleFollowRemoteWindow,
        'Follow remote window focus',
        null,
        false
      )
    ]),
    if (s.pi.isSupportMultiDisplay && s.piuSchermi)
      Voce(
          translate(s.normale
              ? 'One window for each of its screens'
              : 'One window for each camera'),
          acceso: s.ora('separate', s.finestreSeparate),
          vai: s.cambiaFinestreSeparate),
    ..._interruttori(s, const [
      (
        'Use all my displays for the remote session',
        'Use all my displays for the remote session',
        null,
        false
      ),
      (kShortcutActionToggleQualityMonitor, 'Show quality monitor', null, false)
    ])
  ];
}

List<Voce> vociTastiera(ComandiSessione s) {
  final ci = s.modi, mio = s.modello.showMyCursor;
  final modi = [
    for (final (m, testo) in const [
      (kKeyMapMode, 'Same key'),
      (kKeyTranslateMode, 'Same letter')
    ])
      if (ci.contains(m)) (m, translate(testo))
  ];
  return [
    if (modi.length > 1) ...[
      Voce(translate('Keys arrive as')),
      sceltaVoce('Keyboard mode', modi, s.ora('modo', s.modo),
          s.guarda ? null : s.scegliModo),
      Voce.pezzo((_) => Builder(
          builder: (context) => Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: fermo(
                  s.guarda,
                  Text(
                      translate(
                          'If a wrong character arrives, try Same letter.'),
                      style: inter(12.5,
                          alto: 1.35, colore: Colori.di(context).t2))))))
    ],
    ..._interruttori(s, const [
      (
        kShortcutActionToggleSwapCtrlCmd,
        'Swap control-command key',
        null,
        false
      ),
      (
        kShortcutActionToggleReverseMouseWheel,
        'Reverse mouse wheel',
        null,
        false
      ),
      (
        kShortcutActionToggleSwapLeftRightMouse,
        'swap-left-right-mouse',
        null,
        false
      )
    ]),
    if (s.conMioPuntatore)
      Voce(translate('Show my cursor'),
          sotto: translate(
              'Whoever is there sees where you point. Mouse and keyboard stay theirs.'),
          fine: tastiDi(kShortcutActionToggleShowMyCursor),
          acceso: mio,
          vai: () => s.mostraMioPuntatore(!mio)),
    ..._interruttori(s, const [
      (
        kShortcutActionToggleRelativeMouseMode,
        'Mouse for games and 3D',
        'The cursor stays locked in the window.',
        false
      )
    ]),
    _cursore(s, 'trackpad', 'Trackpad speed', s.ffi.inputModel.trackpadSpeed,
        da: kMinTrackpadSpeed,
        a: kMaxTrackpadSpeed,
        vai: s.guarda ? null : s.scegliTrackpad),
    if (_seNonArrivano(s).isNotEmpty)
      Voce(translate('If the keys come out wrong'),
          fine: translate('If the keys come out wrong'),
          altre: () => _seNonArrivano(s))
  ];
}

List<Voce> _seNonArrivano(ComandiSessione s) {
  final modi = s.modi, semplice = s.ora('modo', s.modo) == kKeyLegacyMode;
  return [
    if (s.conForma)
      _tendina(
          'Local keyboard type',
          [('ISO', translate('European')), ('Not ISO', translate('American'))],
          // finché non si sceglie vale come americana
          KBLayoutType.value == 'ISO' ? 'ISO' : 'Not ISO',
          s.guarda ? null : s.scegliForma),
    if (s.lettori.isNotEmpty)
      _tendina('Read the keys', s.lettori, stateGlobal.getInputSource(),
          s.guarda ? null : s.scegliLettore),
    if (modi.contains(kKeyLegacyMode) && modi.length > 1)
      Voce(translate('Simple mode'),
          sotto: translate('For old versions, or if some keys do not arrive.'),
          acceso: semplice,
          vai: s.guarda
              ? null
              : () => s.scegliModo(semplice ? modi.first : kKeyLegacyMode))
  ];
}

/// Un nome e il suo comando a fine riga. Il nome va a capo, il comando prende
/// al massimo tre quinti della riga. Con [ferma] si smorza anche il nome.
class _Riga extends StatelessWidget {
  const _Riga(this.testo, this.figlio, {this.sotto, this.ferma = false});
  final String testo;
  final String? sotto;
  final Widget figlio;
  final bool ferma;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: LayoutBuilder(
          builder: (context, spazio) => Row(children: [
                Expanded(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      fermo(ferma, Text(testo)),
                      if (sotto != null)
                        Text(sotto!,
                            style: inter(12.5,
                                alto: 1.35, colore: Colori.di(context).t2))
                    ])),
                const SizedBox(width: 12),
                ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: spazio.maxWidth * .6),
                    child: figlio)
              ])));
}

/// Una misura scritta a mano, per uno schermo aggiunto.
class _MisuraAMano extends StatefulWidget {
  const _MisuraAMano(this.adesso, this.vai);
  final (int, int) adesso;
  final void Function(int, int) vai;

  @override
  State<_MisuraAMano> createState() => _MisuraAManoState();
}

class _MisuraAManoState extends State<_MisuraAMano> {
  late int _largo = widget.adesso.$1, _alto = widget.adesso.$2;

  // un menu non ha sotto un Material, e i campi di testo lo vogliono
  Widget _cifra(int valore, String dire, void Function(int) cambia) => Material(
      type: MaterialType.transparency,
      child: Cifra('$valore', dire: translate(dire), formati: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4)
      ], scrivi: (v) async {
        final n = int.tryParse(v) ?? 0;
        if (n > 0) setState(() => cambia(n));
      }));

  @override
  Widget build(BuildContext context) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _cifra(_largo, 'Width', (v) => _largo = v),
        const Text(' × '),
        _cifra(_alto, 'Height', (v) => _alto = v),
        const SizedBox(width: 6),
        PulsanteIcona('ok',
            dire: translate('Apply'), vai: () => widget.vai(_largo, _alto))
      ]));
}
