import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/file_manager_page.dart'
    show navigateSelection, pageDelta;
import 'package:flutter_hbb/desktop/widgets/list_search_action_listener.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/android_documents.dart';
import 'package:get/get.dart';

import 'file_coda.dart';
import 'file_domande.dart';
import 'file_riga.dart';
import 'file_testi.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart';
import 'stile.dart';

// CondividOS: un lato dello scambio dei file, questo computer o l'altro: la
// cartella aperta, quello che c'è dentro e cosa ci si può fare.

class Pannello extends StatefulWidget {
  const Pannello(this.ffi, this.id, this.di, {Key? key}) : super(key: key);
  final FFI ffi;

  /// L'altro computer.
  final String id;
  final FileController di;

  @override
  State<Pannello> createState() => _PannelloState();
}

class _PannelloState extends State<Pannello> {
  static const _colonne = [
    (SortBy.name, 'Name', 16.0, 8.0),
    (SortBy.modified, 'Modified', 8.0, 8.0),
    (SortBy.size, 'Size', 8.0, 16.0)
  ];

  final _cerca = TextEditingController();
  final _scorre = ScrollController();
  final _fuoco = FocusNode();
  final _lettere = TimeoutStringBuffer();
  late final List<Worker> _ascolti;
  Timer? _lento;
  bool _cercaSi = false, _aspetta = false;
  String _cartella = '';

  /// La riga da cui partono le frecce.
  String? _corrente;

  /// L'ultimo clic, per il doppio clic: dove e quando.
  (String, int) _ultimo = ('', 0);

  FileController get _di => widget.di;
  RxList<Entry> get _scelti => _di.selectedItems.items;
  bool get _windows => _di.options.value.isWindows;

  /// Quello che si vede: con la ricerca, solo i nomi che contengono il testo.
  List<Entry> get _voci {
    // al loro posto c'è scritto che una cartella non si apre
    if (_di.nonAperta.value != null) return const [];
    final tutte = _di.directory.value.entries;
    final testo = _cerca.text.trim().toLowerCase();
    return testo.isEmpty
        ? tutte
        : tutte.where((e) => e.name.toLowerCase().contains(testo)).toList();
  }

  @override
  void initState() {
    super.initState();
    _fuoco.addListener(_rifai);
    _ascolti = [
      ever(_di.directory, (FileDirectory d) {
        if (d.path == _cartella) return;
        _cartella = d.path;
        _corrente = null;
        // in un'altra cartella quello che si cercava non vale più
        if (_cercaSi) _cercaVai();
      }),
      // di solito è un attimo: che si aspetta si vede solo se dura
      ever(_di.apre, (bool si) {
        _lento?.cancel();
        if (si) {
          _lento = Timer(const Duration(milliseconds: 400),
              () => setState(() => _aspetta = true));
        } else if (_aspetta) {
          setState(() => _aspetta = false);
        }
      })
    ];
  }

