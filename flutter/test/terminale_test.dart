import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/schede.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/casa/terminale.dart';
import 'package:flutter_hbb/desktop/pages/terminal_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/rustdesk_terminal.dart';
import 'package:flutter_test/flutter_test.dart'
    hide isLinux, isMacOS, isWindows;
import 'package:get/get.dart';
import 'package:xterm/xterm.dart';

import 'casa_test.dart' show azzera, persi, tagliate;
import 'collegata.dart';
import 'finto.dart';

// CondividOS: il terminale, i tunnel e Desktop remoto.

const pc = '905771320';

/// Gli appunti di questo computer, e se il sistema li rifiuta.
String? appunti;
bool rifiutati = false;

void prova(String nome, Future<void> Function(WidgetTester) fai) =>
    testWidgets(nome, (t) async {
      azzera();
      appunti = null;
      rifiutati = false;
      final m = t.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.getData') return {'text': appunti};
        if (c.method != 'Clipboard.setData') return null;
        if (rifiutati) throw PlatformException(code: 'no');
        appunti = c.arguments['text'];
        return null;
      });
      await fai(t);
      await chiudiCollegata(t);
      m.setMockMethodCallHandler(SystemChannels.platform, null);
    },
        variant: TargetPlatformVariant.only(isWindows
            ? TargetPlatform.windows
            : isLinux
                ? TargetPlatform.linux
                : TargetPlatform.macOS));

List<Map<String, dynamic>> chiamate(String nome) => [
      for (final (n, a) in finto.chiamate)
        if (n == nome) a
    ];

Future<void> premi(WidgetTester t, String nome) async {
  await t.tap(find.bySemanticsLabel(nome));
  await gira(t);
}

/// Lascia finire quello che parla davvero con il sistema: le porte.
Future<void> vero(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await t.pump();
  }
  await gira(t);
}

// --- tunnel ---

Finder campo(String nome) => find.descendant(
    of: find.widgetWithText(CampoTesto, nome),
    matching: find.byType(EditableText));

/// La finestra dei tunnel, con un nucleo che tiene davvero l'elenco.
Future<void> tunnel(WidgetTester t,
    [Size misura = const Size(760, 700)]) async {
  await apriCollegata(t, Finestra.tunnel, misura);
  final aperti = [
    [8080, 'localhost', 80],
    [15432, '192.168.1.20', 5432]
  ];
  final prima = finto.fissi['mainGetPeerSync'] as String Function(Map);
  finto.fissi.addAll({
    'mainGetPeerSync': (Map a) =>
        jsonEncode({...jsonDecode(prima(a)), 'port_forwards': aperti}),
    'sessionAddPortForward': (Map a) {
      aperti.add([a['localPort'], a['remoteHost'], a['remotePort']]);
      return Future<void>.value();
    },
    'sessionRemovePortForward': (Map a) {
      aperti.removeWhere((x) => x[0] == a['localPort']);
      return Future<void>.value();
    }
  });
}

/// Riempie i campi e preme Invio.
Future<void> aggiungi(
    WidgetTester t, String qui, String dove, String la) async {
  for (final (nome, testo) in [
    ('Porta locale', qui),
    ('Indirizzo remoto', dove),
    ('Porta remota', la)
  ]) {
    await t.enterText(campo(nome), testo);
  }
  await t.testTextInput.receiveAction(TextInputAction.done);
  await vero(t);
}

// --- terminale ---

void scrive(String testo, [int n = 1]) => manda(pc, 'terminal_response', {
      'type': 'data',
      'terminal_id': n,
      'data': base64Encode(utf8.encode(testo))
    });

/// Un programma nel terminale [n] vuole scrivere negli appunti.
Future<void> chiede(WidgetTester t, String testo, [int n = 1]) async {
  scrive('\x1b]52;c;${base64Encode(utf8.encode(testo))}\x07', n);
  await gira(t);
}

Future<void> aperto(WidgetTester t, int n) async {
  manda(pc, 'terminal_response',
      {'type': 'opened', 'terminal_id': n, 'success': true, 'message': ''});
  await gira(t);
}

Future<void> terminale(WidgetTester t,
    [Size misura = const Size(760, 700)]) async {
  await apriCollegata(t, Finestra.terminale, misura);
  await collegato(t, pc, sistema: 'Linux');
  await aperto(t, 1);
}

