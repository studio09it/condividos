import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/barra.dart' show Comandi, primaMisura;
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/impostazioni.dart';
import 'package:flutter_hbb/desktop/casa/menu.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/schede.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show SettingsTabKey;
import 'package:flutter_hbb/desktop/widgets/refresh_wrapper.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart' show WindowType;
import 'package:flutter_test/flutter_test.dart' hide isMacOS, isWindows;
import 'package:get/get.dart';

import 'casa_test.dart' show tagliate;
import 'collegata.dart';
import 'finto.dart';

// CondividOS: i pezzi comuni alle finestre nuove.

class _Pagina extends PaginaImp {
  _Pagina(String nome, SettingsTabKey per, this.righe, {this.protetta = false})
      : super(nome, 'info', per: {per});
  final List<Imp> righe;
  final bool protetta;
  @override
  List<SezioneImp> sezioni(BuildContext context) =>
      [SezioneImp('Sezione di $nome', righe, protetta: protetta)];
}

TestGesture? _mouse;

Future<void> _monta(WidgetTester t, Widget figlio,
    [Size misura = const Size(1000, 700)]) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = misura;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      navigatorKey: globalKey,
      theme: MyTheme.lightTheme,
      home: Scaffold(body: figlio)));
  await gira(t);
}

void main() {
  setUpAll(preparaFinto);

  test('le schede: quella aperta si vede sempre, le altre nel menu', () {
    final tutte = [
      for (var i = 0; i < 6; i++)
        TabInfo(key: '$i', label: '$i', page: const SizedBox())
    ];
    String viste(int aperta, int quante) =>
        inVista(tutte, aperta, quante).map((t) => t.key).join();
    expect(viste(0, 9), '012345');
    expect(viste(1, 3), '012');
    expect(viste(4, 3), '014');
    expect(viste(5, 1), '5');
  });

  test('una misura salvata uguale alla posizione non vale', () {
    // le scriveva la 1.5.8 per un computer aperto subito a schermo intero
    LastWindowPosition? letta(double largo) =>
        LastWindowPosition.loadFromString(
            LastWindowPosition(largo, 180, 320, 180, false, true).toString());
    expect((letta(320)!.width, letta(320)!.height), (null, null));
    expect((letta(320)!.offsetWidth, letta(320)!.isFullscreen), (320, true));
    expect((letta(900)!.width, letta(900)!.height), (900, 180));
  });

  test('una scritta ci sta se non si taglia e non si spezza nessuna parola',
      () {
    // nel carattere delle prove ogni lettera è larga quanto è alta
    const s = TextStyle(fontSize: 10);
    expect(ciSta('aaa bbb', s, 30, 2), isTrue);
    expect(ciSta('aaa bbb', s, 30, 1), isFalse);
    expect(ciSta('aaaaa', s, 30, 2), isFalse);
  });

  // va lasciata per prima: finita una prova, Flutter dimentica chi ascoltava i
  // tasti, e il contorno si vede solo dopo averne premuto uno
  testWidgets("il contorno ce l'ha solo quello che si è scelto", (t) async {
    var fuori = false, dentro = false;
    await _monta(
        t,
        Tocco(
            vai: () {},
            figlio: (_, __, fuoco) {
              fuori = fuoco;
              return Tocco(
                  vai: () {},
                  figlio: (_, __, fuoco) {
                    dentro = fuoco;
                    return const Text('Scheda');
                  });
            }));
    Future<void> tab() async {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await gira(t, 2);
    }

    await tab();
    expect((fuori, dentro), (true, false));
    await tab();
    expect((fuori, dentro), (false, true));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // nella finestra più stretta quello che non è partito sta nel menu «+1»
  for (final larga in [1100.0, 760.0]) {
    testWidgets('due collegamenti aperti nello stesso istante, larga $larga',
        (t) async {
      await apriCollegata(t, Finestra.sessione, Size(larga, 720));
      await collegato(t, '905771320');
      await immagine(t, '905771320');
      int partiti(String id) => finto.chiamate
          .where((c) => c.$1 == 'sessionStart' && c.$2['id'] == id)
          .length;
      finto.chiamate.clear();
      unawaited(altraScheda(t, '311902458', kWindowEventNewRemoteDesktop));
      unawaited(altraScheda(t, '774120993', kWindowEventNewRemoteDesktop));
      await gira(t);
      expect(t.takeException(), isNull);
      expect(partiti('774120993'), 1);
      // l'altro parte quando si apre la sua scheda, e nessuno viene richiuso
      final altre = find.widgetWithText(Pulsante, '+1');
      expect(altre, larga < 1000 ? findsOneWidget : findsNothing);
      if (larga < 1000) {
        await t.tap(altre, kind: PointerDeviceKind.mouse);
        await gira(t);
      }
      await t.tap(find.text('MacBook-Laura'), kind: PointerDeviceKind.mouse);
      await gira(t);
      expect(partiti('311902458'), 1);
      expect(finto.chiamate.where((c) => c.$1 == 'sessionClose'), isEmpty);
      expect(t.takeException(), isNull);
      await chiudiCollegata(t);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('una scheda con il nome scelto', (t) async {
    finto.fissi['mainGetPeerOptionSync'] =
        (Map a) => a['key'] == 'alias' ? 'Cassa' : '';
    addTearDown(() => finto.fissi.remove('mainGetPeerOptionSync'));
    await apriCollegata(t, Finestra.file, const Size(1100, 720));
    expect(find.text('Cassa'), findsWidgets);
    expect(find.text('Ufficio-Reception'), findsNothing);
    expect(t.takeException(), isNull);
    await chiudiCollegata(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('un messaggio per una scheda che non si vede', (t) async {
    await apriCollegata(t, Finestra.sessione, const Size(440, 520));
    await collegato(t, '905771320');
    await immagine(t, '905771320');
    for (final id in ['311902458', '774120993']) {
      await altraScheda(t, id, kWindowEventNewRemoteDesktop);
      await gira(t);
    }
    final altre = find.widgetWithText(Pulsante, '+2');
    conta() => find.descendant(of: altre, matching: find.byType(Conta));
    expect(altre, findsOneWidget);
    expect(conta(), findsNothing);
    UnreadChatCountState.find('905771320').value = 3;
    await gira(t, 2);
    expect(t.widget<Conta>(conta()).testo, '3');
    // com'è protetto si legge anche nel menu; uno non è ancora collegato
    await t.tap(altre, kind: PointerDeviceKind.mouse);
    await gira(t);
    expect([
      for (final nome in ['Ufficio-Reception', 'MacBook-Laura'])
        t
            .widget<Icona>(find
                .descendant(
                    of: find.ancestor(
                        of: find.text(nome), matching: find.byType(Tocco)),
                    matching: find.byType(Icona))
                .first)
            .nome
    ], [
      'scudo',
      'pc'
    ]);
    expect(t.takeException(), isNull);
    await chiudiCollegata(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets("l'impronta si copia, e lo dice", (t) async {
    await apriCollegata(t, Finestra.sessione, const Size(1000, 700));
    await collegato(t, '905771320');
    await immagine(t, '905771320');
    await t.tap(find.byType(Scudo), kind: PointerDeviceKind.mouse);
    await gira(t);
    await t.tap(find.text('Copia'), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(find.text('Impronta copiata'), findsOneWidget);
    zitto();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await gira(t);
    // e dal tasto destro sulla scheda
    await t.tap(find.byType(Scudo),
        kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await gira(t);
    await t.tap(find.text("Copia l'impronta"), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(find.text('Impronta copiata'), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // un altro pulsante, o lo stesso che cambia nome
  for (final altro in [true, false]) {
    testWidgets(
        'un doppio clic non preme quello comparso al suo posto, altro $altro',
        (t) async {
      final premuti = <String>[], cambiato = false.obs;
      Widget uno(String nome, double x) => Positioned(
          left: x,
          top: 0,
          child: Pulsante(nome, key: altro ? ValueKey(nome) : null, vai: () {
            premuti.add(nome);
            cambiato.value = true;
          }));
      await _monta(
          t,
          Obx(() => Stack(children: [
                uno(cambiato.value ? 'Scollega' : 'Accetta', 0),
                uno('Altro', 200)
              ])),
          const Size(400, 100));
      final punto = t.getCenter(find.text('Accetta'));
      await t.tapAt(punto);
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Scollega'), findsOneWidget);
      await t.tapAt(punto);
      expect(premuti, ['Accetta']);
      // da un'altra parte si può andare in fretta quanto si vuole
      await t.tap(find.text('Altro'));
      expect(premuti, ['Accetta', 'Altro']);
      // chi l'ha visto lo preme, e se è lo stesso anche più volte di fila
      await t.pump(const Duration(milliseconds: 600));
      await t.tapAt(punto);
      await t.tapAt(punto);
      expect(premuti, ['Accetta', 'Altro', 'Scollega', 'Scollega']);
    });
  }

  testWidgets('si scrive cliccando ovunque nel riquadro', (t) async {
    final cerca = TextEditingController();
    final campi = [Campo('Password', segreto: true), Campo('Nota', righe: 3)];
    addTearDown(() {
      cerca.dispose();
      for (final c in campi) {
        c.testo.dispose();
        c.fuoco.dispose();
      }
    });
    await _monta(
        t,
        Column(children: [
          CampoCerca(cerca, dire: 'Cerca', esempio: 'Cerca'),
          Cifra('8', dire: 'Quante', scrivi: (_) async {}),
          for (final c in campi) CampoTesto(c)
        ]),
        const Size(400, 400));
    await cliccaIRiquadri(t, 4);
  });

  // di fila conta solo il primo; con calma se ne perde uno ogni volta che cambia
  for (final (ogni, valsi) in [(250, 1), (350, 2)]) {
    testWidgets('quattro clic ogni $ogni ms su un pulsante che cambia',
        (t) async {
      final n = 0.obs;
      await _monta(t, Obx(() => Pulsante('Passo $n', vai: () => n.value++)),
          const Size(400, 100));
      final punto = t.getCenter(find.byType(Pulsante));
      for (var i = 0; i < 4; i++) {
        await t.tapAt(punto);
        await t.pump(Duration(milliseconds: ogni));
      }
      expect(n.value, valsi);
      // e chi si ferma a guardare lo preme
      await t.pump(const Duration(milliseconds: 600));
      await t.tapAt(punto);
      expect(n.value, valsi + 1);
    });
  }

  testWidgets('quello che si preme di fila non perde clic', (t) async {
    final n = 0.obs;
    await _monta(t, Obx(() {
      final adesso = '$n';
      return Tocco(
          diFila: true,
          vai: () => n.value++,
          figlio: (_, __, ___) => Text(adesso));
    }), const Size(200, 100));
    for (var i = 0; i < 5; i++) {
      await t.tapAt(t.getCenter(find.byType(Tocco)));
      await t.pump(const Duration(milliseconds: 80));
    }
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('un doppio clic sulla «x» toglie una riga sola', (t) async {
    final righe = ['uno', 'due', 'tre'].obs;
    await _monta(
        t,
        Obx(() => Column(children: [
              for (final r in righe)
                PulsanteIcona('x', dire: 'Togli $r', vai: () => righe.remove(r))
            ])),
        const Size(400, 200));
    final punto = t.getCenter(find.byType(PulsanteIcona).first);
    await t.tapAt(punto);
    await t.pump(const Duration(milliseconds: 200));
    await t.tapAt(punto);
    await t.pump();
    expect(righe, ['due', 'tre']);
    await t.pump(const Duration(milliseconds: 600));
    await t.tapAt(punto);
    expect(righe, ['tre']);
  });

  testWidgets('in una finestrella il pulsante a sinistra resta lì', (t) async {
    const lunga = 'Mit der E-Mail-Adresse ein neues Konto anlegen';
    final pronto = true.obs;
    for (final (scritta, larga, aCapo) in [
      ('Crea un account', 440.0, false),
      (lunga, 1000.0, false),
      (lunga, 440.0, true)
    ]) {
      await _monta(
          t,
          Finestrella(
              titolo: const Text('Entra'),
              corpo: const SizedBox(width: Finestrella.larga, height: 40),
              sinistra: (
                scritta,
                () {}
              ),
              azioni: [
                Pulsante('Annulla', vai: () {}),
                Obx(() => Pulsante('Accedi', vai: pronto.value ? () {} : null))
              ]),
          Size(larga, 520));
      await gira(t, 6);
      final titolo = t.getRect(find.text('Entra'));
      final altro = t.getRect(find.text(scritta));
      final primo = t.getRect(find.widgetWithText(Pulsante, 'Annulla'));
      final ultimo = t.getRect(find.widgetWithText(Pulsante, 'Accedi'));
      expect(altro.left, moreOrLessEquals(titolo.left, epsilon: 1));
      // da una parte e dall'altra c'è lo stesso bordo
      expect(ultimo.right, moreOrLessEquals(larga - titolo.left, epsilon: 1));
      expect(primo.center.dy, ultimo.center.dy);
      expect(altro.bottom < primo.top, aCapo);
    }
  });

  testWidgets('chiudendo una scheda si resta su quella aperta', (t) async {
    final schede = DesktopTabController(tabType: DesktopTabType.remoteScreen);
    for (var i = 0; i < 4; i++) {
      schede.add(TabInfo(key: '$i', label: '$i', page: const SizedBox()));
    }
    String aperta() => schede.state.value.selectedTabInfo.key;
    await _monta(
        t,
        PageView(
            controller: schede.state.value.pageController,
            children: [for (var i = 0; i < 4; i++) const SizedBox()]));
    schede.jumpTo(2);
    schede.remove(0);
    expect(aperta(), '2');
    schede.remove(2);
    expect(aperta(), '2');
    schede.remove(1);
    expect(aperta(), '1');
    await gira(t);
  });

  testWidgets('se le parole non ci stanno, la scelta diventa una tendina',
      (t) async {
    int? scelta;
    Widget fila(double largo) => Center(
        child: SizedBox(
            width: largo,
            child: Segmenti(const [(1, 'Adatta'), (2, 'Reale'), (3, 'Mia')],
                dire: 'Dimensione', scelto: 1, vai: (v) => scelta = v)));
    await _monta(t, fila(400));
    expect(find.byType(Tendina<int>), findsNothing);
    await t.tap(find.text('Reale'), kind: PointerDeviceKind.mouse);
    expect(scelta, 2);
    await _monta(t, fila(110));
    expect(find.byType(Tendina<int>), findsOneWidget);
    await t.tap(find.text('Adatta'), kind: PointerDeviceKind.mouse);
    await gira(t);
    await t.tap(find.text('Mia'), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(scelta, 3);
  });

  testWidgets('un menu con più gruppi ha più voci scelte', (t) async {
    String? premuta;
    await _monta(
        t,
        Builder(
            builder: (context) => Pulsante('Vista',
                vai: () => apriMenu(
                    context,
                    rettangolo(context),
                    () => [
                          for (final g in ['Come', 'Ordina']) ...[
                            Voce(g),
                            for (var i = 0; i < 3; i++)
                              Voce('$g $i',
                                  scelta: i == 1, vai: () => premuta = '$g $i')
                          ]
                        ]))));
    await t.tap(find.text('Vista'), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(t.takeException(), isNull);
    await t.tap(find.text('Ordina 2'), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(premuta, 'Ordina 2');
  });

  testWidgets('le impostazioni: ricerca, blocco, pagina chiesta da fuori',
      (t) async {
    finto.fissi['mainIsInstalled'] = true;
    var premuta = 0;
    await _monta(
        t,
        Impostazioni(
            () => [
                  _Pagina('Generali', SettingsTabKey.general,
                      [const Imp('Qualità'), const Imp('Lingua')]),
                  _Pagina('Accesso', SettingsTabKey.safety,
                      [Imp('Apri', vai: () => premuta++)],
                      protetta: true)
                ],
            prima: SettingsTabKey.general));
    expect(find.text('Lingua'), findsOneWidget);
    expect(find.byType(Striscia), findsNothing);
    // senza accenti né maiuscole, in tutte le pagine
    cercaImpostazione.text = 'QUALITA';
    await gira(t);
    expect(find.text('Qualità'), findsOneWidget);
    expect(find.text('Lingua'), findsNothing);
    expect(find.byType(Striscia), findsNothing);
    cercaImpostazione.text = 'xyz';
    await gira(t);
    expect(find.text('Nessuna impostazione trovata'), findsOneWidget);
    paginaChiesta.value = SettingsTabKey.safety;
    await gira(t);
    expect(cercaImpostazione.text, isEmpty);
    // bloccata: un clic chiede di sbloccare, non fa la cosa
    expect(find.byType(Striscia), findsOneWidget);
    await t.tap(find.text('Apri'), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(premuta, 0);
    finto.fissi.remove('mainIsInstalled');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('il cinese su Windows ha un carattere solo', (t) async {
    for (final (lingua, suo) in [('zh-cn', isWindows), ('it', false)]) {
      finto.opzioni['lang'] = lingua;
      // come quando si cambia lingua: le finestre si disegnano da capo
      await t.pumpWidget(RefreshWrapper(
          key: ValueKey(lingua), builder: (_) => const SizedBox()));
      for (final stile in [inter(14), bricolage(14)]) {
        expect(
            stile.fontFamilyFallback?.contains('Microsoft YaHei UI') ?? false,
            suo,
            reason: '$lingua ${stile.fontFamily}');
      }
    }
    finto.opzioni.remove('lang');
  });

  testWidgets("quello che c'è già in un campo è scelto, e si riscrive",
      (t) async {
    await _monta(t, const SizedBox.expand());
    for (final (righe, scelto) in [(1, 'Ufficio'), (3, '')]) {
      modulo(
          titolo: 'Cambia nome',
          campi: [Campo('Nome', valore: 'Ufficio', righe: righe)],
          pulsante: 'Salva',
          fai: (_) async => null);
      await gira(t);
      // quella di prima se ne sta ancora andando
      final c =
          t.widget<EditableText>(find.byType(EditableText).last).controller;
      expect(c.selection.textInside(c.text), scelto, reason: '$righe');
      // senza niente di scelto si continua da in fondo
      expect(c.selection.extentOffset, 7);
      gFFI.dialogManager.dismissAll();
      await gira(t);
    }
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('il fumetto non si prende i clic di quello che copre', (t) async {
    var premuti = 0;
    await _monta(
        t,
        Column(children: [
          const SizedBox(height: 40),
          Tocco(
              vai: () {},
              aiuto: 'Un fumetto largo quanto il pulsante sotto',
              figlio: (_, __, ___) => const SizedBox(width: 34, height: 34)),
          Tocco(
              vai: () => premuti++,
              figlio: (_, __, ___) => const SizedBox(width: 300, height: 34))
        ]));
    final aiuto = find.textContaining('Un fumetto');
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(find.byType(Tocco).first));
    await t.pump(const Duration(milliseconds: 500));
    expect(aiuto, findsNothing);
    await t.pump(const Duration(milliseconds: 200));
    await gira(t);
    expect(t.getRect(aiuto).overlaps(t.getRect(find.byType(Tocco).last)), true);
    // giù, passando sul fumetto
    await mouse.moveTo(t.getCenter(aiuto));
    await mouse.down(t.getCenter(aiuto));
    await mouse.up();
    await gira(t);
    expect(premuti, 1);
    expect(aiuto, findsNothing);
    await mouse.removePointer();
  });

  testWidgets('col dito un fumetto si apre tenendo premuto', (t) async {
    var premuti = 0;
    await _monta(
        t,
        Center(
            child: Tocco(
                vai: () => premuti++,
                aiuto: 'Un fumetto',
                figlio: (_, __, ___) =>
                    const SizedBox(width: 34, height: 34))));
    final dito = await t.startGesture(t.getCenter(find.byType(Tocco)));
    await t.pump(const Duration(milliseconds: 600));
    await gira(t);
    expect(find.text('Un fumetto'), findsOneWidget);
    await dito.up();
    await gira(t);
    // era per leggere, non per premere; e poi se ne va
    expect(premuti, 0);
    await t.pump(const Duration(seconds: 3));
    await gira(t);
    expect(find.text('Un fumetto'), findsNothing);
    await t.tap(find.byType(Tocco));
    expect(premuti, 1);
  });

  testWidgets('la misura di una finestra a schermo intero non si salva',
      (t) async {
    var intero = true;
    final salvate = <String>[];
    finto.fissi['setLocalFlutterOption'] = (Map a) {
      salvate.add('${a['k']}');
      return Future<void>.value();
    };
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'),
        (c) async => switch (c.method) {
              'isFullScreen' => intero,
              'getBounds' => {
                  'x': 0.0,
                  'y': 0.0,
                  'width': 1920.0,
                  'height': 1080.0
                },
              _ => false
            });
    await saveWindowPosition(WindowType.Main, flush: true);
    expect(salvate, isMacOS ? isEmpty : isNotEmpty);
    intero = false;
    await saveWindowPosition(WindowType.Main, flush: true);
    expect(salvate, isNotEmpty);
  });

  testWidgets('i lati di «Ingrandisci» sono uguali a ogni scala di Windows',
      (t) async {
    addTearDown(t.view.reset);
    final foto = GlobalKey();
    for (final scala in [1.0, 1.25, 1.5, 1.75, 2.0, 2.5]) {
      t.view.devicePixelRatio = scala;
      t.view.physicalSize = const Size(400, 200) * scala;
      await t.pumpWidget(MaterialApp(
          theme: MyTheme.lightTheme,
          home: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                  key: foto,
                  child: ColoredBox(
                      color: Colors.white, child: Comandi(chiudi: () {}))))));
      final i = (await t.runAsync(() =>
          (foto.currentContext!.findRenderObject() as RenderRepaintBoundary)
              .toImage(pixelRatio: scala)))!;
      final punti = (await t.runAsync(i.toByteData))!;
      // dal centro del pulsante di mezzo verso un lato: quanti pixel scuri
      int lato(int dx, int dy) {
        var n = 0, x = (69 * scala).round(), y = (26 * scala).round();
        for (var k = 0; k < 9 * scala; k++) {
          x += dx;
          y += dy;
          if (punti.getUint8((y * i.width + x) * 4) < 200) n++;
        }
        return n;
      }

      expect([
        lato(-1, 0),
        lato(1, 0),
        lato(0, -1),
        lato(0, 1)
      ], List.filled(4, scala.floor()), reason: 'a $scala');
    }
  });

  testWidgets('la prima volta si apre in mezzo allo schermo', (t) async {
    // su Linux subito dopo averla cambiata si legge ancora la misura di prima
    final posti = <Object?>[];
    final canali = t.binding.defaultBinaryMessenger;
    canali.setMockMethodCallHandler(const MethodChannel('window_manager'),
        (c) async {
      if (c.method == 'getBounds') {
        return {'x': 0.0, 'y': 0.0, 'width': 800.0, 'height': 600.0};
      }
      if (c.method == 'setBounds' && c.arguments['x'] != null) {
        posti.add((c.arguments['x'], c.arguments['y']));
      }
      return null;
    });
    const schermo = {
      'id': 1,
      'name': '',
      'size': {'width': 1600.0, 'height': 1000.0}
    };
    canali.setMockMethodCallHandler(
        const MethodChannel('screen_retriever'),
        (c) async => switch (c.method) {
              'getPrimaryDisplay' => schermo,
              'getAllDisplays' => {
                  'displays': [
                    {
                      ...schermo,
                      'visiblePosition': {'x': 0.0, 'y': 0.0}
                    }
                  ]
                },
              _ => {'x': 10.0, 'y': 10.0}
            });
    await primaMisura();
    expect(posti, [(300.0, 160.0)]);
  });

  testWidgets('di due fumetti uno dentro l\'altro parla quello più interno',
      (t) async {
    // la striscia di chi riceve è alta 72: sotto e sopra non ci stanno
    await _monta(
        t,
        Center(
            child: Aiuto(
                'Fuori',
                SizedBox(
                    width: 200,
                    height: 50,
                    child: Row(children: [
                      const Spacer(),
                      Tocco(
                          vai: () {},
                          aiuto: 'Dentro',
                          figlio: (_, __, ___) =>
                              const SizedBox(width: 34, height: 34))
                    ])))),
        const Size(440, 72));
    Future<void> su(Offset dove, String? atteso) async {
      await _mouse!.moveTo(dove);
      await t.pump(const Duration(milliseconds: 700));
      await gira(t);
      for (final x in ['Fuori', 'Dentro']) {
        expect(find.text(x), x == atteso ? findsOneWidget : findsNothing,
            reason: '$atteso');
      }
      if (atteso == null) return;
      final r = t.getRect(find.text(atteso));
      expect(
          r.top >= 0 && r.bottom <= 72 && r.left >= 0 && r.right <= 440, isTrue,
          reason: '$r');
    }

    _mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await _mouse!.addPointer(location: Offset.zero);
    final fuori = t.getRect(find.byType(Aiuto).first);
    await su(t.getCenter(find.byType(Tocco)), 'Dentro');
    await su(fuori.centerLeft + const Offset(20, 0), 'Fuori');
    await su(t.getCenter(find.byType(Tocco)), 'Dentro');
    await su(Offset.zero, null);
    await _mouse!.removePointer();
  });

  // i conti li rifà flutter_test_config.dart: con due OverlayPortal qui dentro
  // la finestra restava senza parole
  testWidgets('due fumetti nello stesso pulsante, con un lettore di schermo',
      (t) async {
    await _monta(
        t,
        Center(
            child: Tocco(
                vai: () {},
                figlio: (_, __, ___) =>
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Aiuto('Ufficio, 482 913 207', Text('Ufficio')),
                      PulsanteIcona('x', dire: 'Scollega, Ufficio', vai: () {})
                    ]))));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    for (final (dove, parole) in [
      (find.byType(PulsanteIcona), 'Scollega, Ufficio'),
      (find.text('Ufficio'), 'Ufficio, 482 913 207')
    ]) {
      await mouse.moveTo(t.getCenter(dove));
      await t.pump(const Duration(milliseconds: 700));
      await gira(t);
      expect(find.text(parole), findsOneWidget);
    }
    await mouse.removePointer();
  });

  testWidgets('dove la linea non è uniforme le frecce non si fermano',
      (t) async {
    final voce = t.ensureSemantics();
    var v = 1000.0;
    late StateSetter rifai;
    await _monta(t, StatefulBuilder(builder: (_, su) {
      rifai = su;
      return SizedBox(
          width: 356,
          child: Cursore(
              nome: 'Dimensione',
              dire: 'Dimensione',
              valore: v,
              da: 5,
              a: 1000,
              terzo: 100,
              scritto: (x) => '${x.round()}%',
              vai: (x) => su(() => v = x)));
    }));
    SemanticsNode nodo() => t.getSemantics(find.byType(Slider));
    for (final (fai, fondo) in [
      (SemanticsAction.decrease, 5.0),
      (SemanticsAction.increase, 1000.0)
    ]) {
      var cento = false;
      while (v != fondo) {
        final prima = v;
        nodo().owner!.performAction(nodo().id, fai);
        await t.pump();
        expect((v - prima).sign, (fondo - prima).sign, reason: 'da $prima');
        expect(nodo().getSemanticsData().value, '${v.round()}%');
        cento |= v == 100;
      }
      expect(cento, isTrue);
    }
    // con − e + il valore può stare fra due tacche: si sente quello scritto
    for (final x in [101.0, 103.0, 150.0, 203.0, 999.0]) {
      rifai(() => v = x);
      await t.pump();
      expect(nodo().getSemanticsData().value, '${x.round()}%');
    }
    voce.dispose();
  });

  testWidgets('i comandi stanno anche in poco posto', (t) async {
    for (final l in [230.0, 320.0, 700.0]) {
      await _monta(
          t,
          Center(
              child: SizedBox(
                  width: l,
                  child: Column(children: [
                    Cursore(
                        nome: 'Immagini al secondo',
                        dire: 'Immagini al secondo',
                        valore: 30,
                        da: 5,
                        a: 120,
                        scritto: (v) => '${v.round()} al secondo',
                        vai: (_) {}),
                    Casella('Ricorda questa scelta per i prossimi file', true,
                        vai: (_) {}),
                    Tendina(const [(1, 'Un nome davvero molto lungo per qui')],
                        dire: 'Audio', scelto: 1, vai: (_) {}),
                    Carte(const [
                      (1, 'Tutto', 'Può fare tutto, anche cambiare.'),
                      (2, 'Solo guardare', 'Vede lo schermo e basta.')
                    ], dire: 'Cosa', scelta: 1, vai: (_) {}),
                    const Barretta(.4, dire: 'Avanzamento')
                  ]))));
      expect(t.takeException(), isNull);
      // il nome lungo nella tendina si può tagliare, il resto no
      expect(tagliate(t).where((x) => !x.startsWith('Un nome')), isEmpty,
          reason: 'largo $l');
    }
    expect(larghezza('a', inter(14)), greaterThan(0));
  });
}
