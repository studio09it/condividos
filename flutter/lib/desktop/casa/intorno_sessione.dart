import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/common/widgets/overlay.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

import 'avvisi_sessione.dart' show avvisoAspetta;
import 'barra_sessione.dart' show barraInBasso;
import 'chat.dart';
import 'computer.dart';
import 'file_testi.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: quello che sta intorno all'immagine dell'altro computer: la chat
// con la chiamata a voce, la foto dello schermo, i dati del collegamento, i
// tasti di un telefono Android.

/// Quanto stanno lontani dai bordi: in alto, o in basso se la si è messa lì,
/// c'è la barra dei comandi, e sotto di lei può esserci un avviso.
EdgeInsets _margini(BuildContext context, FFI? ffi) {
  final basso = barraInBasso(ffi).value;
  final avviso = ffi == null || avvisoAspetta(context, ffi)
      ? 0
      : ffi.collegarsi.altoAvviso.value;
  return EdgeInsets.fromLTRB(14,
      (basso ? 14 : 62) + (avviso > 0 ? avviso + 8 : 0), 14, basso ? 62 : 14);
}

/// Di quanto alzarsi per non stare sui tasti Android, che sono in basso in
/// mezzo: solo se lì accanto un riquadro [largo] così non ci sta.
double _sopraTasti(BuildContext context, FFI ffi, double largo) =>
    ffi.dialogManager.mobileActionsOverlayVisible.value &&
            ffi.ffiModel.isPeerAndroid &&
            MediaQuery.sizeOf(context).width / 2 < largo + 124
        ? 62
        : 0;

BoxDecoration _riquadro(Colori c, double raggio) => BoxDecoration(
        color: c.p1,
        borderRadius: BorderRadius.circular(raggio),
        border: Border.all(color: c.ln),
        boxShadow: [
          BoxShadow(color: c.ombra, blurRadius: 40, offset: const Offset(0, 16))
        ]);

/// Un riquadro che si trascina e non esce mai dalla finestra. Il posto si
/// ricorda come parte dello spazio libero (da -1 a 1): vale anche quando la
/// finestra cambia misura, e da destra a sinistra si specchia.
class Spostabile extends StatefulWidget {
  const Spostabile(this.posto, this.ffi,
      {Key? key, required this.prima, required this.figlio})
      : super(key: key);
  final DraggableKeyPosition posto;
  final FFI? ffi;

  /// Dove sta finché nessuno lo sposta.
  final AlignmentDirectional prima;
  final Widget Function(BoxConstraints spazio, GestureDragUpdateCallback sposta)
      figlio;

  @override
  State<Spostabile> createState() => _SpostabileState();
}

class _SpostabileState extends State<Spostabile> {
  final _figlio = GlobalKey();
  late final _dove = ValueNotifier(widget.posto.isInvalid()
      ? widget.prima
      : AlignmentDirectional(widget.posto.pos.dx, widget.posto.pos.dy));

  @override
  void dispose() {
    _dove.dispose();
    super.dispose();
  }

  void _sposta(BoxConstraints spazio, Offset di) {
    final misura = _figlio.currentContext!.size!, dove = _dove.value;
    double nuovo(double da, double di, double libero) =>
        libero < 1 ? da : (da + di * 2 / libero).clamp(-1, 1).toDouble();
    _dove.value = AlignmentDirectional(
        nuovo(dove.start, daDestra(context) ? -di.dx : di.dx,
            spazio.maxWidth - misura.width),
        nuovo(dove.y, di.dy, spazio.maxHeight - misura.height));
    widget.posto.update(Offset(_dove.value.start, _dove.value.y));
  }

  @override
  Widget build(BuildContext context) => Obx(() => Padding(
      padding: _margini(context, widget.ffi),
      child: LayoutBuilder(builder: (context, spazio) {
        // trascinando si muove soltanto: dentro non cambia niente
        final figlio = KeyedSubtree(
            key: _figlio,
            child: widget.figlio(spazio, (d) => _sposta(spazio, d.delta)));
        return ValueListenableBuilder(
            valueListenable: _dove,
            builder: (_, dove, __) => Align(alignment: dove, child: figlio));
      })));
}

/// La chat di un collegamento, con sopra la foto dello schermo se è pronta.
class PannelloChat extends StatefulWidget {
  const PannelloChat(this.chat, {Key? key}) : super(key: key);
  final ChatModel chat;

  @override
  State<PannelloChat> createState() => _PannelloChatState();
}

