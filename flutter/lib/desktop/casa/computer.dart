import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'forme.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: un computer nella finestra principale, come riquadro o come riga.

/// L'ID come si legge. Con questi spazi non va a capo, e nelle lingue da destra
/// a sinistra i gruppi di cifre restano nel loro ordine.
String idIntero(String id) => formatID(id).replaceAll(' ', '\u00a0');

/// Un indirizzo (192.168.1.20, ufficio.local:21118) al posto dell'ID, che dopo
/// la @ può avere il suo server.
bool eIndirizzo(String id) => RegExp(r'^[^@]*[.:]').hasMatch(id);

/// «ID 482 913 207»; un indirizzo resta com'è.
String conId(String id) => eIndirizzo(id) ? idIntero(id) : 'ID ${idIntero(id)}';

/// Il nome da mostrare: quello scelto, quello del computer, oppure l'ID.
String nomePc(Peer p) => p.alias.isNotEmpty
    ? p.alias
    : p.hostname.isNotEmpty
        ? p.hostname
        : idIntero(p.id);

String utentePc(Peer p) {
  hideUsernameOnCard ??=
      bind.mainGetBuildinOption(key: kHideUsernameOnCard) == 'Y';
  return hideUsernameOnCard! ? '' : p.username;
}

/// Il disegno al posto dello schermo: dell'altro computer non abbiamo
/// un'anteprima. Senza ID è uno schermo spento.
class Schermo extends StatelessWidget {
  const Schermo(this.id, {Key? key, this.raggio = 14, this.largo = false})
      : super(key: key);
  final String? id;
  final double raggio;

  /// Riempie il posto che ha, invece di avere le proporzioni di uno schermo.
  final bool largo;

  @override
  Widget build(BuildContext context) {
    final dipinto = CustomPaint(
        painter: _Dipinto(id, Colori.di(context), raggio),
        child: const SizedBox.expand());
    return largo ? dipinto : AspectRatio(aspectRatio: 1.6, child: dipinto);
  }
}

class _Dipinto extends CustomPainter {
  const _Dipinto(this.id, this.c, this.raggio);
  final String? id;
  final Colori c;
  final double raggio;

  @override
  void paint(Canvas canvas, Size size) {
    final tutto = Offset.zero & size;
    final angoli = RRect.fromRectAndRadius(tutto, Radius.circular(raggio));
    final d = id == null ? null : Disegno(id!);
    canvas
      ..save()
      ..clipRRect(angoli)
      ..drawRect(tutto, Paint()..color = d?.fondo ?? c.spento)
      ..translate(size.width / 2, size.height / 2)
      ..scale(max(size.width / 160, size.height / 100));
    if (d == null) {
      for (final s in strisceSpente) {
        canvas.drawPath(s, Paint()..color = c.spento2);
      }
    } else {
      for (final (forma, colori) in [(d.a, d.coloriA), (d.b, d.coloriB)]) {
        canvas.drawPath(
            forma,
            Paint()
              ..shader = LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: colori,
                      stops: const [0, .5, 1])
                  .createShader(const Rect.fromLTRB(-70, -50, 70, 50)));
      }
    }
    canvas
      ..restore()
      ..drawRRect(
          angoli.deflate(.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = d == null ? c.orloSpento : const Color(0x1FFFFFFF));
  }

  @override
  bool shouldRepaint(_Dipinto prima) =>
      prima.id != id || prima.c != c || prima.raggio != raggio;
}

class _Logo extends StatelessWidget {
  const _Logo(this.platform, this.colore);
  final String platform;
  final Color colore;

  @override
  Widget build(BuildContext context) {
    final filtro = ColorFilter.mode(colore, BlendMode.srcIn);
    if (platform.isEmpty) {
      return SvgPicture.string(
          "<svg viewBox='0 0 24 24'><path d='M4.5 4h15A2.5 2.5 0 0 1 22 6.5v8a2.5 2.5 0 0 1-2.5 2.5H14v2h2.5a1 1 0 0 1 0 2h-9a1 1 0 0 1 0-2H10v-2H4.5A2.5 2.5 0 0 1 2 14.5v-8A2.5 2.5 0 0 1 4.5 4Z'/></svg>",
          width: 14,
          height: 14,
          excludeFromSemantics: true,
          colorFilter: filtro);
    }
    return ColorFiltered(
        colorFilter: filtro, child: getPlatformImage(platform, size: 14));
  }
}