const altro = '774120993';

/// Quello che chiede la finestra principale a una già aperta.
Future<void> daFuori(WidgetTester t, String cosa, Map dati) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      'mixin.one/flutter_multi_window_channel',
      const StandardMethodCodec().encodeMethodCall(
          MethodCall(cosa, {'fromWindowId': 0, 'arguments': jsonEncode(dati)})),
      (_) {});
  await gira(t, 14);
}

const chiedeAppunti = 'Un programma vuole copiare del testo nei tuoi appunti.';
const tieni = 'Tieni aperto quando ti scolleghi';

Finder avviso() => find.byType(AvvisoAppunti);

void main() {
  setUpAll(preparaFinto);

  for (final quale in [Finestra.terminale, Finestra.tunnel, Finestra.rdp]) {
    for (final (come, parole, daDestra) in [
      ('', false, false),
      (', parole più lunghe', true, false),
      (', da destra a sinistra', false, true)
    ]) {
      prova('a ogni larghezza si vede tutto: ${quale.name}$come', (t) async {
        Finto.parole = parole;
        await apriCollegata(t, quale, const Size(440, 700),
            daDestra: daDestra, chiaro: parole);
        await collegato(t, pc);
        if (quale == Finestra.terminale) {
          await aperto(t, 1);
          await chiede(t, 'testo');
          expect(avviso(), findsOneWidget);
        } else if (quale == Finestra.tunnel) {
          await t.tap(find.widgetWithText(Pulsante, Finto.traduci('Add')));
          await gira(t);
          expect(find.byType(Sbaglio), findsOneWidget);
        }
        for (var w = 440.0; w <= 1200; w += 20) {
          final finestra = Size(w, 700);
          t.view.physicalSize = finestra * 2;
          await t.pump();
          expect(t.takeException(), isNull, reason: 'larga $w');
          expect(persi(t, finestra), isEmpty, reason: 'larga $w');
          if (!parole) {
            expect(tagliate(t), isEmpty, reason: 'larga $w');
          }
        }
      });
    }
  }

  prova('i tunnel: si aggiungono, si copiano, si tolgono', (t) async {
    await tunnel(t);
    expect(find.text('localhost:8080'), findsOneWidget);
    expect(find.text("porta 80 dell'altro computer"), findsOneWidget);
    expect(find.text('arriva a 192.168.1.20, porta 5432'), findsOneWidget);

    final libera = (await t.runAsync(() async {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final porta = s.port;
      await s.close();
      return porta;
    }))!;
    // l'indirizzo vuoto è l'altro computer
    await aggiungi(t, '$libera', ' ', '8000');
    var nuovo = chiamate('sessionAddPortForward').single;
    expect([nuovo['localPort'], nuovo['remoteHost'], nuovo['remotePort']],
        [libera, 'localhost', 8000]);
    expect(find.text('localhost:$libera'), findsOneWidget);
    expect(find.byType(Sbaglio), findsNothing);
    for (final e in t.widgetList<EditableText>(find.byType(EditableText))) {
      expect(e.controller.text, isEmpty);
    }
    // pronti per il prossimo
    expect(t.widget<EditableText>(campo('Porta locale')).focusNode.hasFocus,
        isTrue);

    await premi(t, 'Copia localhost:$libera');
    expect(appunti, 'localhost:$libera');
    expect(find.text('Copiato: localhost:$libera'), findsOneWidget);

    // tolto e rimesso, anche se chi lo usava tiene ancora la porta
    final ancora = (await t.runAsync(
        () => ServerSocket.bind(InternetAddress.loopbackIPv4, libera)))!;
    await t.tap(find.bySemanticsLabel('Togli questo tunnel').last);
    await gira(t);
    expect(chiamate('sessionRemovePortForward').single['localPort'], libera);
    expect(find.text('localhost:$libera'), findsNothing);
    await aggiungi(t, '$libera', '192.168.1.30', '22');
    nuovo = chiamate('sessionAddPortForward').last;
    expect(nuovo['remoteHost'], '192.168.1.30');
    expect(find.text('arriva a 192.168.1.30, porta 22'), findsOneWidget);
    await t.runAsync(() => ancora.close());

    // senza tunnel non si sta ascoltando niente
    expect(find.textContaining('In ascolto.'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      conCalma();
      await t.tap(find.bySemanticsLabel('Togli questo tunnel').first);
      await gira(t);
    }
    expect(find.textContaining('In ascolto.'), findsNothing);
    expect(find.byType(CampoTesto), findsNWidgets(3));
  });

  prova('un doppio clic aggiunge un tunnel solo, senza lamentarsi', (t) async {
    await tunnel(t);
    final libera = (await t.runAsync(() async {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final porta = s.port;
      await s.close();
      return porta;
    }))!;
    await t.enterText(campo('Porta locale'), '$libera');
    await t.enterText(campo('Porta remota'), '80');
    for (var i = 0; i < 2; i++) {
      await t.tap(find.widgetWithText(Pulsante, 'Aggiungi'));
      await t.pump(const Duration(milliseconds: 40));
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 40));
    }
    await vero(t);
    expect(chiamate('sessionAddPortForward'), hasLength(1));
    expect(find.byType(Sbaglio), findsNothing);
  });

  prova('un tunnel sbagliato dice cosa non va, sul campo giusto', (t) async {
    // bassa: il testo rosso starebbe sotto il bordo
    await tunnel(t, const Size(440, 520));
    final occupata = (await t
        .runAsync(() => ServerSocket.bind(InternetAddress.loopbackIPv4, 0)))!;
    for (final (qui, la, sbaglio, dove) in [
      ('', '80', 'Scrivi le due porte', 'Porta locale'),
      ('8081', '', 'Scrivi le due porte', 'Porta remota'),
      ('99999', '80', 'La porta arriva fino a 65535', 'Porta locale'),
      ('8081', '70000', 'La porta arriva fino a 65535', 'Porta remota'),
      ('8080', '80', "La porta 8080 è già nell'elenco", 'Porta locale'),
      (
        '${occupata.port}',
        '80',
        "La porta ${occupata.port} non è libera su questo computer: scegline un'altra",
        'Porta locale'
      )
    ]) {
      await aggiungi(t, qui, '', la);
      final rosso = find.text(sbaglio);
      expect(rosso, findsOneWidget, reason: '$qui → $la');
      expect(t.widget<EditableText>(campo(dove)).focusNode.hasFocus, isTrue,
          reason: '$qui → $la');
      expect(
          t.widget<CampoTesto>(find.widgetWithText(CampoTesto, dove)).sbagliato,
          isTrue);
      expect(rosso.hitTestable(), findsOneWidget, reason: 'non si vede');
      expect(t.getRect(rosso).top,
          greaterThan(t.getRect(campo('Porta remota')).bottom));
      expect(t.getRect(rosso).bottom,
          lessThan(t.getRect(campo('Indirizzo remoto')).top));
    }
    await t.runAsync(() => occupata.close());
    expect(chiamate('sessionAddPortForward'), isEmpty);

    // zero non è una porta, le lettere neanche
    await t.enterText(campo('Porta locale'), '0a80b');
    expect(t.widget<EditableText>(campo('Porta locale')).controller.text, '80');
  });

  prova('i tunnel si usano anche solo con la tastiera', (t) async {
    await tunnel(t);
    await t.tap(campo('Porta locale'));
    for (var i = 0; i < 3; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await gira(t);
    expect(find.text('Scrivi le due porte'), findsOneWidget);
    // dal campo sbagliato all'indietro: la × dell'ultimo tunnel
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await gira(t);
    expect(find.text('localhost:15432'), findsNothing);
    expect(find.text('localhost:8080'), findsOneWidget);
  });

  prova('i tunnel di più computer, ognuno nella sua scheda', (t) async {
    await tunnel(t);
    Finder aperta(String id) => find.byKey(ValueKey(id)).hitTestable();
    await daFuori(t, kWindowEventNewPortForward, {'id': altro, 'isRDP': false});
    expect(find.text('NAS-Archivio'), findsOneWidget);
    expect(aperta(altro), findsOneWidget);
    // chiederlo di nuovo mostra la scheda che c'è già
    await daFuori(t, kWindowEventNewPortForward, {'id': pc, 'isRDP': false});
    expect(find.text('Ufficio-Reception'), findsOneWidget);
    expect(aperta(pc), findsOneWidget);
    // si finisce di scrivere dopo aver guardato di là
    await t.enterText(campo('Porta locale'), '80');
    for (final nome in ['NAS-Archivio', 'Ufficio-Reception']) {
      await t.tap(find.text(nome), kind: PointerDeviceKind.mouse);
      await gira(t);
    }
    final porta = t.widget<EditableText>(campo('Porta locale'));
    expect(porta.focusNode.hasFocus, isTrue);
    expect(
        porta.controller.selection, const TextSelection.collapsed(offset: 2));
  });

  prova('Desktop remoto si riapre, con la porta scelta', (t) async {
    finto.fissi['mainGetPeerOptionSync'] =
        (Map a) => a['key'] == 'rdp_port' ? '3390' : '';
    await apriCollegata(t, Finestra.rdp, const Size(760, 700));
    expect(find.text("porta 3390 dell'altro computer"), findsOneWidget);
    expect(find.textContaining('In ascolto.'), findsOneWidget);
    await premi(t, 'Apri Desktop remoto');
    expect(chiamate('sessionNewRdp'), hasLength(1));
  });

  // Sulle macchine lente, scrivendo in fretta, "cd /tmp" diventava "ccd /ttmp".
  testWidgets('le lettere scritte in fretta non si ripetono', (t) async {
    var campo = '', atteso = '', uscito = '';
    var cliente = 0;
    // Quello che l'app ha chiesto al campo di testo del sistema e che non gli è ancora arrivato.
    final inViaggio = <(MethodCall, Completer<Object?>)>[];
    t.testTextInput.unregister();
    addTearDown(t.testTextInput.register);
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.textInput, (c) {
      final risposta = Completer<Object?>();
      inViaggio.add((c, risposta));
      return risposta.future;
    });
    Future<void> arriva() async {
      final (c, risposta) = inViaggio.removeAt(0);
      if (c.method == 'TextInput.setClient') cliente = c.arguments[0];
      if (c.method == 'TextInput.setEditingState') campo = c.arguments['text'];
      risposta.complete(null);
      await t.idle();
      // Partono insieme, e fra l'una e l'altra il sistema non fa in tempo a leggere un tasto.
      if (c.method == 'TextInput.setEditingState' && inViaggio.isNotEmpty) {
        await arriva();
      }
    }

    Future<void> scrivi(String testo) async {
      campo += testo;
      atteso += testo;
      m.handlePlatformMessage(
          SystemChannels.textInput.name,
          SystemChannels.textInput.codec.encodeMethodCall(
              MethodCall('TextInputClient.updateEditingState', [
            cliente,
            TextEditingValue(
                    text: campo,
                    selection: TextSelection.collapsed(offset: campo.length))
                .toJSON()
          ])),
          (_) {});
      await t.idle();
    }

    final terminale = RustDeskTerminal(
        clipboardWritePermission: () => TerminalClipboardWritePermission.denied,
        onClipboardWrite: (_) async => false)
      ..onOutput = (x) => uscito += x;
    final fuoco = FocusNode();
    addTearDown(fuoco.dispose);
    await t.pumpWidget(
        MaterialApp(home: TerminalView(terminale, focusNode: fuoco)));
    fuoco.requestFocus();
    await t.pump();
    while (inViaggio.isNotEmpty) {
      await arriva();
    }

    final caso = Random(1);
    for (var i = 0; i < 2000; i++) {
      if (inViaggio.isNotEmpty && caso.nextBool()) {
        await arriva();
      } else {
        await scrivi(
            caso.nextInt(20) == 0 ? 'perché' : 'aab c'[caso.nextInt(5)]);
      }
    }
    expect(uscito, atteso);

    // I movimenti del mouse passano di lì anche loro, e uguali ci arrivano tutti.
    uscito = '';
    terminale.textInput('\x1b[M !!');
    terminale.textInput('\x1b[M !!');
    expect(uscito, '\x1b[M !!' * 2);
    m.setMockMethodCallHandler(SystemChannels.textInput, null);
  });

  test('intorno al terminale avanza spazio, mai mezza riga', () {
    for (final riga in [16.0, 17.0]) {
      for (var alto = 1.0; alto < 1500; alto += .5) {
        final m = margineTerminale(800, alto, riga);
        expect(m.top, m.bottom);
        expect(m.top, greaterThanOrEqualTo(0));
        final righe = (alto - m.vertical) / riga;
        if (alto > 40) expect(righe, closeTo(righe.round(), 1e-9));
        if (alto > 400) expect(m.top, inInclusiveRange(20, 20 + riga / 2));
      }
    }
    expect(margineTerminale(800, 500, null).top, 20);
    expect(margineTerminale(800, double.infinity, 17).top, 20);
  });

  prova('il terminale mostra solo righe intere, e scuro anche di giorno',
      (t) async {
    await apriCollegata(t, Finestra.terminale, const Size(760, 700),
        chiaro: true);
    await collegato(t, pc, sistema: 'Linux');
    await aperto(t, 1);
    final vista = find.byType(TerminalView);
    for (final alto in [300.0, 455.0, 599.0, 600.0, 701.0, 1013.0]) {
      t.view.physicalSize = Size(760, alto) * 2;
      await gira(t);
      final r = t.state<TerminalViewState>(vista).renderTerminal;
      final righe = t.widget<TerminalView>(vista).terminal.viewHeight;
      final riga = isMacOS ? 17.0 : 16.0;
      expect(r.cellSize.height, riga);
      expect(r.size.height, closeTo(riga * righe, 1e-6), reason: 'alta $alto');
      // in una finestra bassa la riga in fondo lascia il posto al testo
      expect(find.text(tieni), alto < 600 ? findsNothing : findsOneWidget);
    }
    expect(t.widget<TerminalView>(vista).theme, same(temaTerminale));
  });

  prova('un programma vuole copiare: si permette, per sempre', (t) async {
    await terminale(t);
    await chiede(t, 'primo');
    expect(find.textContaining(chiedeAppunti), findsOneWidget);
    expect(find.textContaining('Vale per tutti i terminali'), findsOneWidget);
    expect(appunti, isNull);
    // vale l'ultimo testo, senza un secondo avviso
    await chiede(t, 'secondo');
    await premi(t, 'Permetti');
    expect(appunti, 'secondo');
    expect(finto.opzioni[kOptionAllowTerminalClipboardWrite], 'Y');
    expect(find.text('Da ora i programmi possono copiare'), findsOneWidget);
    expect(avviso(), findsNothing);
    // da qui in poi copiano da soli
    await chiede(t, 'terzo');
    expect(appunti, 'terzo');
    expect(avviso(), findsNothing);
  });

  prova('un programma vuole copiare: no, e non lo chiede più', (t) async {
    await terminale(t);
    await chiede(t, 'primo');
    await premi(t, 'No');
    expect(finto.opzioni[kOptionAllowTerminalClipboardWrite], 'N');
    expect(avviso(), findsNothing);
    await chiede(t, 'secondo');
    expect(avviso(), findsNothing);
    expect(appunti, isNull);
  });

  prova('permesso già dato ma serve un clic: si copia solo quel testo',
      (t) async {
    await terminale(t);
    finto.opzioni[kOptionAllowTerminalClipboardWrite] = 'Y';
    rifiutati = true;
    await chiede(t, 'primo');
    expect(find.textContaining(chiedeAppunti), findsOneWidget);
    expect(find.textContaining('Vale per tutti i terminali'), findsNothing);
    // se non riesce l'avviso resta, e si può riprovare
    await premi(t, 'Copia');
    expect(avviso(), findsOneWidget);
    rifiutati = false;
    await premi(t, 'Copia');
    expect(appunti, 'primo');
    expect(avviso(), findsNothing);
    rifiutati = true;
    await chiede(t, 'secondo');
    await premi(t, 'No');
    expect(avviso(), findsNothing);
    expect(finto.opzioni[kOptionAllowTerminalClipboardWrite], 'Y');
  });

  prova("con le impostazioni bloccate non chiede niente", (t) async {
    finto.fissi['mainIsOptionFixed'] =
        (Map a) => a['key'] == kOptionAllowTerminalClipboardWrite;
    await terminale(t);
    await chiede(t, 'primo');
    expect(avviso(), findsNothing);
    expect(appunti, isNull);
  });

  prova('tenerlo aperto: dalla riga in fondo e dal tasto destro', (t) async {
    var acceso = false;
    await apriCollegata(t, Finestra.terminale, const Size(760, 700));
    finto.fissi.addAll({
      'sessionGetToggleOptionSync': (Map a) =>
          a['arg'] == kOptionTerminalPersistent && acceso,
      'sessionToggleOption': (Map a) {
        if (a['value'] == kOptionTerminalPersistent) acceso = !acceso;
        return Future<void>.value();
      }
    });
    await collegato(t, pc);
    await aperto(t, 1);
    Interruttore riga() => t.widget(find.byType(Interruttore));
    expect(riga().acceso, isFalse);
    await t.tap(find.byType(Interruttore));
    await gira(t);
    expect(acceso, isTrue);
    expect(riga().acceso, isTrue);

    // dal menu della scheda, e la riga in fondo se ne accorge
    await t.tap(find.text('#1 Ufficio-Reception'), buttons: kSecondaryButton);
    await gira(t);
    // le scorciatoie: per chiudere, solo quando funziona
    final tasti = isMacOS ? '⌘ ' : 'Ctrl + Maiusc + ';
    expect(find.text('${tasti}T'), findsOneWidget);
    expect(find.text('${tasti}W'), findsNothing);
    levette() => t.widgetList<Levetta>(find.byType(Levetta));
    expect([for (final l in levette()) l.acceso], [true, true]);
    await t.tap(find.text(tieni).last);
    await gira(t);
    expect(acceso, isFalse);
    expect(riga().acceso, isFalse);
    // il menu è ancora aperto, e fa vedere che si è cambiato
    expect([for (final l in levette()) l.acceso], [false, false]);
  });

  // la × della finestra toglie tutte le schede insieme, e la finestra si riusa
  for (final (quale, evento) in [
    (Finestra.file, kWindowEventNewFileTransfer),
    (Finestra.terminale, kWindowEventNewTerminal),
    (Finestra.tunnel, kWindowEventNewPortForward)
  ]) {
    prova('riaperta, lo scudo non è quello di prima: ${quale.name}', (t) async {
      await apriCollegata(t, quale, const Size(1000, 700));
      await collegato(t, pc);
      if (quale == Finestra.file) await pannelli(t, pc);
      scudo() => find.descendant(
          of: find.byType(Scudo), matching: find.byType(PulsanteIcona));
      expect(scudo(), findsOneWidget);
      Get.find<DesktopTabController>().clear();
      await gira(t);
      await daFuori(t, evento, {'id': pc, 'isRDP': false});
      expect(find.byType(Scudo), findsOneWidget);
      expect(scudo(), findsNothing);
    });
  }

  prova('più terminali: aprire, passare, chiudere', (t) async {
    await terminale(t, const Size(1000, 700));
    List<String> schede() => [
          for (final e in find.textContaining(' Ufficio-Reception').evaluate())
            (e.widget as Text).data!
        ];
    // Cmd sul Mac, altrove Ctrl; con Maiusc dove Ctrl serve al terminale
    Future<void> cmd(LogicalKeyboardKey tasto, {bool maiusc = false}) async {
      final insieme = [
        isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft,
        if (maiusc && !isMacOS) LogicalKeyboardKey.shiftLeft
      ];
      for (final k in insieme) {
        await t.sendKeyDownEvent(k);
      }
      await t.sendKeyEvent(tasto);
      for (final k in insieme.reversed) {
        await t.sendKeyUpEvent(k);
      }
      await gira(t, 14);
    }

    Terminal davanti() => t
        .widget<TerminalView>(find.byType(TerminalView).hitTestable())
        .terminal;

    // con una sola scheda non si chiude la finestra
    await cmd(LogicalKeyboardKey.keyW, maiusc: true);
    expect(schede(), hasLength(1));

    await premi(t, 'Nuova scheda');
    await gira(t);
    await aperto(t, 2);
    await cmd(LogicalKeyboardKey.keyT, maiusc: true);
    await aperto(t, 3);
    expect(schede(), [for (var i = 1; i < 4; i++) '#$i Ufficio-Reception']);
    // uno solo per computer si collega, gli altri si aprono e basta
    expect(chiamate('sessionStart').length + chiamate('sessionAddSync').length,
        lessThanOrEqualTo(2));

    for (var i = 1; i < 4; i++) {
      scrive('terminale $i', i);
    }
    await gira(t);
    for (final (tasto, testo) in [
      (LogicalKeyboardKey.digit1, 'terminale 1'),
      (LogicalKeyboardKey.digit3, 'terminale 3'),
      (LogicalKeyboardKey.digit2, 'terminale 2')
    ]) {
      await cmd(tasto);
      expect(davanti().buffer.getText().trim(), testo);
    }

    await t.tap(find.text('#2 Ufficio-Reception'), buttons: kSecondaryButton);
    await gira(t);
    expect(find.text(isMacOS ? '⌘ W' : 'Ctrl + Maiusc + W'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await gira(t);

    // l'avviso è di chi l'ha chiesto: chiusa la scheda, non ha più senso
    await chiede(t, 'testo', 2);
    expect(avviso(), findsOneWidget);
    await cmd(LogicalKeyboardKey.keyW, maiusc: true);
    expect(schede(), ['#1 Ufficio-Reception', '#3 Ufficio-Reception']);
    expect(avviso(), findsNothing);

    // l'altro ha scritto exit
    manda(pc, 'terminal_response',
        {'type': 'closed', 'terminal_id': 3, 'exit_code': 0});
    await gira(t);
    expect(schede(), ['#1 Ufficio-Reception']);
    expect(davanti().buffer.getText().trim(), 'terminale 1');
  });

  prova('quello che non va lo dice nel terminale, in italiano', (t) async {
    await terminale(t);
    String dentro() => t
        .widget<TerminalView>(find.byType(TerminalView).hitTestable())
        .terminal
        .buffer
        .getText();
    manda(pc, 'terminal_response', {
      'type': 'opened',
      'terminal_id': 1,
      'success': false,
      'message': 'shell {non} trovata'
    });
    manda(pc, 'terminal_response',
        {'type': 'error', 'terminal_id': 1, 'message': 'service not found'});
    await gira(t);
    expect(dentro(),
        contains('Il terminale non si è aperto: shell {non} trovata'));
    expect(dentro(), contains('Errore del terminale: service not found'));

    finto.fissi['sessionOpenTerminal'] = (_) => Completer<void>().future;
    await premi(t, 'Nuova scheda');
    await gira(t);
    await t.pump(const Duration(seconds: 5));
    await gira(t);
    expect(dentro(),
        contains('Il terminale non si è aperto: il collegamento non risponde'));
  });

  prova('premendo quello che sta intorno si continua a scrivere', (t) async {
    await terminale(t);
    final fuoco = t.widget<TerminalView>(find.byType(TerminalView)).focusNode!;
    expect(fuoco.hasFocus, isTrue, reason: 'appena aperto');
    await t.tap(find.byType(Interruttore));
    await gira(t);
    expect(fuoco.hasFocus, isTrue, reason: 'interruttore');
    await chiede(t, 'testo');
    await premi(t, 'Permetti');
    expect(fuoco.hasFocus, isTrue, reason: 'avviso');
    await t.tap(find.text('#1 Ufficio-Reception'), buttons: kSecondaryButton);
    await gira(t);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await gira(t);
    expect(fuoco.hasFocus, isTrue, reason: 'menu');
  });

  prova('tornando alla finestra si può scrivere', (t) async {
    Future<void> torna() async {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'mixin.one/flutter_multi_window_channel',
          const StandardMethodCodec()
              .encodeMethodCall(const MethodCall('onEvent', {
            'fromWindowId': 1,
            'arguments': {'eventName': 'focus', 'windowId': 1}
          })),
          (_) {});
      await vero(t); // il sistema risponde fuori dal tempo finto
    }

    bool scrive() => t
        .widget<TerminalView>(find.byType(TerminalView))
        .focusNode!
        .hasPrimaryFocus;
    await apriCollegata(t, Finestra.terminale, const Size(760, 700));
    // mentre si collega si passa a un altro programma, e intanto si chiude il
    // riquadro d'attesa, che aveva la tastiera
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await gira(t);
    await collegato(t, pc, sistema: 'Linux');
    await aperto(t, 1);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await torna();
    expect(scrive(), isTrue);
    // sul Mac una finestra secondaria può restare «nascosta» anche da davanti
    if (isMacOS) {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await gira(t);
      expect(scrive(), isFalse);
      await torna();
      expect(t.binding.lifecycleState, AppLifecycleState.resumed);
      expect(scrive(), isTrue);
    }
    // con un menu aperto frecce e Invio restano al menu: di là rifarebbero
    // l'ultimo comando
    await t.tap(find.text('#1 Ufficio-Reception'), buttons: kSecondaryButton);
    await gira(t);
    await torna();
    expect(scrive(), isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await gira(t);
    expect(scrive(), isTrue);
    // con una domanda aperta la tastiera resta alla domanda
    finto.fissi['sessionGetRemember'] = Future<bool?>.value(false);
    manda(pc, 'msgbox', {
      'type': 'input-password',
      'title': '',
      'text': '',
      'link': '',
      'hasRetry': 'false'
    });
    await gira(t);
    await torna();
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue);
  });

  prova('un altro computer nella stessa finestra', (t) async {
    await terminale(t);
    await daFuori(t, kWindowEventNewTerminal, {'id': altro});
    expect(find.text('#2 NAS-Archivio'), findsOneWidget);
    // la riga in fondo è già di quello nuovo, che intanto si collega
    expect(t.widget<Interruttore>(find.byType(Interruttore)).vai, isNotNull);
    await collegato(t, altro, sistema: 'Linux');
    await t.tap(find.byType(Interruttore));
    await gira(t);
    expect(chiamate('sessionToggleOption').single['sessionId'],
        ffiDi('terminal_$altro').sessionId);
  });

  prova('il titolo della finestra dice sempre che computer è', (t) async {
    await terminale(t);
    final titoli = <String>[];
    const canale = MethodChannel('mixin.one/flutter_multi_window');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canale,
        (c) async {
      if (c.method == 'setTitle') titoli.add(c.arguments['title']);
      return c.method.startsWith('is') ? false : null;
    });
    await premi(t, 'Nuova scheda');
    expect(titoli.last, 'Ufficio-Reception - Terminale - CondividOS');
    // il nome arriva quando il computer risponde
    await daFuori(t, kWindowEventNewTerminal, {'id': altro});
    await collegato(t, altro, sistema: 'Linux');
    expect(titoli.last, 'NAS-Archivio - Terminale - CondividOS');
  });

  prova('i tasti vanno al terminale che si vede, o alla sua domanda',
      (t) async {
    finto.fissi['sessionGetRemember'] = Future<bool?>.value(false);
    String? doveVanno() => FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<TerminalPage>()
        ?.id;
    await terminale(t, const Size(1000, 700));
    await daFuori(t, kWindowEventNewTerminal, {'id': altro});
    await collegato(t, altro, sistema: 'Linux');
    expect(doveVanno(), altro);
    // cade quello che non si vede, e chiede di nuovo la password
    manda(pc, 'msgbox', {
      'type': 'input-password',
      'title': '',
      'text': '',
      'link': '',
      'hasRetry': 'false'
    });
    await gira(t);
    expect(doveVanno(), altro);
    await t.tap(find.text('#1 Ufficio-Reception'));
    await gira(t);
    expect(t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue);
    await t.tap(find.text('#2 NAS-Archivio'));
    await gira(t);
    expect(doveVanno(), altro);
    // due dello stesso computer hanno la stessa domanda, che resta aperta
    // passando dall'uno all'altro
    await daFuori(t, kWindowEventNewTerminal, {'id': pc});
    await aperto(t, 2);
    for (final n in [1, 3, 1]) {
      await t.tap(find.text('#$n Ufficio-Reception'));
      await gira(t);
      expect(
          t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
          isTrue,
          reason: '$n');
    }
  });

  prova('tasto destro nel terminale: copia o incolla', (t) async {
    await terminale(t);
    scrive('ciao mondo');
    await gira(t);
    final r =
        t.state<TerminalViewState>(find.byType(TerminalView)).renderTerminal;
    final riga = r.localToGlobal(const Offset(4, 8));
    final g = await t.startGesture(riga, kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 4; i++) {
      await g.moveBy(Offset(r.cellSize.width, 0));
      await t.pump(const Duration(milliseconds: 20));
    }
    await g.up();
    await gira(t);
    Future<void> destro() async {
      await t.tapAt(riga,
          buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
      await gira(t);
    }

    await destro();
    expect(appunti, isNotNull);
    expect('ciao mondo', startsWith(appunti!));
    appunti = 'uptime';
    await destro();
    expect(
        chiamate('sessionSendTerminalInput').last['data'], contains('uptime'));
  });
}
