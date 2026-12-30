import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/utils/download_paths.dart';

import 'file_testi.dart';
import 'finestrelle.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart';
import 'stile.dart';

// CondividOS: le domande della finestra dei file.

/// Dove andare, scritto a mano. Se non si apre lo dice qui, e sotto resta la
/// cartella di prima.
Future<void> chiediPercorso(FFI ffi, FileController di) => modulo(
    da: ffi.dialogManager,
    titolo: translate('Type the path'),
    campi: [
      Campo('',
          dire: translate('Type the path'),
          valore: di.directory.value.path,
          manca: 'Type the path',
          verso: TextDirection.ltr)
    ],
    pulsante: translate('Go'),
    fai: (valori) async {
      if (await di.openDirectory(valori[0])) return null;
      di.nonAperta.value = null;
      return (0, translate('It does not open: check the spelling'));
    });

Future<void> chiediCartella(FFI ffi, FileController di) => modulo(
    da: ffi.dialogManager,
    titolo: translate('Create Folder'),
    campi: [
      Campo(translate('Name'),
          esempio: traduci('For example {}', translate('Deliveries')),
          manca: 'The name is missing')
    ],
    pulsante: translate('Create'),
    fai: (valori) async {
      final no = await _nomeNo(ffi, di, valori[0]);
      if (no != null) return (0, no);
      final errore = await di.creaCartella(valori[0]);
      if (errore != null) return (0, motivo(errore));
      dici(translate('Folder created'));
      return null;
    });

Future<void> chiediNome(FFI ffi, FileController di, Entry voce) {
  final campo = Campo(translate('Name'),
      valore: voce.name,
      manca: 'The name is missing',
      verso: TextDirection.ltr);
  // di solito si cambia il nome, non il tipo di file
  final punto = voce.isFile ? voce.name.lastIndexOf('.') : -1;
  if (punto > 0) {
    campo.fuoco.addListener(() {
      if (!campo.fuoco.hasFocus || campo.testo.text != voce.name) return;
      // dopo che il campo ha scelto tutto da sé
      scheduleMicrotask(() => campo.testo.selection =
          TextSelection(baseOffset: 0, extentOffset: punto));
    });
  }
  return modulo(
      da: ffi.dialogManager,
      titolo: translate('Rename'),
      campi: [campo],
      pulsante: translate('Save'),
      fai: (valori) async {
        if (valori[0] == voce.name) return null;
        final no = await _nomeNo(ffi, di, valori[0], voce);
        if (no != null) return (0, no);
        final errore = await di.rinomina(voce, valori[0]);
        if (errore != null) return (0, motivo(errore));
        dici(translate('Name changed'));
        return null;
      });
}

/// Perché un nome nuovo non va bene, o null.
Future<String?> _nomeNo(FFI ffi, FileController di, String nome,
    [Entry? voce]) async {
  final windows = di.options.value.isWindows;
  final vietati = windows ? r'/ \ : * ? " < > |' : '/';
  if (vietati.split(' ').any(nome.contains)) {
    return traduci('In the name you cannot use {}', vietati);
  }
  if (!DownloadPaths.validName(nome, windows: windows)) {
    return translate('This name cannot be used');
  }
  var voci = di.directory.value.entries;
  if (!di.options.value.showHidden) {
    // anche i nascosti: prendere il nome di uno di quelli lo farebbe sparire
    try {
      voci = (await di.fileFetcher
              .fetchDirectory(di.directory.value.path, di.isLocal, true))
          .entries;
    } catch (_) {
      // si guarda almeno quello che si vede
    }
  }
  // solo Linux distingue le maiuscole
  final linux =
      di.isLocal ? isLinux : ffi.ffiModel.pi.platform == kPeerPlatformLinux;
  String chiave(String n) => linux ? n : n.toLowerCase();
  return voci.any((e) => e.name != voce?.name && chiave(e.name) == chiave(nome))
      ? translate('There is already something with this name here')
      : null;
}

/// Una sola domanda per tutto quello che si è scelto, poi elimina.
Future<void> chiediElimina(FFI ffi, String id, FileController di) {
  final voci = di.selectedItems.items.where((e) => !e.isDrive).toList();
  return ffi.dialogManager.show((_, chiudi, context) {
    final nome =
        voci.length == 1 ? voci.first.name : traduci('{} items', voci.length);
    // dice da quale computer, se non è questo
    final altro = di.isLocal ? null : chiuso(context, nomeScheda(id, ffi));
    final uno = chiuso(context, corto(nome));
    final String titolo;
    if (voci.length == 1) {
      titolo = altro == null
          ? traduci('Delete {}?', uno)
          : traduciDue('Delete {} from #?', uno, altro);
    } else {
      titolo = altro == null
          ? traduci('Delete the {} chosen items?', voci.length)
          : traduciDue(
              'Delete the {} chosen items from #?', voci.length, altro);
    }
    return _Elimina(titolo, di, voci, chiudi, (file, cartelle) async {
      chiudi();
      di.selectedItems.clear();
      if (await di.elimina(nome, file, cartelle)) dici(translate('Deleted'));
    });
  });
}

class _Elimina extends StatefulWidget {
  const _Elimina(this.titolo, this.di, this.voci, this.chiudi, this.fai);
  final String titolo;
  final FileController di;
  final List<Entry> voci;
  final VoidCallback chiudi;
  final void Function(List<Entry> file, List<Entry> cartelle) fai;

