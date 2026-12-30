import 'dart:math';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/main.dart' show kWindowId;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;

import 'impostazioni.dart' show cercaImpostazione;
import 'menu.dart';
import 'pezzi.dart' show CampoCerca;
import 'primo_avvio.dart';
import 'stile.dart';

// CondividOS: la finestra principale nuova, vista da fuori: barra e misure.

/// Se c'è la finestra nuova. Le versioni che fanno una cosa sola (solo
/// ricevere, solo controllare) tengono quella di prima.
bool get finestraNuova =>
    isDesktop && !bind.isIncomingOnly() && !bind.isOutgoingOnly();

/// La misura voluta, ma che entri nello schermo con un filo di margine.
Future<Size> cheEntri(double largo, double alto) async {
  try {
    final s = await window_size.getCurrentScreen();
    if (s == null) return Size(largo, alto);
    // lo schermo è in pixel veri su Windows, e su GNOME con Wayland se non ha
    // le scale frazionarie (come in remote_toolbar.dart)
    final veri = isWindows ||
        isLinux &&
            bind.mainCurrentIsWayland() &&
            await bind.mainGetCommon(key: 'gnome-monitor-layout-mode') ==
                'physical';
    final libero = s.visibleFrame.size / (veri ? s.scaleFactor : 1);
    return Size(min(largo, libero.width - 24), min(alto, libero.height - 24));
  } catch (e) {
    // si è prima di mostrare la finestra: un errore qui la lascerebbe nascosta
    debugPrint('Schermo: $e');
    return Size(largo, alto);
  }
}

/// Sotto questa misura non ci sta: non si stringe oltre, e una più piccola
/// salvata dalla versione di prima si allarga.
Future<void> misuraMinima() async {
  // su Windows la misura conta anche i bordi invisibili
  final minima =
      isWindows ? await cheEntri(456, 528) : await cheEntri(440, 520);
  await windowManager.setMinimumSize(minima);
  final ora = await windowManager.getSize();
  if (ora.width < minima.width || ora.height < minima.height) {
    // era vicina a un bordo? allargata, uscirebbe dallo schermo
    await _inMezzo(
        Size(max(ora.width, minima.width), max(ora.height, minima.height)));
  }
}

/// La misura della prima volta.
Future<void> primaMisura() async => _inMezzo(await cheEntri(1000, 680));

/// Non con center(): su Linux conterebbe ancora la misura di prima.
Future<void> _inMezzo(Size misura) =>
    windowManager.setSizeAlignment(misura, Alignment.center);

/// Marchio, piano e Impostazioni; con le Impostazioni aperte, come si torna
/// indietro. Sta al posto della barra del titolo: da qui si sposta la finestra.
class Barra extends StatefulWidget {
  const Barra(this.schede, {Key? key}) : super(key: key);
  final DesktopTabController schede;

  static const alta = 52.0;

  @override
  State<Barra> createState() => _BarraState();
}

class _BarraState extends State<Barra> with WindowListener {
  /// A schermo intero il Mac toglie i semafori.
  bool _intero = false;

  @override
  void initState() {
    super.initState();
    if (!isMacOS) return;
    windowManager.addListener(this);
    RdPlatformChannel.instance.centerTrafficLights();
  }

  @override
  void dispose() {
    if (isMacOS) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() => setState(() => _intero = true);

  @override
  void onWindowLeaveFullScreen() => setState(() => _intero = false);

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final scuro = Theme.of(context).brightness == Brightness.dark;
    final comandi = Comandi.servono;
    return SizedBox(
        height: Barra.alta,
        child: ColoredBox(
            color: c.bg,
            child: LayoutBuilder(builder: (context, spazio) {
              final w = spazio.maxWidth, stretta = w < 480;
              return Stack(children: [
                const Positioned.fill(child: Presa()),
                Padding(
                    // i semafori stanno a sinistra anche nelle lingue da destra
                    padding: EdgeInsets.only(
                        left: isMacOS && !_intero ? 90 : 0,
                        right: isMacOS ? 12 : 0),
                    child: Row(children: [
                      SizedBox(
                          width: isMacOS && !_intero
                              ? 0
                              : (stretta && comandi ? 14 : 19)),
                      Expanded(
                          child: Obx(() =>
                              widget.schede.state.value.selectedTabInfo.key ==
                                      kTabLabelSettingPage
                                  // accanto ai comandi c'è meno posto
                                  ? _indietro(c, w < (comandi ? 560 : 480))
                                  : primoAvvio.value
                                      ? _dopo(c)
                                      : _principale(c, scuro, w))),
                      if (comandi) ...[
                        SizedBox(width: stretta ? 0 : 4),
                        Comandi(stretti: stretta, chiudi: windowManager.close)
                      ] else if (!isMacOS)
                        const SizedBox(width: 12)
                    ]))
              ]);
            })));
  }

