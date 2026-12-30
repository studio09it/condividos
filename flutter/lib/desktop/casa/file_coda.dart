import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:get/get.dart';

import 'entrata_pezzi.dart' show Sfuma;
import 'file_testi.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart';
import 'stile.dart';

// CondividOS: i trasferimenti, in fondo alla finestra dei file: una riga con il
// totale, e se si vuole tutto l'elenco.

/// Quanto spazio serve per i due computer uno accanto all'altro: una finestra di
/// 760, meno il bordo.
const perDue = 758.0;

/// Sta passando, o aspetta il suo turno.
bool inMoto(JobProgress j) =>
    j.state == JobState.inProgress || j.state == JobState.none;

/// Il totale di quello che c'è nella coda, da dire in una riga. Contano i
/// trasferimenti in moto e i finiti; interrotti, fermati, saltati e non riusciti
/// no.
class Totale {
  Totale(Iterable<JobProgress> lavori) {
    var versi = <bool>{}, versiFiniti = <bool>{};
    for (final j in lavori) {
      final moto = inMoto(j);
      if (j.type != JobType.transfer) {
        if (moto) elimina ??= j;
        if (j.state == JobState.error) sbagliati++;
      } else if (j.state == JobState.paused) {
        interrotti++;
      } else if (j.state == JobState.error) {
        sbagliati++;
      } else if (moto) {
        attivi++;
        versi.add(j.isRemoteToLocal);
        _byte += j.totalSize;
        _passati += min(j.finishedSize, j.totalSize);
        if (j.recvJobRes) velocita += j.speed;
      } else if (j.err == 'cancel') {
        fermati++;
      } else if (j.err.isEmpty) {
        finiti++;
        versiFiniti.add(j.isRemoteToLocal);
        _byte += j.totalSize;
        _passati += j.totalSize;
      }
    }
    if (versi.isEmpty) versi = versiFiniti;
    ricevo = versi.contains(true);
    invio = versi.contains(false);
  }

  int attivi = 0, finiti = 0, sbagliati = 0, interrotti = 0, fermati = 0;
  int _byte = 0, _passati = 0;

  /// Byte al secondo.
  double velocita = 0;
  bool invio = false, ricevo = false;

  /// L'eliminazione in corso, se c'è.
  JobProgress? elimina;

  /// A che punto si è: 2 di 5. Alla fine, quanti sono arrivati.
  (int, int) get conta => attivi > 0
      ? (finiti + 1, finiti + attivi)
      : elimina != null
          ? (_fatti(elimina!), elimina!.fileCount)
          : (finiti, finiti + sbagliati);

  /// Da 0 a 1; null se non c'è niente da misurare. Finché qualcosa è in moto
  /// non arriva mai a 1.
  double? get parte {
    final (n, tutti) = conta;
    if (attivi > 0) {
      return min(.99, _byte > 0 ? _passati / _byte : (n - 1) / tutti);
    }
    return tutti > 0 ? n / tutti : null;
  }
}

/// Manda [voci] nella cartella aperta dall'altra parte. Se niente è in moto i
/// finiti lasciano la coda: il totale è quello di questo invio.
bool passa(FileController da, SelectedItems voci) {
  final dove = da.getOtherSideDirectoryData();
  final cartella = dove.directory.path;
  // fra i dischi non si mette niente
  if (cartella.isEmpty || dove.options.isWindows && cartella == '/') {
    dici(translate('First open the folder where you want to put them'),
        bene: false);
    return false;
  }
  final lavori = da.jobController.jobTable;
  if (!lavori.any(inMoto)) {
    lavori.removeWhere((j) => j.state == JobState.done);
  }
  da.sendFiles(voci, dove);
  return true;
}

/// Quanti file di [j] sono già a posto. Con un errore il numero è quello del
/// file che non è riuscito, non dell'ultimo a posto.
int _fatti(JobProgress j) {
  final n = j.fileNum + (j.recvJobRes && j.state != JobState.error ? 1 : 0);
  return max(0, min(n, j.fileCount));
}

class Coda extends StatefulWidget {
  const Coda(this.ffi, this.id,
      {Key? key, required this.larga, required this.bassa})
      : super(key: key);
  final FFI ffi;
  final String id;

  /// Quanto è larga la finestra, e se è così bassa da stringere l'elenco.
  final double larga;
  final bool bassa;

  @override
  State<Coda> createState() => _CodaState();
}

class _CodaState extends State<Coda> {
  bool _aperta = false;
  JobController get _lavori => widget.ffi.fileModel.jobController;

  void _togli(bool Function(JobProgress) quali) {
    final via = _lavori.jobTable.where(quali).toSet();
    _lavori.jobTable.removeWhere(via.contains);
    for (final j in via) {
      // i finiti il nucleo non li ha già più
      if (j.state != JobState.done) _lavori.cancelJob(j.id);
    }
  }

  void _riprendi(Iterable<JobProgress> quali) {
    for (final j in quali.toList()) {
      _lavori.resumeJob(j.id);
    }
    dici(translate('It resumes from where it was'));
  }

