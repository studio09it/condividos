import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart'
    show adesso, Aiuto, Scrivibile;
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

// CondividOS: la finestra principale nelle prove, senza la parte in Rust:
// computer finti, testi italiani presi da src/lang/it.rs, caratteri veri.

/// Risponde a tutto quello che l'app chiede a Rust: con [fissi] dove serve,
/// altrimenti con un valore vuoto del tipo giusto.
class Finto implements RustdeskImpl {
  Finto(this.fissi);

  /// Per nome della funzione; può essere una funzione degli argomenti.
  final Map<String, dynamic> fissi;
  final opzioni = <String, String>{};

  /// Le funzioni chiamate, con i loro argomenti.
  final chiamate = <(String, Map<String, dynamic>)>[];

  static final _tipi = {
    for (final m in RegExp(r'^  ((?:Future<.*?>|Stream<.*?>|\w+\??)) (\w+)\(',
            multiLine: true)
        .allMatches(File('lib/generated_bridge.dart').readAsStringSync()))
      m[2]!: m[1]!
  };

  /// La lingua dei testi, un file di src/lang: per vedere una finestra come
  /// sta nelle altre.
  static String lingua = Platform.environment['LINGUA'] ?? 'it';
  static bool get daDestra => const {'ar', 'fa', 'he', 'ur'}.contains(lingua);
  static final _perLingua = <String, Map<String, String>>{};
  static Map<String, String> _testi(String lingua) => _perLingua[lingua] ??= {
        for (final m in RegExp(
                r'^\s*\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\)',
                multiLine: true)
            .allMatches(File('../src/lang/$lingua.rs').readAsStringSync()))
          if (m[2]!.isNotEmpty) _pulito(m[1]!): _pulito(m[2]!)
      };
  static String _pulito(String s) => s
      .replaceAll(r'\"', '"')
      .replaceAll(r'\n', '\n')
      .replaceAll(r"\'", "'")
      .replaceAllMapped(RegExp(r'\\u\{(\w+)\}'),
          (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)));

  /// Per vedere come sta la finestra in una lingua con le parole più lunghe.
  static bool parole = false;

  /// Come translate in src/lang.rs.
  static String traduci(String nome) {
    final m = RegExp(r'\{(.*?)\}').firstMatch(nome);
    final chiave = m == null ? nome : nome.replaceFirst(m[0]!, '{}');
    final testo = (_testi(lingua)[chiave] ?? _testi('en')[chiave] ?? chiave)
        .replaceAll('RustDesk', 'CondividOS')
        .replaceAll('{}', m?[1] ?? '{}');
    return parole
        ? testo.replaceAllMapped(
            RegExp(r'[a-zàèéìòù]{3,}'), (m) => '${m[0]}${m[0]!.substring(2)}')
        : testo;
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    String nome(Symbol s) => RegExp('"(.*)"').firstMatch('$s')![1]!;
    final f = nome(i.memberName);
    final a = i.namedArguments.map((k, v) => MapEntry(nome(k), v));
    chiamate.add((f, a));
    final fisso = fissi[f];
    if (fissi.containsKey(f)) return fisso is Function ? fisso(a) : fisso;
    final k = a['key'] ?? a['k'];
    if (k is String) {
      final v = a['value'] ?? a['v'];
      if (v is String) opzioni[k] = v;
    }
    // se no date e numeri li deciderebbe il computer che fa le prove
    final valore =
        opzioni[k] ?? (f == 'mainGetLocalOption' && k == 'lang' ? lingua : '');
    return switch (_tipi[f]) {
      'String' => valore,
      'String?' => null,
      'Future<String?>' => Future<String?>.value(null),
      'Future<String>' => Future<String>.value(valore),
      'bool' => false,
      'Future<bool>' => Future<bool>.value(false),
      'int' => 0,
      'Future<int>' => Future<int>.value(0),
      'double' => 0.0,
      'Future<double>' => Future<double>.value(0),
      'Future<void>' => Future<void>.value(),
      'Future<List<String>>' => Future<List<String>>.value([]),
      'void' => null,
      final t => throw UnimplementedError('$t $f')
    };
  }
}

const computer = [
  ('905 771 320', 'Ufficio-Reception', 'laura', 'Windows'),
  ('311 902 458', 'MacBook-Laura', 'laura', 'Mac OS'),
  ('774 120 993', 'NAS-Archivio', 'admin', 'Linux'),
  ('620 448 107', 'Casa-Mamma', 'mamma', 'Windows'),
  ('158 330 742', 'Studio-Grafica', 'marco', 'Mac OS'),
  ('440 916 285', 'Magazzino', 'operatore', 'Windows'),
  ('293 507 618', 'Galaxy di Marco', '', 'Android'),
  (
    '867 204 531',
    'Server-Contabilita-Sede-Centrale-Bologna',
    'amministratore',
    'Linux'
  )
];

final accesi = {'905771320', '311902458', '774120993', '440916285'};

String computerJson([int quanti = 8]) => jsonEncode([
      for (final (id, nome, utente, sistema) in computer.take(quanti))
        {
          'id': id.replaceAll(' ', ''),
          'hostname': nome,
          'username': utente,
          'platform': sistema,
          'alias': '',
          'tags': []
        }
    ]);