  Widget _indietro(Colori c, bool stretta) => Row(children: [
        Expanded(
            flex: stretta ? 1 : 2,
            child: Align(
                alignment: AlignmentDirectional.centerStart,
                // il bordo del testo, non quello del pulsante, in riga con il
                // resto
                child: Transform.translate(
                    offset: Offset(daDestra(context) ? 7 : -7, 0),
                    child: Pulsante(translate('Settings'),
                        tono: Tono.testo,
                        icona: 'sx',
                        colore: c.t,
                        sopra: c.p2,
                        alto: 36,
                        corpo: 15,
                        spazio: 4,
                        raggio: 11,
                        lati:
                            const EdgeInsetsDirectional.only(start: 7, end: 13),
                        aiuto: translate('Back'),
                        vai: () => widget.schede.remove(
                            widget.schede.state.value.tabs.indexWhere(
                                (t) => t.key == kTabLabelSettingPage)))))),
        const SizedBox(width: 8),
        Expanded(
            flex: stretta ? 1 : 3,
            child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: CampoCerca(cercaImpostazione,
                        dire: translate('Search a setting'),
                        esempio: translate('Search')))))
      ]);

  /// Durante il primo avvio: rimandare si può sempre.
  Widget _dopo(Colori c) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Pulsante(translate("I'll do it later"),
          tono: Tono.testo,
          colore: c.t,
          lati: const EdgeInsets.symmetric(horizontal: 10),
          vai: finisciPrimoAvvio));

  Widget _principale(Colori c, bool scuro, double w) => Row(children: [
        IgnorePointer(
            child: Row(children: [
          SvgPicture.asset(
              'assets/${scuro ? 'simbolo-su-scuro' : 'simbolo'}.svg',
              width: 27,
              excludeFromSemantics: true),
          if (w >= 700)
            Padding(
                padding: const EdgeInsetsDirectional.only(start: 9),
                child: Text(bind.mainGetAppNameSync(),
                    style: inter(15, peso: w700, colore: c.t, spazio: -.15)))
        ])),
        const SizedBox(width: 10),
        Expanded(
            child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child:
                    bind.isDisableAccount() ? null : _Piano(invito: w >= 560))),
        // se le impostazioni sono bloccate, dentro restano le Informazioni
        Padding(
            padding: EdgeInsetsDirectional.only(start: w < 480 ? 4 : 10),
            child: PulsanteIcona('ingranaggio',
                grande: 21,
                dire: translate('Settings'),
                vai: DesktopTabPage.onAddSetting))
      ]);
}

/// Da dove si prende la finestra per spostarla; con due clic si ingrandisce.
/// [principale] vale anche per le finestre degli altri processi (chi riceve,
/// installazione); quelle dei collegamenti sono secondarie.
class Presa extends StatefulWidget {
  const Presa({Key? key, this.principale = true, this.ingrandisce = true})
      : super(key: key);
  final bool principale, ingrandisce;

  @override
  State<Presa> createState() => _PresaState();
}

class _PresaState extends State<Presa> {
  var _ultimoTocco = DateTime(0);

  // Come nella barra di prima (tabbar_widget.dart): il doppio clic si conta a
  // mano, perché onDoubleTap farebbe aspettare il clic singolo, e sul Mac la
  // finestra va resa di nuovo ferma dopo averla spostata.
  @override
  Widget build(BuildContext context) {
    void ferma() {
      if (isMacOS) setMovable(widget.principale, false);
    }

    return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final ora = DateTime.now();
          if (widget.ingrandisce &&
              ora.difference(_ultimoTocco).inMilliseconds <
                  bind.getDoubleClickTime()) {
            _ingrandisci(widget.principale);
          }
          _ultimoTocco = ora;
        },
        onPanStart: (_) => startDragging(widget.principale),
        onPanCancel: ferma,
        onPanEnd: (_) => ferma());
  }
}

void _ingrandisci(bool principale) =>
    toggleMaximize(principale).then((v) => stateGlobal.setMaximized(v));

/// Riduci a icona, ingrandisci, chiudi: su Windows e Linux li disegna l'app.
class Comandi extends StatelessWidget {
  const Comandi(
      {Key? key,
      this.principale = true,
      this.ingrandisce = true,
      this.stretti = false,
      this.alti = Barra.alta,
      required this.chiudi})
      : super(key: key);
  final bool principale, ingrandisce, stretti;
  final double alti;
  final VoidCallback chiudi;

  /// Sul Mac ci sono i semafori; con la finestra del sistema (Windows 7) i suoi.
  static bool get servono => !isMacOS && !kUseCompatibleUiMode;