class _PannelloChatState extends State<PannelloChat> {
  ChatModel get chat => widget.chat;
  Worker? _schede;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<DesktopTabController>()) return;
    // la tastiera è della scheda che si guarda: la chat di quella è pronta per
    // scrivere, quella di un'altra la lascia
    var inVista = chat.inVista;
    _schede = ever(Get.find<DesktopTabController>().state, (_) {
      if (inVista == chat.inVista) return;
      inVista = !inVista;
      if (!inVista) {
        chat.inputNode.nearestScope?.unfocus();
      } else if (chat.isWindowFocus.value) {
        chat.requestChatInputFocus();
      }
    });
  }

  @override
  void dispose() {
    _schede?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), ffi = chat.parent.target;
    if (ffi == null) return const SizedBox();
    return Obx(() => Padding(
        padding: EdgeInsets.only(bottom: _sopraTasti(context, ffi, 300)),
        child: _pannello(c, ffi)));
  }

  Widget _pannello(Colori c, FFI ffi) {
    final foto = FfiModel.fotoPronta.value == ffi.sessionId;
    return Spostabile(draggablePositions.chat, ffi,
        prima: AlignmentDirectional.bottomEnd, figlio: (spazio, sposta) {
      // la chiamata e quattro righe di testo ne occupano 330, la foto 130
      final poco = spazio.maxHeight < (foto ? 460 : 330);
      // scorre solo in una finestra così bassa che il campo non ci starebbe
      return SingleChildScrollView(
          reverse: true,
          clipBehavior: Clip.none,
          hitTestBehavior: HitTestBehavior.deferToChild,
          child: ConstrainedBox(
              constraints:
                  BoxConstraints(maxHeight: max(spazio.maxHeight, 200)),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _Foto(ffi, sotto: 10),
                    Flexible(
                        child: Listener(
                            onPointerDown: (_) => chat.attiva(),
                            // chi clicca la testata o un pulsante ora scrive
                            // qui: i tasti non vanno più all'altro computer
                            onPointerUp: (_) {
                              final campo = chat.inputNode;
                              if (campo.nearestScope?.hasFocus != true) {
                                campo.requestFocus();
                              }
                            },
                            child: Container(
                                width: min(300, spazio.maxWidth),
                                padding: const EdgeInsets.all(7),
                                decoration: _riquadro(c, 18),
                                child: _dentro(c, ffi, sposta, poco))))
                  ])));
    });
  }

  /// Con [poco] spazio il microfono non si sceglie, e il campo cresce meno.
  Widget _dentro(
          Colori c, FFI ffi, GestureDragUpdateCallback sposta, bool poco) =>
      FocusScope(
          child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, tasto) {
                // Esc chiude; ma chi scrive in giapponese o in cinese prima
                // annulla la parola che sta componendo
                if (tasto is! KeyDownEvent ||
                    tasto.logicalKey != LogicalKeyboardKey.escape ||
                    chat.textController.value.isComposingRangeValid) {
                  return KeyEventResult.ignored;
                }
                chat.hideChatWindowOverlay();
                return KeyEventResult.handled;
              },
              child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  label: translate('Chat'),
                  child: Material(
                      type: MaterialType.transparency,
                      child: DefaultTextStyle(
                          style: inter(14, colore: c.t),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            _testata(ffi, sposta),
                            const SizedBox(height: 8),
                            _Chiamata(chat, conMicrofono: !poco),
                            Flexible(
                                child:
                                    Chat(chat, alta: 210, righe: poco ? 2 : 4))
                          ]))))));

  Widget _testata(FFI ffi, GestureDragUpdateCallback sposta) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: sposta,
      child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, top: 2),
          child: Row(children: [
            Expanded(
                child: Text(translate('Chat'), style: inter(14, peso: w700))),
            // senza il permesso dell'audio si può chiedere lo stesso: chi è lì
            // sente, e il permesso conta solo per la sua voce
            Obx(() => chat.voiceCallStatus.value != VoiceCallStatus.notStarted
                ? const SizedBox()
                : PulsanteIcona('tel',
                    dire: translate('Start a voice call'),
                    grande: 18,
                    vai: () => bind.sessionRequestVoiceCall(
                        sessionId: chat.sessionId))),
            PulsanteIcona('x',
                dire: translate('Close the chat'),
                grande: 17,
                vai: chat.hideChatWindowOverlay)
          ])));
}

/// A che punto è la chiamata a voce, e come si annulla o si chiude.
class _Chiamata extends StatelessWidget {
  const _Chiamata(this.chat, {required this.conMicrofono});
  final ChatModel chat;
  final bool conMicrofono;

