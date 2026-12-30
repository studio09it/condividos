import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/barra.dart';
import 'package:flutter_hbb/desktop/casa/casa.dart';
import 'package:flutter_hbb/desktop/casa/installa.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/primo_avvio.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show versioneDi;
import 'package:flutter_hbb/desktop/widgets/update_progress.dart';
import 'package:flutter_test/flutter_test.dart' hide isMacOS, isWindows;

import 'casa_test.dart' show azzera, gira, persi, prova, tagliate;
import 'finto.dart';

// CondividOS: il primo avvio sul Mac e l'installazione su Windows.

/// Le funzioni che dicono se un permesso c'è, nell'ordine dei passi.
const permessi = [
  'mainIsCanScreenRecording',
  'mainIsProcessTrusted',
  'mainIsCanInputMonitoring',
  'mainIsInstalledDaemon'
];

/// Quello che si è aperto fuori dall'app: pannelli e pagine.
final aperti = <String>[];

/// La finestra principale di un Mac a cui mancano i permessi [senza].
Future<void> primaVolta(WidgetTester t,
    {Size misura = const Size(1000, 680),
    List<int> senza = const [0, 1, 2, 3],
    bool chiaro = false,
    bool daDestra = false}) async {
  for (final i in senza) {
    finto.fissi[permessi[i]] = false;
  }
  primoAvvio.value = servePrimoAvvio();
  await apriFinestra(t, misura, chiaro: chiaro, daDestra: daDestra);
}

/// Un secondo: è l'orologio con cui la pagina guarda com'è messo il Mac.
Future<void> unSecondo(WidgetTester t) async {
  await t.pump(const Duration(seconds: 1));
  await gira(t);
}

Finder attiva(Passo p) => find
    .bySemanticsLabel('${Finto.traduci('Turn on')}, ${Finto.traduci(p.nome)}');

/// Quanto sono lontani i due pezzi del simbolo.
double stacco(WidgetTester t) => t.widget<Arte>(find.byType(Arte)).stacco;
Finder fatto(Passo p) =>
    find.bySemanticsLabel('${Finto.traduci('Done')}, ${Finto.traduci(p.nome)}');
final dopo = find.text(Finto.traduci("I'll do it later"));
final riapri = find.text(Finto.traduci('Reopen RustDesk and finish'));

/// Chi sceglie la cartella al posto di Windows.
class Scelta extends FilePicker {
  Scelta(this.cartella);
  final String? cartella;
  String? da;

  @override
  Future<String?> getDirectoryPath(
      {String? dialogTitle,
      bool lockParentWindow = false,
      String? initialDirectory}) async {
    da = initialDirectory;
    return cartella;
  }
}

const cartella = r'C:\Program Files\CondividOS';

/// La finestra d'installazione, con quello che Windows ha già scritto da
/// un'installazione di prima.
Future<void> installa(WidgetTester t,
    {Size misura = const Size(800, 600),
    String dove = cartella,
    Map<String, String> prima = const {},
    bool chiaro = false,
    bool installata = false,
    bool daDestra = false}) async {
  finto.fissi
    ..['installInstallPath'] = dove
    ..['installInstallOptions'] = jsonEncode(prima)
    ..['mainIsInstalled'] = installata
    ..['mainGetAppName'] = (_) => Future<String>.value('CondividOS');
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = misura * 2;
  addTearDown(t.view.reset);
  // se no resterebbe quella di prima: la chiave del navigatore è una sola
  await t.pumpWidget(const SizedBox());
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
          home: const Installa())));
  await gira(t);
}

/// Il disco vero risponde solo fuori dall'orologio delle prove.
Future<void> disco(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 5)));
    await t.pump();
  }
  await gira(t);
}

Finder testo(String chiave) => find.text(Finto.traduci(chiave));
Finder levetta(String chiave) => find.byWidgetPredicate(
    (w) => w is Interruttore && w.dire == Finto.traduci(chiave));

Future<void> premi(WidgetTester t, String chiave) async {
  await t.ensureVisible(testo(chiave));
  await t.tap(testo(chiave));
  await disco(t);
}