  /// Il nome di quello che si era interrotto, e quanti altri.
  String get _interrotti {
    final l = _lavori.jobTable.where((j) => j.state == JobState.paused);
    final primo = chiuso(context, _nome(l.first));
    return l.length == 1 ? primo : '$primo +${l.length - 1}';
  }

  bool get _altroWindows =>
      widget.ffi.fileModel.remoteController.options.value.isWindows;

  /// Quello di partenza.
  String _nome(JobProgress j) =>
      nomeDi(j.jobName, j.isRemoteToLocal ? _altroWindows : isWindows);

  /// Il titolo della riga e come si accorcia.
  (String, String) _titolo(Totale t, String nome) {
    if (t.attivi > 0) {
      final verso = t.invio && t.ricevo
          ? 'Exchanging'
          : (t.ricevo ? 'Receiving' : 'Sending');
      final con = switch (verso) {
        'Exchanging' => 'Exchanging with {}',
        'Receiving' => 'Receiving from {}',
        _ => 'Sending to {}'
      };
      return (traduci(con, nome), translate(verso));
    }
    final testo = t.elimina != null
        ? translate('Deleting files')
        : t.sbagliati > 0
            ? traduci('Failed: {}', t.sbagliati)
            : translate(t.finiti > 0
                ? 'Finished'
                : t.interrotti > 0
                    ? 'Interrupted last time'
                    : t.fermati > 0
                        ? 'Stopped'
                        : 'Skipped');
    return (testo, testo);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final lavori = List.of(_lavori.jobTable);
        // i messaggi stanno sopra la riga della coda, anche di quella di
        // un'altra scheda
        sottoMessaggi = 92;
        if (lavori.isEmpty) return const SizedBox(height: 14);
        final c = Colori.di(context), l = linguaDi(context);
        final nome = chiuso(context, nomeScheda(widget.id, widget.ffi));
        final stretta = widget.larga < perDue;
        final lati = stretta ? 16.0 : 24.0;
        final t = Totale(lavori);
        final soloFermi = t.conta.$2 == 0;
        return Padding(
            padding: EdgeInsets.fromLTRB(
                lati, _aperta ? 8 : 12, lati, stretta ? 14 : 16),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_aperta) ...[
                    _elenco(lavori, l),
                    const SizedBox(height: 10)
                  ],
                  _riga(c, l, t, nome, widget.larga - lati * 2),
                  if (!soloFermi) ...[
                    const SizedBox(height: 10),
                    Barretta(t.parte, dire: translate('All transfers'))
                  ]
                ]));
      });

  Widget _riga(
      Colori c, MaterialLocalizations l, Totale t, String nome, double ci) {
    final stile = inter(14, peso: w600, colore: c.t);
    final cifre = inter(14, colore: c.t2)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final (n, tutti) = t.conta;
    final velocita = t.attivi == 0
        ? ''
        : chiuso(context,
            '${(t.parte! * 100).floor()}%, ${quantoPesa(t.velocita, l)}/s');
    final moto = t.attivi > 0 || t.elimina != null;
    final soloInterrotti = !moto && tutti == 0 && t.interrotti > 0;
    final conta = soloInterrotti
        ? _interrotti
        : (tutti == 0 ? '' : traduciDue('{} of #', n, tutti));
    final pulsanti = [
      if (soloInterrotti)
        Pulsante(translate('Resume'),
            alto: 34,
            raggio: 10,
            vai: () => _riprendi(
                _lavori.jobTable.where((j) => j.state == JobState.paused))),
      // «Togli» da solo, in tante lingue, è la stessa parola di «Elimina»
      Pulsante(
          translate(moto
              ? 'Cancel'
              : soloInterrotti
                  ? 'Remove'
                  : 'Remove from the list'),
          alto: 34,
          raggio: 10, vai: () {
        _togli((j) => soloInterrotti || j.state != JobState.paused);
        dici(translate(moto ? 'Canceled' : 'Removed from the list'),
            bene: !moto);
      })
    ];

    // le misure: si accorcia il titolo, poi i numeri vanno sotto
    final (lungo, corto) = _titolo(t, nome);
    final fisse = 26.0 +
        larghezza(conta, cifre) +
        // la velocità cambia di continuo: il posto è sempre quello più grande
        (velocita.isEmpty ? 0 : larghezza('100%, 1.023 MB/s', cifre) + 10) +
        pulsanti.fold<double>(
            0, (a, p) => a + 42 + larghezza(p.testo, inter(14, peso: w600))) +
        20;
    bool ciSta(String titolo) => fisse + larghezza(titolo, stile) <= ci;
    final titolo = widget.larga >= 560 && ciSta(lungo) ? lungo : corto;
    final sotto = !ciSta(titolo);
    final scritta = Semantics(
        liveRegion: true,
        child: Text(sotto ? lungo : titolo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: !moto && t.sbagliati > 0
                ? stile.copyWith(color: c.rosso)
                : stile));
    return Row(children: [
      Transform.translate(
          offset: Offset(daDestra(context) ? 8 : -8, 0),
          child: PulsanteIcona(_aperta ? 'giu' : 'alto',
              grande: 18,
              dire: translate('All transfers'),
              vai: () => setState(() => _aperta = !_aperta))),
      const SizedBox(width: 2),
      if (sotto)
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
              scritta,
              if ('$conta$velocita'.isNotEmpty)
                Text(
                    [
                      if (conta.isNotEmpty) conta,
                      if (velocita.isNotEmpty) velocita
                    ].join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: cifre.copyWith(fontSize: 13))
            ]))
      else ...[
        scritta,
        if (conta.isNotEmpty) const SizedBox(width: 10),
        Text(conta, style: cifre),
        const Spacer(),
        Text(velocita, style: cifre)
      ],
      for (final p in pulsanti) ...[const SizedBox(width: 10), p]
    ]);
  }

  static const _altaRiga = 50.0;

  Widget _elenco(List<JobProgress> lavori, MaterialLocalizations l) {
    final versi = {
      for (final j in lavori)
        if (j.type == JobType.transfer) j.isRemoteToLocal
    };
    final viste = min(widget.bassa ? 2 : 4, lavori.length);
    return SizedBox(
        // righe intere: di una tagliata la × sembrerebbe un'altra cosa. Almeno
        // due: uno scatto di rotella su Windows ne salta altrettante
        height: _altaRiga * viste,
        child: Sfuma(ListView.builder(
            itemExtent: _altaRiga,
            itemCount: lavori.length,
            itemBuilder: (context, i) {
              final j = lavori[i];
              // il nucleo ne passa uno alla volta per verso
              final primo = lavori.firstWhereOrNull((x) =>
                  inMoto(x) &&
                  x.type == j.type &&
                  x.isRemoteToLocal == j.isRemoteToLocal);
              return _Lavoro(j,
                  altroWindows: _altroWindows,
                  aspetta: inMoto(j) &&
                      !identical(j, primo) &&
                      j.finishedSize == 0 &&
                      j.fileNum == 0,
                  conVerso: versi.length > 1,
                  linea: i > 0,
                  lingua: l,
                  riprendi: () => _riprendi([j]),
                  togli: () => _togli((x) => identical(x, j)));
            })));
  }
}

