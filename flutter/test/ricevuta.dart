import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/finestra_entrata.dart';
import 'package:flutter_hbb/desktop/casa/menu.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart'
    hide isLinux, isMacOS, isWindows;

import 'finto.dart';

// CondividOS: la finestra di chi riceve un collegamento, nelle prove.

/// Come [Finto.fissi], ma solo per la prova in corso.
void fisso(String nome, dynamic valore) {
  final prima = Map.of(finto.fissi);
  finto.fissi[nome] = valore;
  addTearDown(() => finto.fissi
    ..clear()
    ..addAll(prima));
}

var _id = 100;

/// Un collegamento come lo racconta il nucleo. [tipo] è schermo, file, cam,
/// term o tunnel; [altro] sono i campi da cambiare.
Map<String, dynamic> collegamento(String tipo,
        {String nome = 'Marco',
        String pc = '351906284',
        bool dentro = false,
        Map<String, dynamic> altro = const {}}) =>
    {
      'id': ++_id,
      'authorized': dentro,
      'is_file_transfer': tipo == 'file',
      'is_view_camera': tipo == 'cam',
      'is_terminal': tipo == 'term',
      'port_forward': tipo == 'tunnel' ? '192.168.1.20:5432' : '',
      'name': nome,
      'peer_id': pc,
      for (final p in [
        'keyboard',
        'clipboard',
        'audio',
        'file',
        'restart',
        'recording',
        'block_input',
        'privacy_mode'
      ])
        p: true,
      for (final p in [
        'disconnected',
        'from_switch',
        'in_voice_call',
        'incoming_voice_call'
      ])
        p: false,
      ...altro
    };

/// Quello che il nucleo dice a questa finestra. Non si aspetta: quello che ne
/// segue va avanti solo con [gira].
void dice(String nome, Map<String, dynamic> dati) => gFFI.ffiModel
    .startEventListener(gFFI.sessionId, '')({'name': nome, ...dati});

/// Arriva [c]: torna il suo numero.
Future<int> arriva(WidgetTester t, Map<String, dynamic> c) async {
  dice('add_connection', {'client': jsonEncode(c)});
  await gira(t);
  return c['id'];
}

Future<void> seNeVa(WidgetTester t, int id, {bool resta = false}) async {
  dice('on_client_remove', {'id': '$id', 'close': '${!resta}'});
  await gira(t);
}

Future<void> scrive(WidgetTester t, int id, String testo) async {
  dice('chat_server_mode', {'id': '$id', 'text': testo});
  await gira(t);
}

/// La chiamata di [c]: arriva, è in corso, è finita.
Future<void> chiama(WidgetTester t, Map<String, dynamic> c,
    {bool arriva = false, bool inCorso = false}) async {
  dice('update_voice_call_state', {
    'client': jsonEncode(
        {...c, 'incoming_voice_call': arriva, 'in_voice_call': inCorso})
  });
  await gira(t);
}

Future<void> gira(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 60));
  }
}

/// Le funzioni del nucleo chiamate finora, con i valori che contano.
List<String> chiamate(String inizio) => [
      for (final (f, a) in finto.chiamate)
        if (f.startsWith(inizio))
          [f, ...a.values.where((v) => v != null)].join(' ')
    ];

/// Dove sta la finestra: come quella vera, cambia quando l'app lo chiede. Lo
/// schermo è quello di un portatile.
late Rect finestra;
late Size schermo;
final comandi = <String>[];

/// Chi ha la tastiera su Windows (0: questa finestra), e a chi è stata ridata.
var tastiera = 0;
final ridata = <int>[];