Map<String, dynamic> fissi({int quanti = 8}) => {
      'translate': (Map a) => Finto.traduci(a['name']),
      'mainGetAppNameSync': 'CondividOS',
      'mainGetVersion': Future<String>.value('1.5.7'),
      'mainGetLangs':
          Future<String>.value('[["en","English"],["it","Italiano"]]'),
      'mainGetMyId': Future<String>.value('482913207'),
      'mainGetTemporaryPassword': Future<String>.value('k7m2xq'),
      'mainGetConnectStatus': Future<String>.value(
          jsonEncode({'status_num': 1, 'key_confirmed': true, 'id': ''})),
      'mainIsInstalled': true,
      'mainIsInstalledDaemon': true,
      'mainIsCanScreenRecording': true,
      'mainIsProcessTrusted': true,
      'mainIsCanInputMonitoring': true,
      'mainIsUsingPublicServer': Future<bool>.value(true),
      'getDoubleClickTime': 500,
      'mainMaxEncryptLen': 128,
      'mainGetFav': Future<List<String>>.value(const []),
      'mainLoadRecentPeers': (_) =>
          evento('load_recent_peers', {'peers': computerJson(quanti)}),
      'mainLoadFavPeers': (_) =>
          evento('load_fav_peers', {'peers': computerJson(3)}),
      'mainLoadLanPeers': (_) => evento('load_lan_peers', {'peers': '[]'}),
      'queryOnlines': (Map a) {
        final ids = (a['ids'] as List).cast<String>();
        return evento('callback_query_onlines', {
          'onlines': ids.where(accesi.contains).join(','),
          'offlines': ids.where((i) => !accesi.contains(i)).join(',')
        });
      }
    };

Future<void> evento(String nome, Map<String, dynamic> dati) async {
  await Future.delayed(Duration.zero);
  await platformFFI.tryHandle({'name': nome, ...dati});
}

late Finto finto;

/// Fra un clic e l'altro passa un secondo, ma la finestra non lo sa: chi prova
/// non sta facendo doppio clic.
void conCalma() => _calma += const Duration(seconds: 1);
var _calma = Duration.zero;

Future<void> preparaFinto() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  isTest = true;
  // ogni prova ha il suo orologio, e riparte dallo stesso momento: un giorno
  // dopo l'altro, l'ultimo clic di una non c'entra con il primo della prossima
  Object? orologio;
  var giorno = 0;
  adesso = () {
    final o = TestWidgetsFlutterBinding.instance.clock;
    if (!identical(o, orologio)) giorno++;
    orologio = o;
    return o.now().add(Duration(days: giorno) + _calma);
  };
  finto = Finto(fissi());
  platformFFI.setBindingForTesting(finto);
  final canali =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  canali.setMockMethodCallHandler(const MethodChannel('window_manager'),
      (c) async => c.method.startsWith('is') ? false : null);
  for (final c in [
    'org.rustdesk.rustdesk/host',
    'mixin.one/flutter_multi_window'
  ]) {
    canali.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
  }
  canali.setMockStreamHandler(const EventChannel('uni_links/events'),
      MockStreamHandler.inline(onListen: (_, __) {}));
  for (final (famiglia, file) in [
    ('Inter', ['inter-400', 'inter-500', 'inter-600', 'inter-700']),
    ('Bricolage', ['bricolage-600', 'bricolage-700'])
  ]) {
    final l = FontLoader(famiglia);
    for (final f in file) {
      final x = File('assets/fonts/$f.ttf');
      l.addFont(x.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await l.load();
  }
  // il carattere delle password è di sistema: senza, si vedono dei blocchi
  final mono = File('/System/Library/Fonts/Menlo.ttc');
  if (mono.existsSync()) {
    final l = FontLoader('Menlo')
      ..addFont(mono.readAsBytes().then((b) => ByteData.sublistView(b)));
    await l.load();
  }
  await initGlobalFFI();
}

/// Nei [quanti] riquadri a schermo si scrive anche cliccando vicino al bordo, e
/// il cursore va lì vicino (o si seleziona tutto, dove è così apposta). Con
/// Maiusc si sceglie da dov'era.
Future<void> cliccaIRiquadri(WidgetTester t, int quanti,
    {bool tutto = false}) async {
  final tutti = find.byType(Scrivibile);
  expect(tutti, findsNWidgets(quanti));
  for (var i = 0; i < quanti; i++) {
    final r = t.getRect(tutti.at(i));
    final testo = t
        .widget<EditableText>(find.descendant(
            of: tutti.at(i), matching: find.byType(EditableText)))
        .controller;
    for (final dove in [
      r.topLeft + const Offset(12, 4),
      r.bottomLeft + const Offset(40, -4)
    ]) {
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump();
      testo.text = '12345';
      await t.pump();
      await t.tapAt(dove, kind: PointerDeviceKind.mouse);
      await t.pump();
      expect(t.widget<Scrivibile>(tutti.at(i)).fuoco.hasFocus, isTrue,
          reason: '$i, $dove in $r');
      expect(testo.selection.isCollapsed, !tutto, reason: '$i, $dove in $r');
      expect(testo.selection.start, lessThan(5), reason: '$i, $dove in $r');
    }
    testo.selection = const TextSelection.collapsed(offset: 1);
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.tapAt(r.topCenter + const Offset(0, 4),
        kind: PointerDeviceKind.mouse);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(testo.selection.baseOffset, 1, reason: '$i, Maiusc');
    expect(testo.selection.extentOffset, greaterThan(1), reason: '$i, Maiusc');
  }
}

/// Quello che ha questo fumetto.
Finder conAiuto(String testo) =>
    find.byWidgetPredicate((w) => w is Aiuto && w.testo == testo);

/// La finestra principale, larga e alta come si vuole.
Future<void> apriFinestra(WidgetTester tester, Size misura,
    {bool chiaro = false, bool daDestra = false}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = misura * 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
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
          home: const DesktopTabPage())));
  // fuori dalle prove lo fa un orologio, due volte al secondo
  await gFFI.serverModel.updatePasswordModel();
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