  @override
  State<_Elimina> createState() => _EliminaState();
}

class _EliminaState extends State<_Elimina> {
  /// Le cartelle vere: di un collegamento si toglie solo il collegamento.
  late final _cartelle =
      widget.voci.where((e) => e.isDirectory && !e.isDirLink).toList();

  /// Quello che c'è dentro; null finché si guarda.
  List<Entry>? _dentro;
  String? _errore;

  @override
  void initState() {
    super.initState();
    _guarda();
  }

  Future<void> _guarda() async {
    final dentro = <Entry>[];
    for (final c in _cartelle) {
      try {
        dentro.addAll(await widget.di.fileDentro(c));
        if (!mounted) return;
      } catch (e) {
        if (!mounted) return;
        return setState(() => _errore =
            '${traduci('{} does not open', chiuso(context, c.name))}. '
                '${perche('$e')}');
      }
    }
    // con il primo setState si aspetta: altrimenti si è ancora in initState
    if (_cartelle.isEmpty) {
      _dentro = dentro;
    } else {
      setState(() => _dentro = dentro);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dentro = _dentro, errore = _errore;
    final frasi = [
      if (dentro != null && _cartelle.isNotEmpty)
        dentro.isEmpty
            ? translate('There is nothing inside.')
            : dentro.length == 1
                ? translate('There is one file inside: it is deleted too.')
                : traduci('There are {} files inside: they are deleted too.',
                    dentro.length),
      translate(widget.voci.length == 1
          ? 'It does not go to the trash: you cannot get it back.'
          : 'They do not go to the trash: you cannot get them back.')
    ];
    return _Rossa(
        titolo: widget.titolo,
        corpo: [
          if (errore != null)
            Sbaglio(errore)
          else ...[
            if (dentro == null)
              Batte(figlio: Text(translate('Looking at what is inside'))),
            Text(frasi.join(' '))
          ]
        ],
        esc: widget.chiudi,
        grigio: (translate('Cancel'), widget.chiudi),
        rosso: (
          translate('Delete'),
          dentro == null
              ? null
              : () => widget.fai([
                    ...dentro,
                    ...widget.voci.where((e) => !_cartelle.contains(e))
                  ], _cartelle)
        ));
  }
}

/// Dove si sta copiando c'è già [percorso]: sì, no (null) o ferma tutto
/// (falso), e se vale per tutti quelli che restano; niente se la domanda si è
/// chiusa da sé, perché è caduto il collegamento. Percorso e [radice], cioè
/// quello che si sta copiando, sono sempre di questo computer.
Future<(bool?, bool)?> chiediSostituire(FFI ffi, String percorso,
    {required String radice, required bool uguale, required bool altri}) async {
  final c = isWindows ? PathUtil.windowsContext : PathUtil.posixContext;
  final nome = nomeDi(percorso, isWindows);
  // in una cartella, dove sta lì dentro: è uguale sui due computer
  final su = c.dirname(radice);
  final dove = radice.isNotEmpty && c.isWithin(su, percorso)
      ? c.relative(percorso, from: su)
      : percorso;
  var tutti = false;
  return ffi.dialogManager.show<(bool?, bool)>((aggiorna, chiudi, context) {
    void ferma() {
      chiudi((false, tutti));
      dici(translate('Transfer stopped'), bene: false);
    }

    return _Rossa(
        titolo: traduci('{} is already there', chiuso(context, corto(nome))),
        corpo: [
          Text(translate(uguale
              ? 'identical_file_tip'
              : 'If you replace it, the one that was there is lost.')),
          if (dove != nome)
            Text(dove,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                textAlign: daDestra(context) ? TextAlign.right : TextAlign.left,
                style: inter(13, colore: Colori.di(context).t2)),
          if (altri)
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Casella(translate('Do this for all conflicts'), tutti,
                    vai: (v) => aggiorna(() => tutti = v)))
        ],
        esc: ferma,
        sinistra: (translate('Stop everything'), ferma),
        grigio: (
          translate('Skip'),
          () {
            chiudi((null, tutti));
            if (!altri) dici(translate('Skipped'));
          }
        ),
        rosso: (translate('Replace'), () => chiudi((true, tutti))));
  });
}

/// Una domanda con un pulsante rosso. Il fuoco sta su quello grigio: con Invio
/// non si perde niente.
class _Rossa extends StatelessWidget {
  const _Rossa(
      {required this.titolo,
      required this.corpo,
      required this.esc,
      this.sinistra,
      required this.grigio,
      required this.rosso});
  final String titolo;
  final List<Widget> corpo;
  final VoidCallback esc;
  final (String, VoidCallback)? sinistra;
  final (String, VoidCallback) grigio;
  final (String, VoidCallback?) rosso;

  @override
  Widget build(BuildContext context) => ConEsc(esc,
      child: Finestrella(
          titolo: Text(titolo, textAlign: TextAlign.start),
          sinistra: sinistra,
          corpo: SizedBox(
              width: Finestrella.larga,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, p) in corpo.indexed)
                      Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                          child: p)
                  ])),
          azioni: [
            Pulsante(grigio.$1, alto: 44, autofocus: true, vai: grigio.$2),
            Pulsante(rosso.$1, tono: Tono.rosso, alto: 44, vai: rosso.$2)
          ]));
}
