import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/install_directory_confirmation.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' show join;
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'barra.dart';
import 'finestrelle.dart' show Gruppo;
import 'menu.dart' show traduci;
import 'pezzi.dart' show Barretta;
import 'stile.dart';

const _condizioni = 'https://condividos.com/condizioni.html';

/// CondividOS: l'installazione su Windows, una finestra e un processo a sé.
class Installa extends StatefulWidget {
  const Installa({Key? key}) : super(key: key);

  @override
  State<Installa> createState() => _InstallaState();
}

class _InstallaState extends State<Installa> with WindowListener {
  var _cartella = bind.installInstallPath();
  late bool _menu, _icona, _stampante;
  bool _opzioni = false;

  /// Si guarda se la stampante c'è ancora, o si chiede della cartella: intanto
  /// non si preme niente.
  bool _guarda = false, _chiede = false, _installa = false;
  bool get _ferma => _guarda || _chiede || _installa;

  /// C'è già, ma più vecchia: chi apre il file nuovo arriva subito qui.
  final _aggiorna =
      bind.mainIsInstalled() && bind.mainIsInstalledLowerVersion();

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    final o = jsonDecode(bind.installInstallOptions());
    _menu = o['STARTMENUSHORTCUTS'] != '0';
    _icona = o['DESKTOPSHORTCUTS'] != '0';
    _stampante = o['PRINTER'] == '1';
    if (_stampante) _guardaStampante();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowClose() {
    gFFI.close();
    super.onWindowClose();
    windowManager.setPreventClose(false);
    windowManager.close();
  }

  /// L'altra volta la stampante si era scelta: resta scelta se c'è ancora.
  Future<void> _guardaStampante() async {
    _guarda = true;
    var stato = '';
    try {
      stato = await bind
          .mainGetCommon(key: 'is-printer-installed')
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      stato = '$e';
    }
    if (stato != 'true' && stato != 'false') debugPrint('Stampante: $stato');
    if (!mounted) return;
    setState(() {
      _stampante = stato == 'true';
      _guarda = false;
    });
  }

  Future<void> _cambia() async {
    final scelta =
        await FilePicker.platform.getDirectoryPath(initialDirectory: _cartella);
    if (scelta == null) return;
    final cartella = join(scelta, await bind.mainGetAppName());
    if (mounted) setState(() => _cartella = cartella);
  }

  Future<void> _vai() async {
    if (_ferma) return;
    final cartella = _cartella;
    setState(() => _chiede = true);
    var si = false;
    try {
      si = await confirmInstallDirectory(cartella);
    } finally {
      if (mounted) {
        setState(() {
          _chiede = false;
          _installa = si;
          // se quella cartella non va bene, è lì che si cambia
          if (!si) _opzioni = true;
        });
      }
    }
    if (!mounted || !si) return;
    var opzioni = '';
    if (_menu) opzioni += ' startmenu';
    if (_icona) opzioni += ' desktopicon';
    if (_stampante) opzioni += ' printer';
    // quando ha finito chiude tutto da sé, e dice lui se non ci è riuscito
    bind.installInstallMe(options: opzioni, path: cartella);
  }

  @override
  Widget build(BuildContext context) => DragToResizeArea(
      resizeEdgeSize: stateGlobal.resizeEdgeSize.value,
      enableResizeEdges: windowManagerEnableResizeEdges,
      child: Scaffold(
          backgroundColor: Colori.di(context).bg,
          body: LayoutBuilder(
              builder: (context, spazio) =>
                  _disponi(context, spazio.maxWidth))));