Future<void> apriRicevuta(WidgetTester t,
    {Size misura = kConnectionManagerWindowSize,
    bool chiaro = false,
    bool daDestra = false}) async {
  final model = gFFI.serverModel;
  desktopType = DesktopType.cm;
  schermo = const Size(1440, 900);
  finestra = Offset(schermo.width - misura.width, 25) & misura;
  gFFI.dialogManager.dismissAll();
  model.clients.clear();
  model.tabController.clear();
  model
    ..ultimo = null
    ..setShowElevation(false);
  cmStretta.value = false;
  cmRiposa = false;
  stateGlobal.setMinimized(false);
  if (gFFI.chatModel.isShowCMSidePage) gFFI.chatModel.toggleCMSidePage();
  finto.opzioni['lang'] = 'it';
  // un Future solo, fatto prima della prova, qui dentro non arriva mai
  finto.fissi['mainGetTemporaryPassword'] = (_) => Future.value('k7m2xq');
  finto.chiamate.clear();
  comandi.clear();
  tastiera = 0;
  ridata.clear();
  cmTastiera = () => tastiera;
  cmDaiTastiera = ridata.add;

  // con la barra nascosta Windows tiene per sé otto pixel ai lati e sotto
  void misuraVista() => t.view.physicalSize = (isWindows
          ? finestra.size - const Offset(16, 8) as Size
          : finestra.size) *
      2;
  final canali = t.binding.defaultBinaryMessenger;
  canali.setMockMethodCallHandler(const MethodChannel('window_manager'),
      (c) async {
    comandi.add(c.method);
    return c.method.startsWith('is') ? false : null;
  });
  Map<String, Object> monitor() => {
        'frame': [0.0, 0.0, schermo.width, schermo.height],
        'visibleFrame': [0.0, 25.0, schermo.width, schermo.height - 25],
        'scaleFactor': 1.0
      };
  canali.setMockMethodCallHandler(const MethodChannel('flutter/windowsize'),
      (c) async {
    switch (c.method) {
      case 'getScreenList':
        return [monitor()];
      case 'getWindowInfo':
        return {
          'frame': [
            finestra.left,
            finestra.top,
            finestra.width,
            finestra.height
          ],
          'scaleFactor': 1.0,
          'screen': monitor()
        };
      case 'setWindowFrame':
        final r = (c.arguments as List).cast<double>();
        finestra = Rect.fromLTWH(r[0], r[1], r[2], r[3]);
        misuraVista();
    }
    return null;
  });
  t.view.devicePixelRatio = 2;
  misuraVista();
  addTearDown(t.view.reset);
  addTearDown(gFFI.dialogManager.dismissAll);
  addTearDown(zitto);
  await t.pumpWidget(RepaintBoundary(
      child: MaterialApp(
          navigatorKey: globalKey,
          debugShowCheckedModeBanner: false,
          theme: MyTheme.lightTheme,
          darkTheme: MyTheme.darkTheme,
          themeMode: chiaro ? ThemeMode.light : ThemeMode.dark,
          builder: (_, pagina) => Directionality(
              textDirection: daDestra || Finto.daDestra
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: pagina!),
          home: DesktopServerPage(key: UniqueKey()))));
  model.updatePasswordModel();
  await gira(t);
}

/// Passano [n] secondi.
Future<void> secondi(WidgetTester t, int n) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(seconds: 1));
  }
  await gira(t);
}

/// Un clic del mouse, dopo aver fatto scorrere fin lì, e il tempo che serve per
/// sapere chi l'ha fatto. Poi il mouse esce dalla finestra, se non [resta].
Future<void> premi(WidgetTester t, dynamic cosa, {bool resta = false}) async {
  final Finder dove = cosa is Finder ? cosa : find.text(cosa);
  await t.ensureVisible(dove);
  await t.pump();
  expect(dove.hitTestable(), findsOneWidget,
      reason: '$cosa non si può premere');
  final punto = t.getCenter(dove);
  final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: punto);
  conCalma();
  await mouse.down(punto);
  await mouse.up();
  if (!resta) await mouse.removePointer();
  await gira(t);
}