/// Gli argomenti con cui si è installato, se si è installato.
(String, String)? installato() => [
      for (final (nome, a) in finto.chiamate)
        if (nome == 'installInstallMe')
          (a['options'] as String, a['path'] as String)
    ].singleOrNull;

/// Come li metteva insieme la pagina di prima.
String argomenti(bool menu, bool icona, bool stampante) {
  String args = '';
  if (menu) args += ' startmenu';
  if (icona) args += ' desktopicon';
  if (stampante) args += ' printer';
  return args;
}

const pagina = 'https://condividos.com/scarica.html';
const file = 'https://condividos.com/file/CondividOS.exe';

/// Il nucleo mentre scarica la versione nuova: [scaricati] byte su 200, o
/// quello che dice [dati].
void scarica(int scaricati, {String? dati}) {
  finto.fissi['mainGetCommon'] = (Map a) => Future<String>.value(
      '${a['key']}'.startsWith('verified') ? file : dati ?? '');
  finto.fissi['mainGetCommonSync'] = (Map a) =>
      dati ??
      jsonEncode({
        'total_size': 200,
        'downloaded_size': scaricati,
        'finished': scaricati == 200
      });
}

/// Le cose dette al nucleo con mainSetCommon, che hanno questo nome.
List<String> detto(String chiave) => [
      for (final (nome, a) in finto.chiamate)
        if (nome == 'mainSetCommon' && a['key'] == chiave) a['value']
    ];

/// Una cartella vera, con dentro qualcosa.
Directory piena() {
  final d = Directory.systemTemp.createTempSync('installa');
  addTearDown(() => d.deleteSync(recursive: true));
  File('${d.path}/foto.jpg').writeAsStringSync('x');
  return d;
}

