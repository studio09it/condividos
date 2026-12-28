// CondividOS: comandi rapidi sopra la tastiera, un tocco apre un'app sul computer remoto.
// Il protocollo non ha un "apri app", quindi si fa come con la tastiera vera: Spotlight sul
// Mac, Esegui o Start su Windows, il menu delle attività su Linux. Così funziona con
// qualsiasi versione dell'app dall'altra parte.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../common.dart';
import '../../common/widgets/dialog.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';

/// Icona, colore e, per Windows, il comando da scrivere in "Esegui": i nomi di sistema
/// cambiano con la lingua, i comandi no.
const _pronte = <String, Map<String, (IconData, Color, String?)>>{
  kPeerPlatformMacOS: {
    'Finder': (Icons.folder, Color(0xFF3B9DF5), null),
    'Safari': (Icons.explore, Color(0xFF2F6FE0), null),
    'Terminal': (Icons.terminal, Color(0xFF343844), null),
    'System Settings': (Icons.settings, Color(0xFF74777F), null),
  },
  kPeerPlatformWindows: {
    'Explorer': (Icons.folder, Color(0xFFD08A1E), 'explorer'),
    'Edge': (Icons.public, Color(0xFF1C7FBF), 'msedge'),
    'Command Prompt': (Icons.terminal, Color(0xFF343844), 'cmd'),
    'Settings': (Icons.settings, Color(0xFF74777F), 'ms-settings:'),
    'Task Manager': (Icons.monitor_heart, Color(0xFF3A8557), 'taskmgr'),
  },
  kPeerPlatformLinux: {
    'File': (Icons.folder, Color(0xFF3B9DF5), null), // "File" trova Files, File Manager, Gestore dei file
    'Firefox': (Icons.public, Color(0xFFD0602A), null),
    'Terminal': (Icons.terminal, Color(0xFF343844), null),
  },
};

/// Come si apre [nome] da tastiera: il tasto che apre la ricerca, se va premuto con ⌘/Win
/// e il testo da scrivere prima di Invio.
(String tasto, bool command, String testo) comeSiApre(
    String piattaforma, String nome) {
  if (piattaforma == kPeerPlatformMacOS) return ('VK_SPACE', true, nome);
  final comando = _pronte[piattaforma]?[nome]?.$3;
  return comando != null ? ('VK_R', true, comando) : ('Meta', false, nome);
}

class BarraApp extends StatefulWidget {
  static const altezza = 48.0;

  /// Ci sono app da proporre per il computer collegato?
  static bool get disponibile =>
      _pronte.containsKey(gFFI.ffiModel.pi.platform);

  final VoidCallback onChiudi;

  /// Dopo un dialogo, per ridare il fuoco alla tastiera
  final VoidCallback onFineDialogo;

  /// Per passare alla tastiera di sistema, se quella aperta è la nostra
  final VoidCallback? onTastieraDiSistema;

  const BarraApp(
      {super.key,
      required this.onChiudi,
      required this.onFineDialogo,
      this.onTastieraDiSistema});

  @override
  State<BarraApp> createState() => _BarraAppState();
}

class _BarraAppState extends State<BarraApp> {
  // ponytail: attese fisse; se su un computer lento la ricerca non fa in tempo, vanno allungate
  static const _apertura = Duration(milliseconds: 500);
  static const _ricerca = Duration(milliseconds: 800);

  final String _piattaforma = gFFI.ffiModel.pi.platform;
  late final _opzione = 'condividos-app-rapide-$_piattaforma';
  late List<String> _nomi = _leggi();
  String? _inCorso;

  List<String> _leggi() {
    try {
      return List<String>.from(
          jsonDecode(bind.mainGetLocalOption(key: _opzione)));
    } catch (_) {
      return [...?_pronte[_piattaforma]?.keys]; // mai modificata
    }
  }

  void _salva(List<String> nomi) {
    bind.mainSetLocalOption(key: _opzione, value: jsonEncode(nomi));
    if (mounted) setState(() => _nomi = nomi);
  }