  @override
  void dispose() {
    for (final a in _ascolti) {
      a.dispose();
    }
    _lento?.cancel();
    _cerca.dispose();
    _scorre.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  void _rifai() {
    if (mounted) setState(() {});
  }

  void _cercaVai() {
    setState(() => _cercaSi = !_cercaSi);
    // il campo prende il fuoco da solo, se non ce l'ha nessuno
    if (_cercaSi) return FocusManager.instance.primaryFocus?.unfocus();
    _cerca.clear();
    _fuoco.requestFocus();
  }

  /// Dalla ricerca all'elenco, sul primo trovato.
  void _alPrimo() {
    final voci = _voci;
    if (voci.isEmpty) return;
    _fuoco.requestFocus();
    _scegli([voci.first]);
    _mostra(voci, voci.first);
  }

  // --- scegliere

  void _scegli(Iterable<Entry> voci) =>
      _scelti.assignAll(voci.where((e) => !e.isDrive));

  void _spunta(Entry e) {
    _scelti.contains(e)
        ? _di.selectedItems.remove(e)
        : _di.selectedItems.add(e);
    setState(() => _corrente = e.path);
  }

  void _clic(Entry e) {
    final k = HardwareKeyboard.instance;
    final conCtrl = k.isControlPressed || isMacOS && k.isMetaPressed;
    final conMaiusc = k.isShiftPressed;
    final (prima, quando) = _ultimo;
    _ultimo = (e.path, DateTime.now().millisecondsSinceEpoch);
    if (conCtrl) return _spunta(e);
    if (conMaiusc && _scelti.isNotEmpty) {
      // dal primo che si era scelto fino a qui
      final voci = _voci, da = _scelti.first;
      _scegli(navigateSelection(
          voci, [da], voci.indexOf(e) - voci.indexOf(da), true));
    } else if (!conMaiusc &&
        !e.isFile &&
        prima == e.path &&
        _ultimo.$2 - quando < bind.getDoubleClickTime()) {
      return _vai(e.path);
    } else {
      _scegli([e]);
    }
    setState(() => _corrente = e.path);
  }

  // --- tastiera

  late final _tasti = <ShortcutActivator, VoidCallback>{
    for (final (tasto, passi) in <(LogicalKeyboardKey, int Function())>[
      (LogicalKeyboardKey.arrowUp, () => -1),
      (LogicalKeyboardKey.arrowDown, () => 1),
      (LogicalKeyboardKey.pageUp, () => _pagina(false)),
      (LogicalKeyboardKey.pageDown, () => _pagina(true)),
      (LogicalKeyboardKey.home, () => -_voci.length),
      (LogicalKeyboardKey.end, () => _voci.length)
    ]) ...{
      SingleActivator(tasto): () => _sposta(passi()),
      SingleActivator(tasto, shift: true): () =>
          _sposta(passi(), allunga: true),
      // si muove e basta: poi lo Spazio aggiunge o toglie
      SingleActivator(tasto, control: !isMacOS, meta: isMacOS): () =>
          _sposta(passi(), scegli: false)
    },
    // se no il fuoco andrebbe sull'altro lato
    const SingleActivator(LogicalKeyboardKey.arrowLeft): () {},
    const SingleActivator(LogicalKeyboardKey.arrowRight): () {},
    SingleActivator(LogicalKeyboardKey.keyA, control: !isMacOS, meta: isMacOS):
        () => _scegli(_voci),
    const SingleActivator(LogicalKeyboardKey.enter): _apriCorrente,
    const SingleActivator(LogicalKeyboardKey.numpadEnter): _apriCorrente
  };

  KeyEventResult _tasto(FocusNode _, KeyEvent e) {
    if (!_fuoco.hasPrimaryFocus) return KeyEventResult.ignored;
    for (final t in _tasti.entries) {
      if (t.key.accepts(e, HardwareKeyboard.instance)) {
        t.value();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  int _indice(List<Entry> voci) {
    final i = voci.indexWhere((e) => e.path == _corrente);
    return i >= 0 || _scelti.isEmpty ? i : voci.indexOf(_scelti.last);
  }

  int _pagina(bool giu) {
    if (!_scorre.hasClients) return 0; // la cartella è vuota
    final voci = _voci, da = _indice(voci), p = _scorre.position;
    return pageDelta(
        da >= 0 ? da : (giu ? -1 : voci.length),
        (p.pixels / RigaFile.alta).ceil(),
        ((p.pixels + p.viewportDimension) / RigaFile.alta).floor() - 1,
        giu);
  }

  void _sposta(int passi, {bool allunga = false, bool scegli = true}) {
    final voci = _voci, da = _indice(voci);
    final nuovi = navigateSelection(
        voci,
        [
          if (allunga && _scelti.isNotEmpty) _scelti.first,
          if (da >= 0) voci[da]
        ],
        passi,
        allunga);
    if (nuovi.isEmpty) return;
    if (scegli) _scegli(nuovi);
    _mostra(voci, nuovi.last);
  }

  /// Fa di [e] la riga corrente, e scorre quanto basta per vederla.
  void _mostra(List<Entry> voci, Entry e) {
    setState(() => _corrente = e.path);
    final p = _scorre.position, sopra = voci.indexOf(e) * RigaFile.alta;
    if (sopra < p.pixels) {
      _scorre.jumpTo(sopra);
    } else if (sopra + RigaFile.alta > p.pixels + p.viewportDimension) {
      _scorre.jumpTo(sopra + RigaFile.alta - p.viewportDimension);
    }
  }

  /// Con le prime lettere di un nome ci si va. Lo Spazio da solo sceglie o
  /// lascia la riga corrente.
  void _scritto(String lettere, {bool prossimo = false}) {
    final voci = _voci, da = _indice(voci);
    // dopo uno Spazio si può scrivere subito un nome
    lettere = lettere.trimLeft();
    if (lettere.isEmpty) {
      if (da >= 0) _spunta(voci[da]);
      return;
    }
    // la stessa lettera ancora: il nome dopo, e in fondo si ricomincia
    final giro = prossimo ? [...voci.skip(da + 1), ...voci.take(da + 1)] : voci;
    final e =
        giro.where((e) => e.name.toLowerCase().startsWith(lettere)).firstOrNull;
    if (e == null) return;
    _scegli([e]);
    _mostra(voci, e);
  }

  void _apriCorrente() {
    final voci = _voci, i = _indice(voci);
    if (i >= 0 && !voci[i].isFile && _scelti.length < 2) _vai(voci[i].path);
  }

  // --- cosa si può fare

  void _vai(String percorso) {
    _scelti.clear();
    _di.openDirectory(percorso);
  }

  bool get _rinominabile =>
      _scelti.length == 1 &&
      versionCmp(widget.ffi.ffiModel.pi.version, '1.3.0') >= 0;

  void _passa() {
    if (passa(_di, _di.selectedItems)) _scelti.clear();
  }

  void _rinomina() => chiediNome(widget.ffi, _di, _scelti.first);
  void _elimina() => chiediElimina(widget.ffi, widget.id, _di);

  void _ordina(SortBy per) => _di.changeSortStyle(per,
      ascending: _di.sortBy.value != per || !_di.sortAscending);

  List<Voce> _altro() {
    final percorso = _di.directory.value.path;
    final voci = _voci.where((e) => !e.isDrive);
    return [
      Voce(translate('Create Folder'),
          icona: 'piu',
          ferma: percorso.isEmpty || _windows && percorso == '/',
          vai: () => chiediCartella(widget.ffi, _di)),
      Voce(translate('Refresh'), icona: 'giro', vai: () async {
        if (await _di.refresh()) dici(translate('List updated'));
      }),
      Voce(translate('Go to the personal folder'), icona: 'casa', vai: () {
        _scelti.clear();
        _di.goToHomeDirectory();
      }),
      Voce.linea,
      if (_scelti.length < voci.length || _scelti.isEmpty)
        Voce(translate('Select All'),
            icona: 'spunte', ferma: voci.isEmpty, vai: () => _scegli(_voci)),
      if (_scelti.isNotEmpty)
        Voce(translate('Unselect All'), icona: 'x', vai: _scelti.clear),
      Voce(translate('Show Hidden Files'),
          icona: 'occhio',
          fineIcona: _di.options.value.showHidden ? 'ok' : null,
          vai: _di.toggleShowHidden),
      Voce.linea,
      Voce(translate('Sort by')),
      for (final (per, nome, _, __) in _colonne)
        Voce(translate(nome),
            scelta: _di.sortBy.value == per, vai: () => _ordina(per))
    ];
  }

  void _menuCartella(BuildContext context) {
    final windows = _windows, percorso = _di.directory.value.path;
    final c = Colori.di(context);
    final sopra = cartelleSopra(percorso, windows);
    // quelli dell'altro computer arrivano dopo
    final dischi = ValueNotifier(<Entry>[]);
    if (windows) {
      _di.fileFetcher
          .fetchDirectory('/', _di.isLocal, _di.options.value.showHidden)
          .then((d) => dischi.value = d.entries)
          .catchError((e) => <Entry>[]);
    }
    apriMenu(
        context,
        rettangolo(context),
        ascolta: dischi,
        () => [
              if (!windows || percorso != '/')
                Voce.pezzo((_) => Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                    // può andare a capo ovunque: un percorso non ha spazi
                    child: Text(
                        AndroidDocuments.displayPath(percorso)
                            .characters
                            .join('\u200b'),
                        semanticsLabel: AndroidDocuments.displayPath(percorso),
                        textDirection: TextDirection.ltr,
                        textAlign: daDestra(context)
                            ? TextAlign.right
                            : TextAlign.left,
                        style: MyTheme.mono.copyWith(
                            fontSize: 12, height: 1.4, color: c.t2)))),
              Voce(translate('Type the path'),
                  icona: 'matita', vai: () => chiediPercorso(widget.ffi, _di)),
              if (sopra.isNotEmpty) Voce.linea,
              for (final p in sopra)
                Voce(chiuso(context, nomeDi(p, windows)),
                    icona: !windows
                        ? 'cartella'
                        : p == '/'
                            ? 'pc'
                            : RegExp(r'^\w:\\?$').hasMatch(p)
                                ? 'disco'
                                : 'cartella',
                    vai: () => _vai(p)),
              if (dischi.value.isNotEmpty) ...[
                Voce.linea,
                Voce(translate('Disks')),
                for (final d in dischi.value)
                  Voce(chiuso(context, d.name),
                      icona: 'disco',
                      fineIcona: percorso
                              .toLowerCase()
                              .startsWith(d.name.toLowerCase())
                          ? 'ok'
                          : null,
                      vai: () => _vai('${d.name}\\'))
              ]
            ]);
  }

  void _menuRiga(Entry e, Offset dove) {
    if (!_scelti.contains(e)) _scegli([e]);
    setState(() => _corrente = e.path);
    final si = SelectedItems.valid(_scelti);
    apriMenu(
        context,
        dove & Size.zero,
        () => [
              if (!e.isFile)
                Voce(traduci('Open {}', chiuso(context, e.name)),
                    icona: 'cartella', vai: () => _vai(e.path)),
              if (si)
                Voce(translate(_di.isLocal ? 'Send' : 'Receive'),
                    icona: _di.isLocal ? 'su' : 'scende', vai: _passa),
              if (_rinominabile)
                Voce(translate('Rename'), icona: 'matita', vai: _rinomina),
              if (si) ...[
                Voce.linea,
                Voce(translate('Delete'),
                    icona: 'cestino', rosso: true, vai: _elimina)
              ]
            ]);
  }

  // --- quello che si vede

  @override
  Widget build(BuildContext context) {
    final k = Tinte(Colori.di(context), _di.isLocal);
    final lingua = linguaDi(context);
    return LayoutBuilder(
        builder: (context, spazio) => Obx(() {
              final nome = _di.isLocal
                  ? translate('Your Desktop')
                  : nomeScheda(widget.id, widget.ffi);
              final conData = spazio.maxWidth >= 450;
              return Semantics(
                  container: true,
                  explicitChildNodes: true,
                  label: nome,
                  child: FocusTraversalGroup(
                      child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                              color: k.fondo,
                              borderRadius: BorderRadius.circular(20)),
                          child: DefaultTextStyle(
                              style: inter(14, colore: k.t),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _testata(k, nome),
                                    if (_cercaSi) _campoCerca(k),
                                    _dove(k),
                                    _intestazioni(k, conData),
                                    Expanded(
                                        child: AnimatedOpacity(
                                            opacity:
                                                _aspetta && _cartella.isNotEmpty
                                                    ? .4
                                                    : 1,
                                            duration: durata(context, 150),
                                            child: _elenco(
                                                k, lingua, conData, nome))),
                                    _comandi(k)
                                  ])))));
            }));
  }

  PulsanteIcona _icona(Tinte k, String icona, String dire, VoidCallback? vai,
          {double lato = 34, double grande = 19, bool? scelto}) =>
      PulsanteIcona(icona,
          dire: translate(dire),
          lato: lato,
          grande: grande,
          scelto: scelto,
          sopra: k.scelta,
          coloreFuoco: k.verde,
          vai: vai);

  Widget _testata(Tinte k, String nome) => Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 10, 8),
      child: Row(children: [
        Expanded(
            child: Text(nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: bricolage(18,
                    peso: w600, alto: 1.3, stretto: -.005, colore: k.t))),
        const SizedBox(width: 6),
        _icona(k, 'cerca', 'Search in this folder', _cercaVai,
            scelto: _cercaSi),
        const SizedBox(width: 6),
        Builder(
            builder: (context) => _icona(
                k,
                'punti',
                'More',
                () => apriMenu(context, rettangolo(context), _altro,
                    aFine: true)))
      ]));

  Widget _campoCerca(Tinte k) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: CallbackShortcuts(
          bindings: {
            for (final t in [
              LogicalKeyboardKey.enter,
              LogicalKeyboardKey.numpadEnter,
              LogicalKeyboardKey.arrowDown
            ])
              SingleActivator(t): _alPrimo
          },
          child: CampoCerca(_cerca,
              dire: translate('Search in this folder'),
              esempio: translate('Search here'),
              alto: 34,
              raggio: 10,
              fondo: k.scelta,
              colore: k.t,
              coloreEsempio: k.t.withOpacity(.75),
              coloreFuoco: k.verde,
              autofocus: true,
              cambia: (_) => setState(_scelti.clear),
              esc: _cercaVai)));

  Widget _dove(Tinte k) {
    final percorso = _di.directory.value.path;
    // da una cartella che non si apre si torna a quella che c'è ancora sotto
    final chiusa = _di.nonAperta.value;
    final torna =
        chiusa != null && percorso.isNotEmpty && chiusa.$1 != percorso;
    final indietro =
        torna || _di.history.any((p) => p.isNotEmpty && p != percorso);
    final su = percorso.isNotEmpty &&
        percorso != '/' &&
        !AndroidDocuments.isRoot(percorso);
    final nome = nomeDi(percorso, _windows);
    return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Row(children: [
          _icona(
              k,
              'sx',
              'Back',
              lato: 32,
              indietro
                  ? () {
                      if (torna) {
                        _di.nonAperta.value = null;
                        return;
                      }
                      _scelti.clear();
                      _di.goBack();
                    }
                  : null),
          const SizedBox(width: 2),
          _icona(
              k,
              'su',
              'Parent directory',
              lato: 32,
              grande: 18,
              su
                  ? () {
                      _scelti.clear();
                      _di.goToParentDirectory();
                    }
                  : null),
          const SizedBox(width: 2),
          if (percorso.isNotEmpty)
            Flexible(
                child: Builder(
                    builder: (context) => Tocco(
                        vai: () => _menuCartella(context),
                        dire: '${translate('Change folder')}, $nome',
                        aiuto: AndroidDocuments.displayPath(percorso),
                        raggio: 9,
                        preme: false,
                        coloreFuoco: k.verde,
                        figlio: (context, sopra, _) => Container(
                            height: 32,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                                color: sopra ? k.scelta : null,
                                borderRadius: BorderRadius.circular(9)),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Flexible(
                                  child: Text(nome,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textDirection: TextDirection.ltr,
                                      style: inter(13.5,
                                          peso: w600, colore: k.t))),
                              const SizedBox(width: 4),
                              const Icona('giu', lato: 17)
                            ])))))
        ]));
  }

  Widget _intestazioni(Tinte k, bool conData) => Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(children: [
        for (final (per, nome, inizio, fine) in _colonne)
          if (conData || per != SortBy.modified)
            Expanded(
                flex: RigaFile.parti(per, conData),
                child: Padding(
                    padding:
                        EdgeInsetsDirectional.only(start: inizio, end: fine),
                    child: Align(
                        alignment: per == SortBy.size
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        child: _intestazione(k, per, translate(nome)))))
      ]));

  Widget _intestazione(Tinte k, SortBy per, String nome) {
    final usata = _di.sortBy.value == per;
    return Tocco(
        vai: () => _ordina(per),
        scelto: usata,
        raggio: 6,
        preme: false,
        coloreFuoco: k.verde,
        figlio: (context, sopra, _) => SizedBox(
            height: 28,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(nome,
                          maxLines: 1,
                          style: inter(12.5, peso: w600, colore: k.t2).copyWith(
                              decoration:
                                  sopra ? TextDecoration.underline : null)))),
              if (usata) ...[
                const SizedBox(width: 3),
                Icona(_di.sortAscending ? 'giu' : 'alto',
                    lato: 14, colore: k.t2)
              ]
            ])));
  }

  Widget _elenco(
      Tinte k, MaterialLocalizations lingua, bool conData, String nome) {
    final chiusa = _di.nonAperta.value;
    if (chiusa != null) return _nonAperta(k, chiusa.$1, chiusa.$2);
    final percorso = _di.directory.value.path;
    final voci = _voci, scelti = {..._scelti};
    final tasti = _fuoco.hasPrimaryFocus && conTastiera;
    final qui = tasti ? voci.indexWhere((e) => e.path == _corrente) : -1;
    BoxDecoration orlo(bool si) => BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: si ? Border.all(color: k.verde, width: 2) : null);
    return Semantics(
        container: true,
        label: '$nome, ${nomeDi(percorso, _windows)}',
        value: qui < 0 ? null : voci[qui].name,
        child: MouseRegion(
            onEnter: _entra,
            child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _tasto,
                child: ListSearchActionListener(
                    node: _fuoco,
                    buffer: _lettere,
                    onSearch: _scritto,
                    onNext: (l) => _scritto(l, prossimo: true),
                    child: Container(
                        foregroundDecoration: orlo(tasti && qui < 0),
                        child: voci.isEmpty
                            ? _vuoto(k, percorso)
                            // un solo punto per il Tab: dentro ci si muove con
                            // le frecce
                            : ExcludeFocus(
                                child: ListView.builder(
                                    // un'altra cartella si guarda dall'inizio
                                    key: ValueKey(percorso),
                                    controller: _scorre,
                                    itemExtent: RigaFile.alta,
                                    itemCount: voci.length,
                                    itemBuilder: (context, i) => _riga(
                                        k,
                                        lingua,
                                        voci[i],
                                        scelti.contains(voci[i]),
                                        conData,
                                        orlo(i == qui)))))))));
  }

  Widget _riga(Tinte k, MaterialLocalizations lingua, Entry e, bool scelta,
          bool conData, Decoration orlo) =>
      RigaFile(e, k, lingua,
          scelta: scelta,
          conData: conData,
          orlo: orlo,
          clic: () {
            _fuoco.requestFocus();
            _clic(e);
          },
          spunta: () {
            _fuoco.requestFocus();
            HardwareKeyboard.instance.isShiftPressed ? _clic(e) : _spunta(e);
          },
          apri: () => _vai(e.path),
          menu: (dove) => _menuRiga(e, dove));

  /// Con il mouse sull'elenco valgono i tasti dell'elenco, tranne che per chi
  /// sta scrivendo.
  void _entra(PointerEnterEvent _) {
    final scrive = FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null;
    if (!scrive) _fuoco.requestFocus();
  }

  Widget _vuoto(Tinte k, String percorso) => Align(
      alignment: AlignmentDirectional.topStart,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
          child: percorso.isEmpty
              // la prima: finché non arriva non si sa ancora niente
              ? (_aspetta
                  ? Batte(figlio: Text(translate('Opening the folder')))
                  : null)
              : Text(
                  translate(_cerca.text.trim().isEmpty
                      ? 'There is nothing here'
                      : 'No file has this name'),
                  style: TextStyle(color: k.t.withOpacity(.75)))));

  Widget _nonAperta(Tinte k, String percorso, String errore) {
    final prima = _di.directory.value.path;
    Widget pulsante(String testo, VoidCallback vai) => Pulsante(testo,
        fondo: k.scelta,
        sopra: Color.lerp(k.scelta, k.t, .1),
        colore: k.t,
        coloreFuoco: k.verde,
        vai: vai);
    return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
              liveRegion: true,
              child: Text(
                  traduci('{} does not open',
                      chiuso(context, nomeDi(percorso, _windows))),
                  style: inter(15, peso: w600, colore: k.t))),
          const SizedBox(height: 3),
          Text(perche(errore), style: inter(13.5, colore: k.t2)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            pulsante(translate('Retry'), () => _vai(percorso)),
            if (prima.isNotEmpty && prima != percorso)
              pulsante(
                  traduci(
                      'Back to {}', chiuso(context, nomeDi(prima, _windows))),
                  () => _di.nonAperta.value = null)
          ])
        ]));
  }

  Widget _comandi(Tinte k) {
    final Widget dentro;
    if (SelectedItems.valid(_scelti)) {
      final verbo = translate(_di.isLocal ? 'Send' : 'Receive');
      dentro = Row(children: [
        Flexible(
            child: Pulsante(verbo,
                tono: Tono.verde,
                dire: '$verbo, ${_scelti.length}',
                coloreFuoco: k.verde,
                coda: Container(
                    height: 18,
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                        color: Colori.sv,
                        borderRadius: BorderRadius.circular(9)),
                    child: Center(
                        widthFactor: 1,
                        child: Text('${_scelti.length}',
                            style: inter(12,
                                peso: w700, alto: 1, colore: Colori.v)))),
                vai: _passa)),
        const SizedBox(width: 8),
        if (_rinominabile) ...[
          _icona(k, 'matita', 'Rename', _rinomina),
          const SizedBox(width: 8)
        ],
        _icona(k, 'cestino', 'Delete', _elimina)
      ]);
    } else {
      dentro = Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
              translate(_di.isLocal
                  ? 'Choose the files to send'
                  : 'Choose the files to receive, or drag the ones to send here'),
              style: inter(13.5, colore: k.t.withOpacity(.8))));
    }
    return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 12, 12),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40), child: dentro));
  }
}