  @override
  Widget build(BuildContext context) => Obx(() {
        final stato = chat.voiceCallStatus.value;
        final aspetta = stato == VoiceCallStatus.waitingForResponse;
        if (!aspetta && stato != VoiceCallStatus.connected) {
          return const SizedBox();
        }
        final c = Colori.di(context);
        return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsetsDirectional.fromSTEB(13, 9, 9, 9),
            decoration: BoxDecoration(
                color: c.p3, borderRadius: BorderRadius.circular(14)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                  width: double.infinity,
                  // con parole lunghe il pulsante va a capo
                  child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icona('tel', lato: 18, colore: c.vt),
                          const SizedBox(width: 8),
                          Flexible(
                              child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                      translate(aspetta
                                          ? 'Waiting for an answer'
                                          : 'On a call'),
                                      style:
                                          inter(14, peso: w600, colore: c.t))))
                        ]),
                        Pulsante(translate(aspetta ? 'Cancel' : 'Hang up'),
                            tono: aspetta ? Tono.pannello : Tono.rosso,
                            fondo: aspetta ? c.p1 : null,
                            alto: 34,
                            lati: const EdgeInsets.symmetric(horizontal: 13),
                            vai: chat.closeVoiceCall)
                      ])),
              if (!aspetta && conMicrofono) const _Microfono()
            ]));
      });
}

/// Con quale microfono si parla; senza microfoni non c'è niente da scegliere.
class _Microfono extends StatefulWidget {
  const _Microfono();

  @override
  State<_Microfono> createState() => _MicrofonoState();
}

class _MicrofonoState extends State<_Microfono> {
  List<String> _tutti = const [];
  String _scelto = '';
  late final Timer _primo;

  @override
  void initState() {
    super.initState();
    // il nucleo mette il suo microfono subito dopo aver detto che si parla
    _primo = Timer(const Duration(milliseconds: 300), _leggi);
  }

  @override
  void dispose() {
    _primo.cancel();
    super.dispose();
  }

  Future<void> _leggi() async {
    final m = await AudioInput.getDevicesInfo(false, true);
    if (!mounted) return;
    setState(() {
      _tutti = m['devices'] as List<String>;
      _scelto = m['current'] as String;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_tutti.isEmpty) return const SizedBox();
    final dire = translate('Microphone');
    return Padding(
        padding: const EdgeInsets.only(top: 8),
        // arrivandoci col mouse si vedono anche le cuffie appena attaccate
        child: MouseRegion(
            onEnter: (_) => _leggi(),
            child: Tendina([for (final d in _tutti) (d, d)],
                dire: dire,
                scelto: _scelto,
                altrimenti: dire,
                alto: 34,
                intera: true,
                fondo: Colori.di(context).p1, vai: (d) async {
              await AudioInput.setDevice(d, false, true);
              await _leggi();
            })));
  }
}

/// La foto dello schermo appena arrivata, nell'angolo. Con la chat aperta sta
/// sopra di lei: la mostra [PannelloChat].
class FotoSessione extends StatelessWidget {
  const FotoSessione(this.ffi, {Key? key}) : super(key: key);
  final FFI ffi;

  @override
  Widget build(BuildContext context) => Positioned.fill(
      child: Obx(() => Padding(
          padding: _margini(context, ffi) +
              EdgeInsets.only(bottom: _sopraTasti(context, ffi, _Foto.largo)),
          child: Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: ffi.chatModel.chatAperta.value
                  ? const SizedBox()
                  : _Foto(ffi)))));
}

class _Foto extends StatefulWidget {
  const _Foto(this.ffi, {this.sotto = 0});
  final FFI ffi;
  final double sotto;

  /// Con i due pulsanti accanto, nelle parole di questa lingua.
  static double get largo =>
      250 +
      larghezza(translate('Save') + translate('Copy'), inter(14, peso: w600));

  @override
  State<_Foto> createState() => _FotoState();
}

class _FotoState extends State<_Foto> {
  bool _sceglie = false;

  Future<String> _nucleo(String azione) => bind.sessionHandleScreenshot(
      sessionId: widget.ffi.sessionId, action: azione);

  Future<void> _fai(String azione, String fatto) async {
    final errore = await _nucleo(azione);
    if (errore.isNotEmpty) {
      // la foto c'è ancora: si può riprovare da un'altra parte
      return dici(traduci('The screenshot was not saved: {}', errore),
          bene: false, tempo: const Duration(seconds: 6));
    }
    FfiModel.fotoPronta.value = null;
    dici(translate(fatto));
  }