/// Quello che [id] fa con i file.
void tocca(int id, List<Map<String, dynamic>> passi) {
  for (final p in passi) {
    final (come, d) = (p.keys.first, p.values.first as Map<String, dynamic>);
    dice('cm_file_transfer_log', {
      come: jsonEncode({'connId': id, ...d})
    });
  }
}

const mb = 1024 * 1024;
List<Map<String, dynamic>> get registro => [
      {
        'create_dir': {'id': 1, 'path': '/Users/giulia/Consegne', 'dir': true}
      },
      {
        'remove': {
          'id': 2,
          'path': '/Users/giulia/Bozza vecchia.docx',
          'dir': false
        }
      },
      {
        'transfer': {
          'id': 3,
          'dataSource': '/Users/giulia/Foto vetrina.zip',
          'isRemote': true,
          'totalSize': 148 * mb,
          'finishedSize': 92 * mb,
          'transferred': 92 * mb
        }
      },
      {
        'transfer': {
          'id': 4,
          'dataSource': '/Users/giulia/Listino primavera.pdf',
          'isRemote': false,
          'totalSize': 2516582,
          'finishedSize': 2516582,
          'transferred': 2516582,
          'done': true
        }
      }
    ];

/// Ogni stato, dalla finestra vuota.
final stati = <String, Future<void> Function(WidgetTester t)>{
  'richiesta': (t) => arriva(t, collegamento('schermo')),
  'richiesta-aperta': (t) async {
    await arriva(t, collegamento('schermo'));
    await premi(t, translate('What they will be able to do'));
  },
  'terminale': (t) => arriva(t, collegamento('term')),
  'file-richiesta': (t) => arriva(t, collegamento('file')),
  'cam-richiesta': (t) => arriva(t, collegamento('cam')),
  'tunnel-richiesta': (t) => arriva(t, collegamento('tunnel')),
  'collegato': (t) async {
    await arriva(t, collegamento('schermo', dentro: true));
    gFFI.serverModel.clients.first.unreadChatMessageCount.value = 2;
    gFFI.serverModel.clients.first.secondi.value = 250;
    await gira(t);
  },
  'due': (t) async {
    final uno = collegamento('schermo', dentro: true);
    await arriva(t, uno);
    await arriva(t, collegamento('file', dentro: true));
    gFFI.serverModel.jumpTo(uno['id']);
    await chiama(t, uno, arriva: true);
    gFFI.serverModel.clients.first.unreadChatMessageCount.value = 2;
    gFFI.serverModel.clients.first.secondi.value = 250;
    await gira(t);
  },
  'file': (t) async {
    final id = await arriva(t, collegamento('file', dentro: true));
    gFFI.serverModel.clients.first.secondi.value = 250;
    tocca(id, registro);
    await gira(t);
  },
  'chat': (t) async {
    final c = collegamento('schermo', dentro: true);
    await arriva(t, c);
    gFFI.serverModel.clients.first.secondi.value = 250;
    await scrive(t, c['id'], 'Ciao, ora apro il listino e ti faccio vedere');
    await gira(t, 10);
  },
  'fine': (t) async {
    final id = await arriva(t, collegamento('schermo', dentro: true));
    await seNeVa(t, id);
  },
  'rifiutata': (t) async {
    final id = await arriva(t, collegamento('schermo'));
    gFFI.serverModel.clients.first.rifiutato = true;
    await seNeVa(t, id);
  },
  'password': (t) async {
    finto.opzioni['approve-mode'] = 'password';
    gFFI.serverModel.updatePasswordModel();
    await gira(t);
    await arriva(t, collegamento('schermo'));
    finto.opzioni.remove('approve-mode');
  },
  'amministra': (t) async {
    fisso('cmCanElevate', true);
    gFFI.serverModel.setShowElevation(true);
    await arriva(
        t,
        collegamento('schermo',
            nome: 'Studio Rossi e Associati',
            altro: {'file': false, 'restart': false}));
    await premi(t, translate('What they will be able to do'));
    final giu = find.text(translate('Administrator permissions'));
    await t.ensureVisible(giu);
    await gira(t);
  },
  'concedi': (t) async {
    fisso('cmCanElevate', true);
    gFFI.serverModel.setShowElevation(true);
    await arriva(
        t,
        collegamento('schermo',
            dentro: true, altro: {'keyboard': false, 'from_switch': true}));
    final giu = find.text(translate('Administrator permissions'));
    await t.ensureVisible(giu);
    await gira(t);
  },
  'chiamata': (t) async {
    fisso('mainGetSoundInputs',
        (_) => Future.value(['Microfono integrato', 'Cuffie di Giulia']));
    fisso('getVoiceCallInputDevice', (_) => Future.value('Cuffie di Giulia'));
    final c = collegamento('schermo', dentro: true);
    await arriva(t, c);
    await chiama(t, c, inCorso: true);
  },
  'chiamata-chat': (t) async {
    fisso('mainGetSoundInputs', (_) => Future.value(<String>[]));
    final c = collegamento('schermo', dentro: true);
    await arriva(t, c);
    await chiama(t, c, inCorso: true);
    await scrive(t, c['id'], 'Mi senti?');
    await gira(t, 10);
  },
  'chiede': (t) async {
    final uno = collegamento('schermo', dentro: true);
    await arriva(t, uno);
    await arriva(t, collegamento('file', nome: 'Anna', pc: '905771320'));
    gFFI.serverModel.clients.first.unreadChatMessageCount.value = 12;
    await gira(t);
  },
  'chiede-dietro': (t) async {
    final uno = collegamento('schermo', dentro: true);
    await arriva(t, uno);
    await arriva(t, collegamento('file', nome: 'Anna', pc: '905771320'));
    gFFI.serverModel.tabController.jumpToByKey('${uno['id']}');
    await gira(t);
  },
  'nove': (t) async {
    for (final (i, tipo) in [
      'schermo',
      'file',
      'term',
      'cam',
      'tunnel',
      'file',
      'schermo',
      'file',
      'schermo'
    ].indexed) {
      await arriva(t, collegamento(tipo, nome: 'Persona $i', dentro: i != 3));
    }
    gFFI.serverModel.clients[1].unreadChatMessageCount.value = 12;
    gFFI.serverModel.clients[2].disconnected = true;
    gFFI.serverModel.tabController.jumpTo(8);
    await gira(t);
  },
  'terminale-dentro': (t) => arriva(t, collegamento('term', dentro: true)),
  'tunnel-dentro': (t) => arriva(t, collegamento('tunnel', dentro: true)),
  'cam-dentro': (t) => arriva(
      t,
      collegamento('cam',
          dentro: true, altro: {'audio': false, 'recording': false})),
  'file-vuoto': (t) => arriva(t, collegamento('file', dentro: true)),
  'andato-chat': (t) async {
    final c = collegamento('schermo', dentro: true);
    await arriva(t, c);
    await arriva(t, collegamento('schermo', dentro: true, nome: 'Anna'));
    await scrive(t, c['id'], 'Ho finito, ciao');
    await seNeVa(t, c['id'], resta: true);
    await gira(t, 10);
  },
  'andato-file': (t) async {
    final id = await arriva(t, collegamento('file', dentro: true));
    tocca(id, registro);
    await seNeVa(t, id, resta: true);
  },
  'domanda': (t) async {
    await arriva(t, collegamento('schermo', dentro: true));
    await arriva(t, collegamento('file', dentro: true));
    await premi(t, translate('Disconnect all'));
    await gira(t);
  }
};

/// Il sistema per cui è compilata la prova (vedi FINGI in prova.sh).
final sistema = TargetPlatformVariant.only(isWindows
    ? TargetPlatform.windows
    : isLinux
        ? TargetPlatform.linux
        : TargetPlatform.macOS);