/// Una riga dell'elenco dei trasferimenti.
class _Lavoro extends StatelessWidget {
  const _Lavoro(this.j,
      {required this.altroWindows,
      required this.aspetta,
      required this.conVerso,
      required this.linea,
      required this.lingua,
      required this.riprendi,
      required this.togli});
  final JobProgress j;
  final bool altroWindows, aspetta, conVerso, linea;
  final MaterialLocalizations lingua;
  final VoidCallback riprendi, togli;

  String _stato(BuildContext context) {
    final trasferisce = j.type == JobType.transfer;
    final finito = j.state == JobState.done && j.err.isEmpty;
    final va = inMoto(j) && !aspetta;
    String peso(int byte) => chiuso(context, quantoPesa(byte, lingua));
    return [
      switch (j.state) {
        JobState.paused => translate('Interrupted last time'),
        JobState.error => motivo(j.err),
        JobState.done => translate(j.err == 'cancel'
            ? 'Stopped'
            : j.err == 'skipped'
                ? 'Skipped'
                : 'Finished'),
        _ => translate(aspetta
            ? 'Waiting'
            : trasferisce
                ? 'In progress'
                : 'Deleting files')
      },
      // una cartella
      if (j.fileCount > 1 && (trasferisce || va))
        traduciDue(
            '{} of # files', finito ? j.fileCount : _fatti(j), j.fileCount),
      if (trasferisce && j.totalSize > 0)
        if (va)
          traduciDue('{} of #', peso(min(j.finishedSize, j.totalSize)),
              peso(j.totalSize))
        else if (j.fileCount > 1)
          peso(j.totalSize)
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final trasferisce = j.type == JobType.transfer;
    // il percorso è sempre quello di partenza
    final nome = trasferisce
        ? nomeDi(j.jobName, j.isRemoteToLocal ? altroWindows : isWindows)
        : j.fileName;
    final stato = _stato(context), fermo = !inMoto(j);
    return Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: linea
            ? BoxDecoration(border: Border(top: BorderSide(color: c.ln)))
            : null,
        child: Row(children: [
          if (conVerso || !trasferisce) ...[
            Icona(
                trasferisce ? (j.isRemoteToLocal ? 'scende' : 'su') : 'cestino',
                lato: 18,
                colore: c.t2),
            const SizedBox(width: 10)
          ],
          Expanded(
              child: Aiuto(
                  '${j.jobName}\n$stato',
                  Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(nome,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: inter(14, peso: w600, colore: c.t)),
                        Text(stato,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(13,
                                colore:
                                    j.state == JobState.error ? c.rosso : c.t2))
                      ]))),
          if (j.state == JobState.paused) ...[
            const SizedBox(width: 12),
            Pulsante(translate('Resume'), alto: 32, raggio: 10, vai: riprendi)
          ],
          const SizedBox(width: 12),
          PulsanteIcona('x',
              grande: 16,
              dire: traduci(fermo ? 'Remove {} from the list' : 'Cancel {}',
                  chiuso(context, nome)),
              vai: togli)
        ]));
  }
}