  Future<void> _apri(String nome) async {
    if (_inCorso != null || !gFFI.ffiModel.keyboard) return;
    setState(() => _inCorso = nome);
    final sessione = gFFI.sessionId;
    // Con "Scambia Ctrl e Cmd" attivo i due tasti partono già invertiti
    final scambiati = bind.sessionGetToggleOptionSync(
        sessionId: sessione, arg: 'allow_swap_key');
    void premi(String tasto, {bool command = false}) => bind.sessionInputKey(
        sessionId: sessione,
        name: tasto,
        down: false,
        press: true,
        alt: false,
        shift: false,
        ctrl: command && scambiati,
        command: command && !scambiati);

    final (tasto, command, testo) = comeSiApre(_piattaforma, nome);
    premi(tasto, command: command);
    await Future.delayed(_apertura);
    bind.sessionInputString(sessionId: sessione, value: testo);
    await Future.delayed(_ricerca);
    premi('VK_RETURN');
    if (mounted) setState(() => _inCorso = null);
  }

  void _aggiungi() {
    final testo = TextEditingController();
    gFFI.dialogManager.show((setState, close, context) {
      void salva() {
        final nome = testo.text.trim();
        if (nome.isNotEmpty && !_nomi.contains(nome)) _salva([..._nomi, nome]);
        close();
      }

      return CustomAlertDialog(
        title: Text(translate('Add')),
        content: DialogTextField(
            title: 'App', hintText: 'Mail, Word, Photoshop', controller: testo),
        actions: [
          dialogButton('Cancel', onPressed: close, isOutline: true),
          dialogButton('OK', onPressed: salva),
        ],
        onSubmit: salva,
        onCancel: close,
      );
    }).then((_) => widget.onFineDialogo());
  }

  void _togli(String nome) {
    gFFI.dialogManager.show((setState, close, context) {
      void togli() {
        _salva([..._nomi]..remove(nome));
        close();
      }

      return CustomAlertDialog(
        title: Text(nome),
        content: const SizedBox.shrink(),
        actions: [
          dialogButton('Cancel', onPressed: close, isOutline: true),
          dialogButton('Remove', onPressed: togli),
        ],
        onSubmit: togli,
        onCancel: close,
      );
    }).then((_) => widget.onFineDialogo());
  }

  Widget _tessera(String nome, Color colore, Widget simbolo,
          VoidCallback onTap, {VoidCallback? onLongPress}) =>
      Semantics(
        button: true,
        label: nome,
        excludeSemantics: true,
        onTap: onTap,
        onLongPress: onLongPress,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.all(4), // tocco da 44
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: colore, borderRadius: BorderRadius.circular(10)),
            child: Opacity(opacity: _inCorso == nome ? 0.35 : 1, child: simbolo),
          ),
        ),
      );

  Widget _app(String nome) {
    final pronta = _pronte[_piattaforma]?[nome];
    return _tessera(
      nome,
      pronta?.$2 ?? str2color(nome),
      pronta != null
          ? Icon(pronta.$1, size: 21, color: Colors.white)
          : Text(nome.characters.first.toUpperCase(),
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
      () => _apri(nome),
      onLongPress: () => _togli(nome),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: BarraApp.altezza,
          child: Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final nome in _nomi) _app(nome),
                  if (BarraApp.disponibile)
                    _tessera(
                        translate('Add'),
                        const Color(0x1FFFFFFF),
                        const Icon(Icons.add, size: 21, color: MyTheme.avorio),
                        _aggiungi),
                ]),
              ),
            ),
            Container(
                width: 1,
                height: 22,
                color: const Color(0x24FFFFFF),
                margin: const EdgeInsets.symmetric(horizontal: 4)),
            if (widget.onTastieraDiSistema != null)
              IconButton(
                color: MyTheme.avorio,
                iconSize: 22,
                icon: const Icon(Icons.language),
                tooltip: translate('Keyboard'),
                onPressed: widget.onTastieraDiSistema,
              ),
            IconButton(
              color: MyTheme.avorio,
              iconSize: 22,
              icon: const Icon(Icons.keyboard_hide),
              tooltip: translate('Close'),
              onPressed: widget.onChiudi,
            ),
          ]),
        ),
      );
}
