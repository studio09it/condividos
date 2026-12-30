import 'dart:io';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;

import 'file_coda.dart';
import 'file_pannello.dart';
import 'file_testi.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart';
import 'stile.dart';

// CondividOS: lo scambio dei file: questo computer da una parte, l'altro
// dall'altra, sotto quello che sta passando.

class FinestraFile extends StatefulWidget {
  const FinestraFile(this.ffi, this.id, {Key? key}) : super(key: key);
  final FFI ffi;
  final String id;

  @override
  State<FinestraFile> createState() => _FinestraFileState();
}

class _FinestraFileState extends State<FinestraFile> {
  // non si rifanno quando da due diventano uno alla volta
  final _qui = GlobalKey(), _la = GlobalKey();

  /// Quale si vede quando ce ne sta uno solo.
  bool _vediQui = true;
  bool _trascina = false;

  FFI get _ffi => widget.ffi;
  FileModel get _file => _ffi.fileModel;

  /// Le schede che non si vedono restano vive, e quello che si lascia sulla
  /// finestra arriva anche a loro.
  bool get _aperta =>
      gestore() == _ffi.dialogManager && !_ffi.dialogManager.aperto;

  void _lasciati(DropDoneDetails d) {
    if (!_aperta) return;
    final voci = SelectedItems(isLocal: true);
    for (final f in d.files) {
      final cartella = FileSystemEntity.isDirectorySync(f.path);
      var byte = 0;
      try {
        if (!cartella) byte = File(f.path).lengthSync();
      } on FileSystemException catch (e) {
        // non si legge: lo dirà la coda
        debugPrint('$e');
      }
      voci.add(Entry()
        ..path = f.path
        ..name = path.basename(f.path)
        ..entryType = cartella ? 0 : 4
        ..size = byte);
    }
    passa(_file.localController, voci);
  }

  void _altrove() {
    if (_aperta) {
      dici(translate('To send them, drop them on the other side'), bene: false);
    }
  }

  /// [figlio] riceve i file trascinati da un'altra finestra: vanno all'altro
  /// computer.
  Widget _riceve(Widget figlio) => DropTarget(
      onDragDone: _lasciati,
      child: Stack(fit: StackFit.expand, children: [
        figlio,
        if (_trascina)
          Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colori.di(context).bg.withOpacity(.6),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colori.v, width: 2)),
              child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                      color: Colori.v, borderRadius: BorderRadius.circular(14)),
                  child: Obx(() => Text(
                      traduci('Drop them here to send them to {}',
                          chiuso(context, nomeScheda(widget.id, _ffi))),
                      textAlign: TextAlign.center,
                      style: inter(14, peso: w600, colore: Colori.sv)))))
      ]));

  Widget _scelta() => Obx(() {
        String voce(String nome, FileController di) {
          final n = di.selectedItems.items.length;
          return n == 0 ? nome : '$nome ($n)';
        }

        return Segmenti<bool>([
          (true, voce(translate('Your Desktop'), _file.localController)),
          (false, voce(nomeScheda(widget.id, _ffi), _file.remoteController))
        ],
            dire: translate('Which computer'),
            scelto: _vediQui,
            intero: true,
            vai: (v) => setState(() => _vediQui = v));
      });

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final qui = Pannello(_ffi, widget.id, _file.localController, key: _qui);
    final la = Pannello(_ffi, widget.id, _file.remoteController, key: _la);
    return ColoredBox(
        color: c.bg,
        child: DefaultTextStyle(
            style: inter(14, colore: c.t),
            child: LayoutBuilder(builder: (context, spazio) {
              final larga = max(spazio.maxWidth, 300.0);
              final alta = max(spazio.maxHeight, 460.0);
              final stretta = larga < perDue;
              // solo su Windows la finestra può essere ancora più piccola
              return SingleChildScrollView(
                  child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                          width: larga,
                          height: alta,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (stretta)
                                  Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          14, 10, 14, 0),
                                      child: _scelta()),
                                Expanded(
                                    // appena i file entrano nella finestra si
                                    // vede dove lasciarli
                                    child: DropTarget(
                                        onDragEntered: (_) =>
                                            setState(() => _trascina = _aperta),
                                        onDragExited: (_) =>
                                            setState(() => _trascina = false),
                                        child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                                14, 10, 14, 0),
                                            child: stretta
                                                ? _riceve(_uno(qui, la))
                                                : _due(qui, la)))),
                                Coda(_ffi, widget.id,
                                    larga: larga, bassa: alta <= 580)
                              ]))));
            })));
  }

  Widget _due(Widget qui, Widget la) =>
      Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: DropTarget(onDragDone: (_) => _altrove(), child: qui)),
        const SizedBox(width: 10),
        Expanded(child: _riceve(la))
      ]);

  Widget _uno(Widget qui, Widget la) => Stack(fit: StackFit.expand, children: [
        for (final (lato, si) in [(qui, _vediQui), (la, !_vediQui)])
          Offstage(
              offstage: !si, child: ExcludeFocus(excluding: !si, child: lato))
      ]);
}