  Future<void> _salva() async {
    setState(() => _sceglie = true);
    String? dove;
    try {
      dove = await FilePicker.platform.saveFile(
          dialogTitle: '${translate('Save as')}...',
          fileName:
              'screenshot_${DateTime.now().millisecondsSinceEpoch ~/ 1000}.png',
          allowedExtensions: ['png'],
          type: FileType.custom);
    } finally {
      if (mounted) setState(() => _sceglie = false);
    }
    if (dove != null) await _fai('0:$dove', 'Screenshot saved');
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        if (FfiModel.fotoPronta.value != widget.ffi.sessionId) {
          return const SizedBox();
        }
        final c = Colori.di(context);
        pulsante(String testo, Tono tono, VoidCallback vai) => Pulsante(testo,
            tono: tono,
            alto: 34,
            lati: const EdgeInsets.symmetric(horizontal: 13),
            vai: _sceglie ? null : vai);
        return Container(
            margin: EdgeInsets.only(bottom: widget.sotto),
            padding: const EdgeInsets.all(9),
            decoration: _riquadro(c, 18),
            child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                      width: 112, child: Schermo(widget.ffi.id, raggio: 10)),
                  const SizedBox(width: 14),
                  Flexible(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Semantics(
                            liveRegion: true,
                            child: Text(translate('Screenshot ready'),
                                style: inter(14, peso: w700, colore: c.t))),
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          pulsante(translate('Save'), Tono.verde, _salva),
                          pulsante(translate('Copy'), Tono.pannello,
                              () => _fai('1', 'Screenshot copied'))
                        ])
                      ])),
                  const SizedBox(width: 14),
                  DefaultTextStyle.merge(
                      style: TextStyle(color: c.t),
                      child: PulsanteIcona('x',
                          dire: translate('Discard the screenshot'),
                          grande: 17,
                          vai: _sceglie
                              ? null
                              : () {
                                  _nucleo('2');
                                  FfiModel.fotoPronta.value = null;
                                }))
                ]));
      });
}

/// Com'è il collegamento adesso, nell'angolo.
class DatiSessione extends StatelessWidget {
  const DatiSessione(this.ffi, {Key? key}) : super(key: key);
  final FFI ffi;

  @override
  Widget build(BuildContext context) => Positioned.fill(
      child: ListenableBuilder(
          listenable: ffi.qualityMonitorModel,
          builder: (context, _) => !ffi.qualityMonitorModel.show
              ? const SizedBox()
              : Obx(() => CustomSingleChildLayout(
                  delegate: _DiFronte(
                      _margini(context, ffi),
                      FfiModel.fotoPronta.value == ffi.sessionId
                          ? _Foto.largo
                          : (ffi.chatModel.chatAperta.value ? 300 : 0),
                      ffi.ffiModel.isPeerAndroid &&
                          ffi.dialogManager.mobileActionsOverlayVisible.value,
                      daDestra(context)),
                  child: _dati(context)))));

  Future<void> _togli() async {
    await bind.sessionToggleOption(
        sessionId: ffi.sessionId, value: 'show-quality-monitor');
    ffi.qualityMonitorModel.checkShowQualityMonitor(ffi.sessionId);
  }

  /// «4300.52kB/s» si legge «4,2 MB/s».
  static String? _velocita(BuildContext context, String? detta) {
    final kb = double.tryParse((detta ?? '').replaceFirst('kB/s', ''));
    if (kb == null) return detta;
    if (kb < 1000) return '${kb.round()}\u00a0kB/s';
    final mb = kb / 1024;
    // dove le migliaia hanno la virgola i decimali hanno il punto
    final segno =
        linguaDi(context).formatDecimal(1234567).contains(',') ? '.' : ',';
    return '${mb < 9.95 ? mb.toStringAsFixed(1).replaceFirst('.', segno) : mb.round()}\u00a0MB/s';
  }