void main() {
  /// Quello che si è chiesto alla finestra.
  final finestra = <String>[];

  setUpAll(() async {
    await preparaFinto();
    final canali =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    canali.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'), (c) async {
      if (c.method == 'launch') aperti.add(c.arguments['url']);
      return true;
    });
    canali.setMockMethodCallHandler(const MethodChannel('window_manager'),
        (c) async {
      finestra.add(c.method);
      return c.method.startsWith('is') ? false : null;
    });
  });
  setUp(() {
    aperti.clear();
    finestra.clear();
  });

  test('il primo avvio: quando compare e quando no', () {
    bool serve(
        {List<int> senza = const [0, 1, 2, 3],
        Map<String, String> opzioni = const {},
        bool installata = true}) {
      azzera();
      for (final i in senza) {
        finto.fissi[permessi[i]] = false;
      }
      finto.fissi['mainIsInstalled'] = installata;
      finto.opzioni.addAll(opzioni);
      return servePrimoAvvio();
    }

    expect(serve(), isMacOS);
    // ne basta uno
    for (final i in [0, 1, 2]) {
      expect(serve(senza: [i]), isMacOS, reason: permessi[i]);
    }
    // dal .dmg, prima di portarla in Applicazioni
    expect(serve(installata: false), isMacOS);
    // chi aggiorna e ha già tutto; l'avvio automatico ha il suo avviso
    expect(serve(senza: []), false);
    expect(serve(senza: [3]), false);
    // rimandato, o avvisi nascosti da chi ha preparato l'app
    expect(serve(opzioni: {'first-run-done': 'Y'}), false);
    expect(serve(opzioni: {kOptionHideHelpCards: 'Y'}), false);
    // dal .dmg con il servizio già installato prima si aggiorna
    expect(serve(senza: [0, 1, 2], installata: false), false);
    // un controllo che non risponde non trattiene nessuno
    azzera();
    finto.fissi['mainIsProcessTrusted'] = (Map a) => throw Exception('no');
    expect(servePrimoAvvio(), false);
    // dopo che c'è stato tutto, se ne manca uno non è più la prima volta
    if (isMacOS) {
      serve(senza: []);
      finto.fissi['mainIsProcessTrusted'] = false;
      expect(servePrimoAvvio(), false);
    }
  });

  test('il permesso Accessibilità ha il nome che gli dà quel macOS', () {
    final vera = versioneMac;
    addTearDown(() => versioneMac = vera);
    for (final (versione, nome) in [
      (15, 'Accessibilità'),
      (26, 'Accessibilità'),
      (27, 'Controllo del dispositivo e accesso ai dati')
    ]) {
      versioneMac = versione;
      expect(Finto.traduci(Passo.accessibilita.nome), nome);
      // la stessa frase che dice l'avviso nella finestra principale
      expect(
          Finto.traduci('It needs the ${Passo.accessibilita.nome} permission.'),
          'Manca il permesso $nome.');
    }
  });

  if (isMacOS) {
    prova('ogni passo apre la sua cosa e si spunta da solo', (t) async {
      await primaVolta(t);
      expect(find.byType(Casa), findsNothing);
      expect(stacco(t), 1);
      const pannello =
          'x-apple.systempreferences:com.apple.preference.security?Privacy_';
      for (final (p, voce) in [
        (Passo.schermo, 'ScreenCapture'),
        (Passo.accessibilita, 'Accessibility'),
        (Passo.avvio, '')
      ]) {
        finto.chiamate.clear();
        aperti.clear();
        await t.tap(attiva(p));
        await gira(t);
        expect(
            finto.chiamate.any(
                (c) => c.$1 == permessi[p.index] && c.$2['prompt'] == true),
            true,
            reason: p.name);
        expect(aperti, voce.isEmpty ? isEmpty : ['$pannello$voce']);
        // finché non lo si dà resta lì
        await unSecondo(t);
        expect(attiva(p), findsOneWidget);
        expect(riapri, findsNothing);
        final prima = stacco(t);
        finto.fissi[permessi[p.index]] = true;
        await unSecondo(t);
        expect(attiva(p), findsNothing);
        expect(fatto(p), findsOneWidget);
        expect(stacco(t), lessThan(prima));
      }
      // il Monitoraggio input si vede solo dopo aver riaperto l'app
      expect(fatto(Passo.tastiera), findsOneWidget);
      expect(riapri, findsOneWidget);
      expect(stacco(t), 0);
    });

    prova('il Monitoraggio input da solo: si chiede e si riapre', (t) async {
      await primaVolta(t, senza: [2]);
      finto.chiamate.clear();
      await t.tap(attiva(Passo.tastiera));
      await gira(t);
      expect(
          finto.chiamate.any((c) =>
              c.$1 == 'mainIsCanInputMonitoring' && c.$2['prompt'] == true),
          true);
      expect(riapri, findsOneWidget);
    });

    prova('senza niente da riavviare si entra', (t) async {
      await primaVolta(t, senza: [0]);
      finto.fissi['mainIsCanScreenRecording'] = true;
      await unSecondo(t);
      expect(riapri, findsNothing);
      await unSecondo(t);
      expect(find.byType(Casa), findsOneWidget);
      expect(find.text(Finto.traduci('All set')), findsOneWidget);
      expect(finto.opzioni['first-run-done'], 'Y');
    });

    prova('«Lo faccio dopo» si ricorda, e restano gli avvisi', (t) async {
      await primaVolta(t);
      await t.tap(dopo);
      await gira(t);
      expect(find.byType(Casa), findsOneWidget);
      expect(find.byType(Striscia), findsOneWidget);
      expect(dopo, findsNothing);
      expect(servePrimoAvvio(), false);
    });

    prova('dal .dmg dice di portarla in Applicazioni', (t) async {
      for (final installata in [true, false]) {
        azzera();
        finto.fissi['mainIsInstalled'] = installata;
        await t.pumpWidget(const SizedBox());
        await primaVolta(t);
        final come = installata ? findsNothing : findsOneWidget;
        expect(
            find.textContaining('CondividOS non è ancora installato.'), come);
        expect(find.textContaining('Trascinalo in Applicazioni.'), come);
      }
    });

    prova('dal .dmg aggiorna quella installata solo se è più vecchia',
        (t) async {
      final vera = versioneDi;
      addTearDown(() => versioneDi = vera);
      for (final (qui, la, si) in [
        ('1.6.1', '1.6.0', true),
        ('1.6.1', '1.6.1', false),
        ('1.6.1', '1.6.2', false),
        // di quella installata non si sa niente
        ('1.6.1', '', true)
      ]) {
        versioneDi = (app) => app.startsWith('/Applications/') ? la : qui;
        finto.fissi['mainIsInstalled'] = false;
        // le due versioni si leggono una volta sola
        await t.pumpWidget(const SizedBox());
        await primaVolta(t, senza: []);
        expect(find.text('Aggiorna'), si ? findsOneWidget : findsNothing,
            reason: 'qui $qui, installata $la');
      }
    });

    test("la versione di un'app si legge dal suo Info.plist", () {
      final d = Directory.systemTemp.createTempSync('app');
      addTearDown(() => d.deleteSync(recursive: true));
      expect(versioneDi(d.path), '');
      File('${d.path}/Contents/Info.plist')
        ..createSync(recursive: true)
        ..writeAsStringSync('''<dict>
\t<key>CFBundleShortVersionString</key>
\t<string>1.6.0</string>
\t<key>CFBundleVersion</key>
\t<string>81</string>
</dict>''');
      expect(versioneDi(d.path), '1.6.0');
    });

    prova('senza avvio automatico i passi sono tre', (t) async {
      finto.opzioni[kOptionStopService] = 'Y';
      await primaVolta(t);
      expect(attiva(Passo.tastiera), findsOneWidget);
      expect(find.text(Finto.traduci(Passo.avvio.nome)), findsNothing);
    });

    for (final (nome, chiaro, destra, lunghe) in [
      ('scuro', false, false, false),
      ('chiaro', true, false, false),
      ('da destra', false, true, false),
      ('parole lunghe', true, false, true)
    ]) {
      prova('primo avvio a tutte le larghezze: $nome', (t) async {
        Finto.parole = lunghe;
        for (final misura in const [
          Size(1200, 800),
          Size(1000, 680),
          Size(760, 700),
          Size(600, 560),
          Size(440, 520)
        ]) {
          for (final (senza, installata) in const [
            ([0, 1, 2, 3], true),
            ([0, 1, 2, 3], false),
            ([1], true)
          ]) {
            finto.fissi.addAll(fissi());
            finto.fissi['mainIsInstalled'] = installata;
            await primaVolta(t,
                misura: misura, senza: senza, chiaro: chiaro, daDestra: destra);
            expect(t.takeException(), null, reason: '$misura');
            expect(persi(t, misura), isEmpty, reason: '$misura $senza');
            expect(tagliate(t), isEmpty, reason: '$misura $senza');
          }
          // finito: il pulsante si vede sempre, senza scorrere
          finto.fissi['mainIsProcessTrusted'] = true;
          await unSecondo(t);
          final r = t.getRect(find.byWidgetPredicate((w) =>
              w is Text &&
              w.data == Finto.traduci('Reopen RustDesk and finish')));
          expect(r.bottom <= misura.height, true, reason: '$misura');
          expect(persi(t, misura), isEmpty, reason: '$misura finito');
          expect(tagliate(t), isEmpty, reason: '$misura finito');
        }
      });
    }
  }

  prova('gli argomenti dell\'installazione sono quelli di prima', (t) async {
    finto.fissi['mainGetCommon'] = (_) => Future<String>.value('true');
    for (var i = 0; i < 8; i++) {
      final (m, d, s) = (i & 1 > 0, i & 2 > 0, i & 4 > 0);
      String uno(bool si) => si ? '1' : '0';
      // come le ha lasciate un'installazione di prima
      finto.chiamate.clear();
      await installa(t, prima: {
        'STARTMENUSHORTCUTS': uno(m),
        'DESKTOPSHORTCUTS': uno(d),
        'PRINTER': uno(s)
      });
      await premi(t, 'Install');
      expect(installato(), (argomenti(m, d, s), cartella), reason: '$i');
      // cambiate qui: di solito menu e icona ci sono, la stampante no
      finto.chiamate.clear();
      await installa(t);
      await premi(t, 'Options');
      for (final (nome, diversa) in [
        ('Create start menu shortcuts', !m),
        ('Create desktop icon', !d),
        ('Install {CondividOS} Printer', s)
      ]) {
        if (!diversa) continue;
        await t.ensureVisible(levetta(nome));
        await t.tap(levetta(nome));
        await gira(t);
      }
      await premi(t, 'Install');
      expect(installato(), (argomenti(m, d, s), cartella), reason: '$i qui');
    }
  });

  prova('mentre installa non si preme più niente', (t) async {
    await installa(t);
    await premi(t, 'Options');
    await premi(t, 'Install');
    expect(testo('Installing RustDesk'), findsOneWidget);
    expect(testo('Install'), findsNothing);
    expect(testo('Run without install'), findsNothing);
    final scelta = Scelta('/altrove');
    FilePicker.platform = scelta;
    await premi(t, 'Change');
    expect(scelta.da, null);
    expect(installato(), isNotNull);
  });

  prova('usare senza installare, se non si è aperto install.exe', (t) async {
    await installa(t);
    await premi(t, 'Run without install');
    expect(finto.chiamate.any((c) => c.$1 == 'installRunWithoutInstall'), true);
    finto.fissi['installShowRunWithoutInstall'] = true;
    await installa(t);
    expect(testo('Run without install'), findsNothing);
    expect(testo('Install'), findsOneWidget);
  });

  prova('se c\'è già ed è più vecchia si aggiorna', (t) async {
    finto.fissi['mainIsInstalledLowerVersion'] = true;
    await installa(t); // non installata: anche allora quella c'è «più vecchia»
    expect(testo('Update'), findsNothing);
    expect(testo('Run without install'), findsOneWidget);
    await installa(t, installata: true);
    expect(
        testo('This version is newer than the installed one.'), findsOneWidget);
    expect(testo('Run without install'), findsNothing);
    await premi(t, 'Update');
    expect(installato(), (' startmenu desktopicon', cartella));
    // uguale o più nuova: la copia aperta qui non andrebbe comunque
    finto.fissi['mainIsInstalledLowerVersion'] = false;
    await installa(t, installata: true);
    expect(testo('Install'), findsOneWidget);
    expect(testo('Run without install'), findsNothing);
  });

  prova('la stampante resta scelta solo se c\'è ancora', (t) async {
    final risposta = Completer<String>();
    for (final (stato, si) in [
      (Future<String>.value('true'), true),
      (Future<String>.value('false'), false),
      (Future<String>.value('boh'), false),
      (risposta.future, false) // non risponde: dopo cinque secondi si va avanti
    ]) {
      finto.chiamate.clear();
      finto.fissi['mainGetCommon'] = (_) => stato;
      await installa(t, prima: {'PRINTER': '1'});
      if (stato == risposta.future) {
        expect(find.byType(Barretta), findsOneWidget);
        await premi(t, 'Install');
        expect(installato(), null);
        await t.pump(const Duration(seconds: 5));
        await gira(t);
      }
      expect(find.byType(Barretta), findsNothing);
      await premi(t, 'Options');
      expect(
          t
              .widget<Interruttore>(levetta('Install {CondividOS} Printer'))
              .acceso,
          si);
      await premi(t, 'Install');
      expect(installato()!.$1.contains('printer'), si);
    }
  });

  prova('cambiare cartella ci aggiunge il nome dell\'app', (t) async {
    await installa(t);
    await premi(t, 'Options');
    final niente = Scelta(null), altrove = Scelta('/altrove');
    FilePicker.platform = niente;
    await premi(t, 'Change');
    expect(find.text(cartella), findsOneWidget);
    FilePicker.platform = altrove;
    await premi(t, 'Change');
    expect(altrove.da, cartella);
    expect(find.text('/altrove/CondividOS'), findsOneWidget);
    await premi(t, 'Install');
    expect(installato(), (' startmenu desktopicon', '/altrove/CondividOS'));
  });

  prova('se la cartella non è vuota lo dice, e prima chiede', (t) async {
    final dove = piena().path;
    await installa(t, dove: dove);
    for (final rinuncia in <Future<void> Function()>[
      () => premi(t, 'Cancel'),
      // chi preme Invio due volte di fila non deve cancellare niente
      () => t.sendKeyEvent(LogicalKeyboardKey.enter),
      () => t.sendKeyEvent(LogicalKeyboardKey.escape)
    ]) {
      await premi(t, 'Install');
      expect(testo('Install in this folder?'), findsOneWidget);
      await rinuncia();
      await gira(t);
      expect(testo('Install in this folder?'), findsNothing);
      expect(installato(), null);
      // e lascia aperte le opzioni, dove si cambia
      expect(testo('Change'), findsOneWidget);
      expect(testo('install-directory-not-empty-tip'), findsOneWidget);
    }
    await premi(t, 'Install');
    await premi(t, 'Install here');
    expect(installato(), (' startmenu desktopicon', dove));
    // aggiornando quella che c'è non c'è niente da chiedere
    finto.chiamate.clear();
    await installa(t, dove: dove);
    finto.fissi['mainIsInstalled'] = true;
    await premi(t, 'Install');
    expect(installato(), (' startmenu desktopicon', dove));
    // fino alla 1.5.6 il programma installato aveva un altro nome, e per l'app
    // non c'è: la cartella è la sua lo stesso
    finto.chiamate.clear();
    final nostra = '$dove/CondividOS';
    File('$nostra/rustdesk.exe')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    await installa(t, dove: nostra);
    await premi(t, 'Install');
    expect(installato(), (' startmenu desktopicon', nostra));
    // quella di un vecchio RustDesk invece non è nostra
    finto.chiamate.clear();
    File('$dove/rustdesk.exe').writeAsStringSync('x');
    await installa(t, dove: dove);
    await premi(t, 'Install');
    expect(testo('Install in this folder?'), findsOneWidget);
    await premi(t, 'Cancel');
    expect(installato(), null);
  });

  prova('una cartella che non si può leggere ferma tutto', (t) async {
    final d = piena();
    Process.runSync('chmod', ['000', d.path]);
    addTearDown(() => Process.runSync('chmod', ['755', d.path]));
    try {
      d.listSync();
      // le prove per Linux su GitHub girano da amministratore: legge tutto
      return markTestSkipped('chi prova può leggere ogni cartella');
    } on FileSystemException catch (_) {}
    await installa(t, dove: d.path);
    await premi(t, 'Options');
    await disco(t);
    final motivo = find.textContaining('Permission denied');
    expect(motivo, findsOneWidget);
    await premi(t, 'Install');
    expect(testo('The folder cannot be read'), findsOneWidget);
    expect(motivo, findsNWidgets(2));
    await premi(t, 'Close');
    expect(installato(), null);
    expect(testo('Install'), findsOneWidget);
  });

  prova('la licenza e la finestra', (t) async {
    await installa(t);
    await premi(t, 'End-user license agreement');
    expect(aperti, ['https://condividos.com/condizioni.html']);
    await t.dragFrom(const Offset(300, 20), const Offset(40, 40));
    expect(finestra, contains('startDragging'));
    if (Comandi.servono) {
      expect(find.bySemanticsLabel(Finto.traduci('Maximize')), findsNothing);
      await t.tap(find.bySemanticsLabel(Finto.traduci('Minimize')));
      await t.tap(find.bySemanticsLabel(Finto.traduci('Close')));
      expect(finestra, containsAllInOrder(['minimize', 'close']));
    }
  });

  for (final (nome, chiaro, destra, lunghe) in [
    ('scuro', false, false, false),
    ('chiaro', true, false, false),
    ('da destra', false, true, false),
    ('parole lunghe', true, false, true)
  ]) {
    prova('installazione a tutte le misure: $nome', (t) async {
      Finto.parole = lunghe;
      final dove = piena().path;
      for (final misura in const [
        Size(1200, 800),
        Size(800, 600),
        Size(600, 480),
        Size(440, 520),
        Size(320, 400)
      ]) {
        void guarda(String stato, {bool sotto = false}) {
          expect(t.takeException(), null, reason: '$misura $stato');
          expect(tagliate(t), isEmpty, reason: '$misura $stato');
          // sotto una domanda la finestra è coperta
          if (!sotto) {
            expect(persi(t, misura), isEmpty, reason: '$misura $stato');
          }
        }

        await installa(t,
            misura: misura, dove: dove, chiaro: chiaro, daDestra: destra);
        guarda('chiusa');
        await premi(t, 'Options');
        await disco(t);
        guarda('aperta');
        await premi(t, 'Install');
        guarda('domanda', sotto: true);
        expect(testo('Cancel').hitTestable(), findsOneWidget);
        expect(testo('Install here').hitTestable(), findsOneWidget);
        await premi(t, 'Install here');
        guarda('installa');
      }
    });
  }

  prova('l\'aggiornamento si scarica, e intanto si può annullare', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    double? parte() => t.widget<Barretta>(find.byType(Barretta)).parte;
    // chi chiude mentre si controlla non scarica niente
    final risposta = Completer<String>();
    finto.fissi['mainGetCommon'] = (_) => risposta.future;
    handleUpdate(pagina);
    await gira(t);
    expect(testo('Preparing for installation ...'), findsOneWidget);
    expect(parte(), null);
    await premi(t, 'Close');
    risposta.complete(file);
    await gira(t);
    expect(detto('download-new-version'), isEmpty);

    scarica(50);
    handleUpdate(pagina);
    await gira(t);
    expect(testo('Downloading {CondividOS}'), findsOneWidget);
    expect(detto('download-new-version'), [file]);
    expect(parte(), null);
    evento('download-new-version', {'id': 'uno'});
    await gira(t);
    expect(parte(), .25);
    scarica(50, dati: 'error:Downloader not found');
    await premi(t, 'Cancel');
    await t.pump(const Duration(milliseconds: 300));
    await gira(t);
    expect(detto('cancel-downloader'), ['uno']);
    expect(find.byType(Barretta), findsNothing);
    expect(testo('Update failed'), findsNothing);
  });

  prova('l\'aggiornamento finito si installa, e se no dice perché', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    scarica(200);
    handleUpdate(pagina);
    await gira(t);
    evento('download-new-version', {'id': 'uno'});
    await gira(t);
    expect(detto('remove-downloader'), ['uno']);
    expect(testo('{CondividOS} Update'), findsOneWidget);
    expect(detto('update-me'), isEmpty);
    // parte da solo dopo cinque secondi
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await gira(t);
    expect(detto('update-me'), [file]);
    evento('update-me', {'error': 'Access is denied'});
    await gira(t);
    expect(testo('Update failed'), findsOneWidget);
    expect(find.text('Access is denied'), findsOneWidget);
    await premi(t, 'Download');
    expect(aperti, [pagina]);
    expect(testo('Update failed'), findsNothing);
  });

  prova('se non si scarica dice perché, e riprova', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    Future<void> riprova(String motivo) async {
      expect(testo('Update failed'), findsOneWidget, reason: motivo);
      expect(find.text(motivo), findsOneWidget);
      finto.chiamate.clear();
      scarica(50);
      await premi(t, 'Retry');
      expect(testo('Downloading {CondividOS}'), findsOneWidget);
      expect(detto('download-new-version'), [file]);
    }

    finto.fissi['mainGetCommon'] =
        (_) => Future<String>.value('error:no route to host');
    handleUpdate(pagina);
    await gira(t);
    await riprova('no route to host');
    evento('download-new-version', {'error': 'Invalid download url'});
    await gira(t);
    await riprova('Invalid download url');
    evento('download-new-version', {'id': 'uno'});
    await gira(t);
    scarica(50, dati: 'error:disk full');
    await t.pump(const Duration(milliseconds: 300));
    await gira(t);
    await riprova('disk full');
    // qualche risposta che non si legge si sopporta, poi si dice
    evento('download-new-version', {'id': 'uno'});
    scarica(50, dati: 'boh');
    await gira(t);
    await t.pump(const Duration(seconds: 2));
    await gira(t);
    expect(testo('Update failed'), findsOneWidget);
    await premi(t, 'Close');
    expect(testo('Update failed'), findsNothing);
  });
}