  Widget _disponi(BuildContext context, double w) {
    final c = Colori.di(context);
    final scuro = Theme.of(context).brightness == Brightness.dark;
    final stretta = w < 500;
    final lati = min(44.0, w / 10);
    // le opzioni non più larghe che all'apertura, o l'interruttore è lontano
    final largo = min(712.0, w - lati * 2);
    // fin dove si legge senza finire sopra il pezzo verde più in alto
    final testo = max(0.0, w - lati - (stretta ? 60 : 125));
    return Stack(children: [
      // da sotto le opzioni ne spunterebbe solo un pezzo
      if (!_opzioni || w > lati + largo + 214)
        PositionedDirectional(
            top: 0,
            bottom: 0,
            end: 0,
            width: stretta ? 150 : 214,
            child: const LatoVerde()),
      Column(children: [
        SizedBox(
            height: Barra.alta,
            child: Stack(children: [
              const Positioned.fill(child: Presa(ingrandisce: false)),
              if (Comandi.servono)
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Comandi(
                        ingrandisce: false, chiudi: windowManager.close))
            ])),
        Expanded(
            child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(lati, 0, lati, 34),
                child: SizedBox(
                    width: double.infinity,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SvgPicture.asset(
                              'assets/${scuro ? 'simbolo-su-scuro' : 'simbolo'}.svg',
                              width: 74,
                              excludeFromSemantics: true),
                          const SizedBox(height: 22),
                          SizedBox(
                              width: testo,
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Semantics(
                                        header: true,
                                        child: Text(
                                            _aggiorna
                                                ? traduci('{} Update',
                                                    bind.mainGetAppNameSync())
                                                : translate('Install RustDesk'),
                                            style: bricolage(36,
                                                alto: 1.05, colore: c.t))),
                                    const SizedBox(height: 10),
                                    Text(
                                        inDueRighe(
                                            translate(_aggiorna
                                                ? 'This version is newer than the installed one.'
                                                : 'So this computer can be reached even with the app closed.'),
                                            inter(15),
                                            min(400, testo)),
                                        style: inter(15, colore: c.t2))
                                  ])),
                          const SizedBox(height: 22),
                          _installa ? _avanza(c, largo) : _pulsanti(),
                          Container(
                              height: 18,
                              width: min(300, largo),
                              alignment: Alignment.bottomCenter,
                              child: _guarda ? const Barretta(null) : null),
                          // sopra le opzioni: aperte la manderebbero fuori
                          _licenza(c),
                          const SizedBox(height: 10),
                          _apri(),
                          if (_opzioni)
                            Container(
                                width: largo,
                                padding: const EdgeInsets.only(top: 6),
                                child: _scelte(c))
                        ]))))
      ])
    ]);
  }

  Widget _pulsanti() => Wrap(spacing: 8, runSpacing: 8, children: [
        Pulsante(translate(_aggiorna ? 'Update' : 'Install'),
            tono: Tono.verde,
            alto: 50,
            corpo: 16,
            lati: const EdgeInsets.symmetric(horizontal: 26),
            vai: _ferma ? null : _vai),
        // con quella installata il servizio non risponde a questa copia
        if (!bind.mainIsInstalled() && !bind.installShowRunWithoutInstall())
          Pulsante(translate('Run without install'),
              alto: 50,
              vai: _ferma ? null : () => bind.installRunWithoutInstall())
      ]);

  Widget _avanza(Colori c, double largo) => Semantics(
      liveRegion: true,
      child: Container(
          width: min(300, largo),
          constraints: const BoxConstraints(minHeight: 50),
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                    translate(
                        _aggiorna ? 'In progress' : 'Installing RustDesk'),
                    style: inter(14, peso: w600, colore: c.t)),
                const SizedBox(height: 9),
                const Barretta(null)
              ])));

  Widget _apri() => Transform.translate(
      // in riga con il resto è il testo, non il bordo del pulsante
      offset: Offset(daDestra(context) ? 10 : -10, 0),
      child: Pulsante(translate('Options'),
          tono: Tono.testo,
          colore: Colori.di(context).t,
          dopo: _opzioni ? 'alto' : 'giu',
          lati: const EdgeInsets.symmetric(horizontal: 10),
          vai: () => setState(() => _opzioni = !_opzioni)));

  Widget _scelte(Colori c) {
    final nome = inter(14.5, peso: w600, colore: c.t);
    Widget riga(String testo, bool si, VoidCallback cambia) => Row(children: [
          Expanded(child: Text(testo, style: nome)),
          const SizedBox(width: 18),
          Interruttore(si,
              dire: testo, vai: _ferma ? null : () => setState(cambia))
        ]);
    return Gruppo(alto: 50, fondo: c.p1, [
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(translate('Directory'), style: nome),
                  SelectableText(_cartella,
                      textDirection: TextDirection.ltr,
                      style: inter(13, colore: c.t2)),
                  if (!_installa)
                    InstallDirectoryWarning(directoryPath: _cartella)
                ])),
            const SizedBox(width: 18),
            Pulsante(translate('Change'),
                alto: 36,
                dire: '${translate('Change')}, ${translate('Directory')}',
                vai: _ferma ? null : _cambia)
          ])),
      riga(translate('Create start menu shortcuts'), _menu,
          () => _menu = !_menu),
      riga(translate('Create desktop icon'), _icona, () => _icona = !_icona),
      riga(translate('Install {$appName} Printer'), _stampante,
          () => _stampante = !_stampante)
    ]);
  }

  /// Il collegamento sta dentro la frase, se la frase ne ripete le parole;
  /// altrimenti dopo.
  Widget _licenza(Colori c) {
    final frase = translate('agreement_tip');
    final nome = translate('End-user license agreement');
    final i = frase.indexOf(nome);
    return Text.rich(
        style: inter(13, colore: c.t2),
        TextSpan(children: [
          TextSpan(text: i < 0 ? '$frase ' : frase.substring(0, i)),
          WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Tocco(
                  vai: () => launchUrl(Uri.parse(_condizioni)),
                  aiuto: _condizioni,
                  raggio: 4,
                  preme: false,
                  figlio: (context, sopra, _) => Container(
                      decoration: BoxDecoration(
                          border: Border(
                              bottom: BorderSide(color: sopra ? c.t : c.t2))),
                      child: Text(nome,
                          style: inter(13, colore: sopra ? c.t : c.t2))))),
          if (i >= 0) TextSpan(text: frase.substring(i + nome.length))
        ]));
  }
}
