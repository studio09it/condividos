import 'package:flutter/material.dart';
import 'package:flutter_hbb/models/file_model.dart';

import 'file_testi.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: una riga dell'elenco dei file, nei colori del suo lato.

/// I colori di un lato: questo computer li ha al contrario, come nella finestra
/// principale.
class Tinte {
  Tinte(Colori c, bool qui)
      : fondo = qui ? c.mio : c.p1,
        t = qui ? c.mt : c.t,
        t2 = qui ? c.mt2 : c.t2,
        sopra = qui ? c.mp : c.p2,
        scelta = qui ? c.mp : c.p3,
        verde = qui ? c.mv : c.vt;

  /// Fondo, testo, testo secondario, riga sotto il mouse, riga scelta e pulsanti
  /// sotto il mouse, fuoco.
  final Color fondo, t, t2, sopra, scelta, verde;
}

class RigaFile extends StatelessWidget {
  const RigaFile(this.e, this.k, this.lingua,
      {Key? key,
      required this.scelta,
      required this.conData,
      required this.orlo,
      required this.clic,
      required this.spunta,
      required this.apri,
      required this.menu})
      : super(key: key);
  final Entry e;
  final Tinte k;
  final MaterialLocalizations lingua;
  final bool scelta, conData;

  /// Il contorno: si vede se è la riga corrente e si usa la tastiera.
  final Decoration orlo;
  final VoidCallback clic, spunta, apri;
  final void Function(Offset dove) menu;

  static const alta = 42.0;

  /// Quanto è larga una colonna; senza «Modificato» si allargano le altre.
  static int parti(SortBy colonna, bool conData) => switch (colonna) {
        SortBy.name => conData ? 53 : 68,
        SortBy.modified => 22,
        _ => conData ? 25 : 32
      };

  @override
  Widget build(BuildContext context) {
    final quando = e.modifiedTime > 0 ? e.lastModified() : null;
    final peso = e.isFile ? quantoPesa(e.size, lingua) : (e.isDrive ? '' : '–');
    final secondo = TextStyle(color: k.t2);
    return Aiuto(
        [
          e.name,
          if (quando != null)
            '${lingua.formatFullDate(quando)}, '
                '${lingua.formatTimeOfDay(TimeOfDay.fromDateTime(quando), alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat)}',
          if (e.isFile) peso
        ].join('\n'),
        Tocco(
            vai: clic,
            destro: menu,
            scelto: scelta,
            preme: false,
            figlio: (context, sopra, _) => Container(
                color:
                    scelta ? k.scelta : (sopra ? k.sopra : Colors.transparent),
                foregroundDecoration: orlo,
                child: Row(children: [
                  Expanded(
                      flex: parti(SortBy.name, conData),
                      child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                              start: 9, end: 8),
                          child: Row(children: [
                            e.isDrive
                                ? const SizedBox(width: 34)
                                : _spunta(context),
                            const SizedBox(width: 2),
                            Icona(
                                e.isFile
                                    ? 'doc'
                                    : (e.isDrive ? 'disco' : 'cartella'),
                                lato: 19),
                            const SizedBox(width: 10),
                            Flexible(
                                child: Text(e.name,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    textDirection: TextDirection.ltr)),
                            if (!e.isFile) _apri(context)
                          ]))),
                  if (conData)
                    Expanded(
                        flex: parti(SortBy.modified, conData),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                                quando == null ? '' : giornoDi(quando, lingua),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: secondo))),
                  Expanded(
                      flex: parti(SortBy.size, conData),
                      child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                              start: 8, end: 16),
                          child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(peso,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.ltr,
                                  style: secondo))))
                ]))));
  }

  Widget _spunta(BuildContext context) => Tocco(
      vai: spunta,
      destro: menu,
      dire: traduci('Select {}', chiuso(context, e.name)),
      acceso: scelta,
      preme: false,
      figlio: (context, sopra, _) => SizedBox(
          width: 34,
          height: alta,
          child: Center(
              child: Opacity(
                  opacity: scelta || sopra ? 1 : .55,
                  child: Spunta(scelta, lato: 20, colore: k.t)))));

  Widget _apri(BuildContext context) => Tocco(
      vai: apri,
      dire: traduci('Open {}', chiuso(context, e.name)),
      preme: false,
      figlio: (context, sopra, _) => SizedBox(
          width: 27,
          height: alta,
          child: Center(
              child: Opacity(
                  opacity: sopra ? 1 : .6,
                  child: const Icona('dx', lato: 15)))));
}