  Widget _dati(BuildContext context) {
    final c = Colori.di(context), d = ffi.qualityMonitorModel.data;
    // se non arrivano immagini il ritardo è quello di prima: non vale più
    final fermo = (d.fps ?? '').replaceAll(RegExp('[ 0]'), '').isEmpty;
    final righe = [
      ('Speed', _velocita(context, d.speed)),
      ('Images per second', d.fps),
      ('Delay', d.delay == null ? null : '${fermo ? 0 : d.delay}\u00a0ms'),
      (
        'Bitrate',
        d.targetBitrate == null ? null : '${d.targetBitrate}\u00a0kb/s'
      ),
      ('Codec', d.codecFormat),
      ('Color', d.chroma)
    ];
    return Semantics(
        container: true,
        explicitChildNodes: true,
        label: translate('Connection data'),
        child: DefaultTextStyle(
            style: inter(13, colore: c.t),
            child: Stack(children: [
              // si guarda soltanto: il mouse arriva all'altro computer, che
              // lì sotto può avere il pulsante Start
              MouseRegion(
                  opaque: false,
                  cursor: SystemMouseCursors.basic,
                  child: IgnorePointer(
                      child: Container(
                          decoration: _riquadro(c, 14),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 10),
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 178),
                              child: IntrinsicWidth(
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                    for (final (i, (nome, valore))
                                        in righe.indexed)
                                      _riga(
                                          c, i, translate(nome), valore ?? '-')
                                  ])))))),
              PositionedDirectional(
                  top: 6,
                  end: 7,
                  child: PulsanteIcona('x',
                      dire: translate('Hide connection data'),
                      lato: 26,
                      grande: 15,
                      raggio: 8,
                      vai: _togli))
            ])));
  }

  Widget _riga(Colori c, int i, String nome, String valore) => Padding(
      // accanto alla prima riga c'è la ×
      padding:
          EdgeInsetsDirectional.only(top: i == 0 ? 0 : 3, end: i == 0 ? 24 : 0),
      child: MergeSemantics(
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(nome, style: TextStyle(color: c.t2))),
        const SizedBox(width: 18),
        // i valori cambiano ogni secondo: il riquadro non deve ballare. Le
        // immagini al secondo hanno due cifre, gli altri anche l'unità
        ConstrainedBox(
            constraints: BoxConstraints(minWidth: i == 1 ? 20 : 64),
            child: Align(
                alignment: AlignmentDirectional.centerEnd,
                widthFactor: 1,
                heightFactor: 1,
                child: Text(valore,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontWeight: w600,
                        fontFeatures: [FontFeature.tabularFigures()]))))
      ])));
}

/// In basso, dalla parte opposta a chat e foto. Se non ci stanno uno accanto
/// all'altro, sotto la barra dei comandi.
class _DiFronte extends SingleChildLayoutDelegate {
  const _DiFronte(this.margini, this.altro, this.tasti, this.daDestra);
  final EdgeInsets margini;

  /// Quanto è largo quello che c'è nell'altro angolo.
  final double altro;

  /// In mezzo ci sono i tasti Android.
  final bool tasti, daDestra;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints spazio) =>
      BoxConstraints.loose(margini.deflateSize(spazio.biggest));

  @override
  Offset getPositionForChild(Size finestra, Size dati) {
    final libero = min(finestra.width - margini.right - altro,
        tasti ? finestra.width / 2 - 100 : double.infinity);
    return Offset(
        daDestra ? finestra.width - margini.right - dati.width : margini.left,
        margini.left + dati.width + 10 > libero
            ? margini.top
            : finestra.height - margini.bottom - dati.height);
  }

  @override
  bool shouldRelayout(_DiFronte prima) =>
      prima.margini != margini ||
      prima.altro != altro ||
      prima.tasti != tasti ||
      prima.daDestra != daDestra;
}

/// I tasti di un telefono Android, che sul computer non ci sono.
class TastiAndroid extends StatelessWidget {
  const TastiAndroid(this.tasti, {Key? key}) : super(key: key);
  final DraggableMobileActions tasti;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    tasto(String icona, String dire, VoidCallback? vai) => PulsanteIcona(icona,
        dire: translate(dire), lato: 38, raggio: 11, vai: vai);
    return Spostabile(draggablePositions.tastiAndroid, tasti.ffi,
        prima: AlignmentDirectional.bottomCenter,
        figlio: (_, sposta) => GestureDetector(
            onPanUpdate: sposta,
            child: Container(
                padding: const EdgeInsets.all(6),
                decoration: _riquadro(c, 17),
                child: DefaultTextStyle(
                    style: inter(14, colore: c.t),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      tasto('sx', 'Back', tasti.onBackPressed),
                      const SizedBox(width: 2),
                      tasto('casa', 'Home', tasti.onHomePressed),
                      const SizedBox(width: 2),
                      tasto('punti', 'Open apps', tasti.onRecentPressed),
                      Container(
                          width: 1,
                          height: 22,
                          color: c.ln,
                          margin: const EdgeInsets.symmetric(horizontal: 5)),
                      tasto('giu', 'Hide the buttons', tasti.onHidePressed)
                    ])))));
  }
}