String _etichette(Peer pc) => '${translate('Tags')}: ${pc.tags.join(', ')}';

/// Le etichette di un computer, come pallini.
class Pallini extends StatelessWidget {
  const Pallini(this.pc, {Key? key}) : super(key: key);
  final Peer pc;

  @override
  Widget build(BuildContext context) {
    return Aiuto(
        _etichette(pc),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, tag) in pc.tags.take(3).indexed)
            Padding(
                padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 4),
                child:
                    Pallino(gFFI.abModel.getCurrentAbTagColor('$tag'), lato: 9))
        ]));
  }
}

/// Quello che riquadro e riga hanno in comune.
abstract class _Computer extends StatelessWidget {
  const _Computer(this.pc,
      {Key? key,
      required this.acceso,
      required this.scelto,
      required this.vai,
      required this.menu,
      required this.pallini,
      required this.corpoNome})
      : super(key: key);

  final Peer pc;

  /// Acceso, spento, oppure non si sa (senza rete): allora resta a colori e lo
  /// stato non si scrive.
  final bool? acceso;

  /// Scelto o no mentre si selezionano più computer; altrimenti null.
  final bool? scelto;
  final VoidCallback vai;

  /// Apre il menu sotto il pulsante, o nel punto premuto col tasto destro.
  final void Function(Rect) menu;
  final bool pallini;
  final double corpoNome;

  bool get spento => acceso == false;
  String get stato => translate(acceso! ? 'Switched on' : 'Switched off');

  /// Tutto quello che si vede, per chi usa un lettore di schermo.
  String get dire => [
        scelto == null ? traduci('Connect to {}', nomePc(pc)) : nomePc(pc),
        if (acceso != null) stato,
        if (utentePc(pc).isNotEmpty) utentePc(pc),
        if (pc.note.isNotEmpty) pc.note,
        if (pallini && pc.tags.isNotEmpty) _etichette(pc)
      ].join(', ');

  Widget nome(Colori c) => Text(nomePc(pc),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: bricolage(corpoNome,
          peso: w600, alto: 1.3, stretto: -.005, colore: spento ? c.t2 : c.t));

  Widget altro() => Builder(
      builder: (context) => PulsanteIcona('punti',
          dire: traduci('More about {}', nomePc(pc)),
          vai: () => menu(rettangolo(context))));

  void destro(Offset punto) => menu(punto & Size.zero);

  /// La casella di quando se ne scelgono più d'uno.
  Widget _spunta(Colori c) {
    final chiaroSpento = spento && c == Colori.chiari;
    return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: scelto!
                ? Colori.v
                : chiaroSpento
                    ? c.p1
                    : const Color(0x8C06070B),
            borderRadius: BorderRadius.circular(8),
            border: scelto!
                ? null
                : Border.all(
                    width: 1.5,
                    color: chiaroSpento ? c.t2 : const Color(0xBFFFFFFF))),
        child: scelto! ? const Icona('ok', lato: 18, colore: Colori.sv) : null);
  }
}

class Riquadro extends _Computer {
  const Riquadro(Peer pc,
      {Key? key,
      required bool? acceso,
      required bool? scelto,
      required VoidCallback vai,
      required void Function(Rect) menu,
      required bool pallini,
      required double corpoNome})
      : super(pc,
            key: key,
            acceso: acceso,
            scelto: scelto,
            vai: vai,
            menu: menu,
            pallini: pallini,
            corpoNome: corpoNome);