  static const _rosso = Color(0xFFC42B1C);

  Widget _uno(IconData icona, String dire, VoidCallback vai) {
    final chiude = icona == IconFont.close;
    return Tocco(
        vai: vai,
        dire: translate(dire),
        aiuto: translate(dire),
        raggio: 0,
        dentro: true,
        preme: false,
        figlio: (context, sopra, _) {
          final c = Colori.di(context);
          return Container(
              width: stretti ? 40 : 46,
              height: alti,
              color: !sopra ? null : (chiude ? _rosso : c.p3),
              alignment: Alignment.center,
              child: CustomPaint(
                  size: const Size.square(10),
                  painter: _Segno(icona, sopra && chiude ? Colors.white : c.t,
                      MediaQuery.devicePixelRatioOf(context))));
        });
  }

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        _uno(
            IconFont.min,
            'Minimize',
            principale
                ? windowManager.minimize
                : WindowController.fromWindowId(kWindowId!).minimize),
        if (ingrandisce)
          Obx(() => _uno(
              stateGlobal.isMaximized.isTrue ? IconFont.restore : IconFont.max,
              stateGlobal.isMaximized.isTrue ? 'Restore' : 'Maximize',
              () => _ingrandisci(principale))),
        _uno(IconFont.close, 'Close', chiudi)
      ]);
}

/// Un segno di quei pulsanti, a tratti di pixel interi anche al 125 o al 150%:
/// quelli del carattere cadevano a cavallo di due, e sul chiaro quasi sparivano.
class _Segno extends CustomPainter {
  const _Segno(this.icona, this.colore, this.scala);
  final IconData icona;
  final Color colore;
  final double scala;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Paint()
      ..color = colore
      ..strokeWidth =
          icona == IconFont.close ? 1.2 : max(1, scala.floor()) / scala
      ..style = PaintingStyle.stroke
      ..isAntiAlias = icona == IconFont.close;
    final r = (Offset.zero & size).deflate(.5);
    if (icona == IconFont.close) {
      canvas.drawLine(r.topLeft, r.bottomRight, t);
      canvas.drawLine(r.topRight, r.bottomLeft, t);
    } else if (icona == IconFont.min) {
      canvas.drawLine(size.centerLeft(const Offset(0, .5)),
          size.centerRight(const Offset(0, .5)), t);
    } else if (icona == IconFont.restore) {
      final q = Rect.fromLTRB(r.left, r.top + 2, r.right - 2, r.bottom);
      canvas.drawRect(q, t);
      canvas.drawPath(
          Path()
            ..moveTo(q.left + 2, q.top)
            ..lineTo(q.left + 2, r.top)
            ..lineTo(r.right, r.top)
            ..lineTo(r.right, q.bottom - 2)
            ..lineTo(q.right, q.bottom - 2),
          t);
    } else {
      canvas.drawRect(r, t);
    }
  }

  @override
  bool shouldRepaint(_Segno prima) =>
      prima.icona != icona || prima.colore != colore || prima.scala != scala;
}

/// Il piano di chi è entrato; niente finché il sito non ha risposto.
class _Piano extends StatelessWidget {
  const _Piano({required this.invito});

  /// Ci sta anche «Passa a Pro».
  final bool invito;

  @override
  Widget build(BuildContext context) => Obx(() {
        final c = Colori.di(context);
        final u = gFFI.userModel;
        final piano = u.piano.value;
        if (!u.isLogin || piano.isEmpty) return const SizedBox.shrink();
        final pro = piano == 'pro';
        // stessi conti di pianoAccount, sui telefoni
        final limite = u.minutiFree.value;
        final resto =
            limite - (u.secondiUsati.value / 60).round().clamp(0, limite);
        final testo = pro
            ? translate('Pro plan')
            : resto > 0
                ? traduci('Minutes left: {}', resto)
                : translate('No minutes left today');
        final passa = translate('Upgrade to Pro');
        return Tocco(
            vai: pro
                ? () => DesktopSettingPage.switch2page(SettingsTabKey.account)
                : () =>
                    launchUrl(Uri.parse('https://condividos.com/area.html')),
            dire: pro ? testo : '$testo, $passa',
            aiuto: pro || invito ? null : passa,
            raggio: 15,
            figlio: (context, sopra, _) => Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    color: sopra ? c.p2 : null,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: c.ln)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: Text(testo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: inter(13, peso: w600, colore: c.t))),
                  if (!pro && invito)
                    Padding(
                        padding: const EdgeInsetsDirectional.only(start: 7),
                        child: Text(passa,
                            style: inter(13, peso: w600, colore: c.vt)))
                ])));
      });
}