  /// Quanto è alto sotto lo schermo.
  static double sotto(double corpoNome) =>
      (9 + corpoNome * 1.3 + 13.5 * 1.4 + 1).ceilToDouble();

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final connetti = translate('Connect');
    final largoVai = larghezza(connetti, inter(14, peso: w700)) + 50;
    final utente = utentePc(pc);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Tocco(
          vai: vai,
          destro: destro,
          dire: dire,
          scelto: scelto,
          raggio: 14,
          preme: false,
          figlio: (context, sopra, fuoco) {
            final su = sopra && scelto == null;
            return AnimatedContainer(
                duration: durata(context, 200),
                curve: const Cubic(.2, .8, .3, 1),
                transform: Matrix4.translationValues(0, su ? -3 : 0, 0),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: scelto == true
                        ? [
                            const BoxShadow(color: Colori.v, spreadRadius: 6),
                            BoxShadow(color: c.bg, spreadRadius: 3)
                          ]
                        : [
                            BoxShadow(
                                color: su ? c.ombra : c.ombra.withOpacity(0),
                                blurRadius: 30,
                                offset: Offset(0, su ? 14 : 0))
                          ]),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(children: [
                      Schermo(spento ? null : pc.id),
                      PositionedDirectional(
                          start: 8,
                          bottom: 8,
                          child: Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color:
                                      spento ? null : const Color(0xFF0B0D12),
                                  borderRadius: BorderRadius.circular(8)),
                              child: _Logo(pc.platform,
                                  spento ? c.t2 : const Color(0xFFF3F0EA)))),
                      if (scelto == null)
                        PositionedDirectional(
                            start: 0,
                            bottom: 0,
                            child: AnimatedSlide(
                                duration: durata(context, 220),
                                curve: const Cubic(.2, .8, .3, 1),
                                offset: Offset(
                                    sopra || fuoco
                                        ? 0
                                        : (daDestra(context) ? 1.01 : -1.01),
                                    0),
                                child: ClipPath(
                                    clipper: Taglio(
                                        taglioRiquadro, daDestra(context)),
                                    child: Container(
                                        width: largoVai,
                                        height: 36,
                                        color: Colori.v,
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                                start: 14),
                                        child: Text(connetti,
                                            style: inter(14,
                                                peso: w700,
                                                colore: Colori.sv)))))),
                      if (scelto != null)
                        PositionedDirectional(
                            end: 10, top: 10, child: _spunta(c))
                    ])));
          }),
      const SizedBox(height: 9),
      Padding(
          padding: const EdgeInsetsDirectional.only(start: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                // anche il nome si preme; alla tastiera e al lettore di schermo
                // basta il disegno
                child: ExcludeSemantics(
                    child: ExcludeFocus(
                        child: Tocco(
                            vai: vai,
                            destro: destro,
                            preme: false,
                            figlio: (_, __, ___) => Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Aiuto(
                                          {
                                            nomePc(pc),
                                            if (pc.hostname.isNotEmpty)
                                              pc.hostname,
                                            if (nomePc(pc) != idIntero(pc.id))
                                              conId(pc.id),
                                            if (pc.note.isNotEmpty) pc.note
                                          }.join('. '),
                                          nome(c)),
                                      Row(children: [
                                        if (acceso != null) ...[
                                          Text(stato,
                                              style: inter(13.5,
                                                  peso: acceso! ? w600 : w500,
                                                  colore:
                                                      acceso! ? c.vt : c.t2)),
                                          const SizedBox(width: 8)
                                        ],
                                        Flexible(
                                            child: Text(utente,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    inter(13.5, colore: c.t2))),
                                        if (pallini && pc.tags.isNotEmpty) ...[
                                          if (utente.isNotEmpty)
                                            const SizedBox(width: 8),
                                          Pallini(pc)
                                        ]
                                      ])
                                    ]))))),
            const SizedBox(width: 4),
            altro()
          ]))
    ]);
  }
}

/// Le colonne dell'elenco che ci stanno nella finestra.
class Colonne {
  Colonne(double finestra)
      : id = finestra >= 700,
        utente = finestra >= 900,
        stato = finestra >= 480 ? 112 : 92,
        mini = finestra >= 480 ? 58 : 46,
        lato = finestra >= 480 ? 10 : 0;
  final bool id, utente;
  final double stato, mini, lato;

  /// Una riga con le colonne al loro posto.
  Widget riga(Widget nome, Widget? id, Widget? utente, Widget? stato,
          Widget? altro) =>
      Row(children: [
        Expanded(child: nome),
        SizedBox(width: lato),
        if (this.id) _cella(148, id),
        if (this.utente) _cella(170, utente),
        _cella(this.stato, stato),
        SizedBox(
            width: 46,
            child:
                Align(alignment: AlignmentDirectional.centerEnd, child: altro))
      ]);

  Widget _cella(double largo, Widget? figlio) => SizedBox(
      width: largo,
      child: Padding(
          padding: EdgeInsetsDirectional.only(start: 10, end: lato),
          child: Align(
              alignment: AlignmentDirectional.centerStart, child: figlio)));
}

class Riga extends _Computer {
  const Riga(Peer pc,
      {Key? key,
      required bool? acceso,
      required bool? scelto,
      required VoidCallback vai,
      required void Function(Rect) menu,
      required bool pallini,
      required double corpoNome,
      required this.colonne,
      required this.nota})
      : super(pc,
            key: key,
            acceso: acceso,
            scelto: scelto,
            vai: vai,
            menu: menu,
            pallini: pallini,
            corpoNome: corpoNome);

  final Colonne colonne;
  final bool nota;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final riga = Tocco(
        vai: vai,
        destro: destro,
        dire: '$dire, ${conId(pc.id)}',
        scelto: scelto,
        raggio: 8,
        dentro: true,
        // attorno alla riga, non sopra la miniatura
        margine: const EdgeInsetsDirectional.only(start: -11, end: -11),
        preme: false,
        figlio: (context, sopra, _) => Container(
            height: 56,
            decoration: BoxDecoration(
                color: scelto == true
                    ? c.p2
                    : sopra
                        ? c.p1
                        : null,
                border: Border(top: BorderSide(color: c.ln))),
            child: colonne.riga(
                Row(children: [
                  Container(
                      width: colonne.mini,
                      decoration: scelto == true
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(7),
                              boxShadow: [
                                  const BoxShadow(
                                      color: Colori.v, spreadRadius: 4),
                                  BoxShadow(color: c.p2, spreadRadius: 2)
                                ])
                          : null,
                      child: Schermo(spento ? null : pc.id, raggio: 7)),
                  SizedBox(width: colonne.mini == 58 ? 13 : 10),
                  // larghi uguali: i nomi partono tutti dallo stesso punto
                  SizedBox(
                      width: 16,
                      child: Center(child: _Logo(pc.platform, c.t2))),
                  const SizedBox(width: 8),
                  Flexible(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        nome(c),
                        if (nota && pc.note.isNotEmpty)
                          Text(pc.note.replaceAll('\n', ' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: inter(12.5, colore: c.t2))
                      ])),
                  if (pallini && pc.tags.isNotEmpty) ...[
                    const SizedBox(width: 13),
                    Pallini(pc)
                  ]
                ]),
                Text(idIntero(pc.id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(14, colore: c.t2).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()])),
                Text(utentePc(pc),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(14, colore: c.t2)),
                acceso == null
                    // non si sa: vuota sembrerebbe rotta
                    ? ExcludeSemantics(
                        child: Text('–', style: inter(14, colore: c.t2)))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Pallino(acceso! ? Colori.v : c.t2, vuoto: spento),
                        const SizedBox(width: 7),
                        Flexible(
                            child: Text(stato,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inter(14, colore: acceso! ? c.t : c.t2)))
                      ]),
                scelto == null ? null : _spunta(c))));
    if (scelto != null) return riga;
    // fuori dalla riga: dentro, un lettore di schermo non li troverebbe
    return Stack(children: [
      riga,
      PositionedDirectional(
          end: 0, top: 0, bottom: 0, child: Center(child: altro()))
    ]);
  }
}
