import 'dart:convert';
import 'dart:typed_data' show Int32List;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderFittedBox;
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/common/widgets/overlay.dart';
import 'package:flutter_hbb/common/widgets/toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/barra_sessione.dart';
import 'package:flutter_hbb/desktop/casa/chat.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/widgets/kb_layout_type_chooser.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart'
    hide isLinux, isMacOS, isWindows;

import 'collegata.dart';
import 'finto.dart';

// CondividOS: la barra dei comandi di un collegamento e i suoi menu.

const reception = '905771320';

/// Le opzioni accese nel collegamento aperto con [apriBarra]; quello che ha
/// chiesto alla finestra principale; le sue altre scelte.
final accese = <String>{};
final alCapo = <(String, dynamic)>[];
final scelte = <String, String>{};

/// Un collegamento aperto e già con l'immagine. Al contrario del finto di
/// sempre, qui le opzioni restano come le si lascia.
Future<void> apriBarra(WidgetTester t,
    {Size misura = const Size(1200, 760),
    Finestra quale = Finestra.sessione,
    String id = reception,
    String sistema = 'Windows',
    int schermi = 2,
    String versione = '1.4.5',
    bool diretto = true,
    bool installato = true,
    Map<String, bool> permessi = const {},
    Map<String, dynamic> altro = const {},
    Map<String, dynamic> finti = const {},
    bool chiaro = false,
    bool daDestra = false}) async {
  finto.opzioni.clear();
  finto.fissi.clear();
  finto.fissi.addAll(fissi());
  alCapo.clear();
  accese
    ..clear()
    ..addAll({'show-remote-cursor', kOptionEnableFileCopyPaste});
  scelte
    ..clear()
    ..[kOptionCodecPreference] = 'auto';
  desktopType = quale == Finestra.telecamera
      ? DesktopType.viewCamera
      : DesktopType.remote;
  addTearDown(() => desktopType = null);
  draggablePositions.load();
  // la pagina aspetta tre secondi veri da quando si è oscurato lo schermo,
  // anche se è stato nella prova prima
  togglePrivacyModeTime = DateTime(2000);
  await apriCollegata(t, quale, misura,
      id: id, chiaro: chiaro, daDestra: daDestra);
  final canali = t.binding.defaultBinaryMessenger;
  // Windows misura finestre e schermi in punti veri
  final punti = isWindows ? 2 : 1;
  for (final n in [0, 1]) {
    canali.setMockMethodCallHandler(
        MethodChannel(n == 0
            ? 'mixin.one/flutter_multi_window'
            : 'mixin.one/flutter_multi_window_channel'), (c) async {
      alCapo.add((c.method, c.arguments));
      return c.method == 'getFrame'
          ? {
              'x': 100.0 * punti,
              'y': 100.0 * punti,
              'width': misura.width * punti,
              'height': misura.height * punti
            }
          : (c.method.startsWith('is') ? false : null);
    });
  }
  final area = [0.0, 0.0, 3008.0 * punti, 1692.0 * punti];
  canali.setMockMethodCallHandler(const MethodChannel('flutter/windowsize'),
      (c) async {
    final suo = {'frame': area, 'visibleFrame': area, 'scaleFactor': 2.0};
    return c.method == 'getWindowInfo'
        ? {'frame': area, 'screen': suo, 'scaleFactor': 2.0}
        : null;
  });
  Future<void> tieni(String nome, Object v) {
    scelte[nome] = '$v';
    return Future<void>.value();
  }

  Map<String, dynamic> ricorda<T>(String nome, T? v) => {
        'sessionGet$nome': (_) => Future<T?>.value(v),
        'sessionSet$nome': (Map a) {
          v = a['value'];
          return Future<void>.value();
        }
      };

  finto.fissi.addAll({
    ...ricorda<String>('ViewStyle', kRemoteViewStyleAdaptive),
    ...ricorda<String>('ScrollStyle', kRemoteScrollStyleAuto),
    ...ricorda<String>('ImageQuality', kRemoteImageQualityBalanced),
    ...ricorda<String>('KeyboardMode', kKeyMapMode),
    ...ricorda<int>('EdgeScrollEdgeThickness', 100),
    ...ricorda<int>('TrackpadSpeed', 100),
    'sessionGetCustomImageQuality': (_) => Future<Int32List?>.value(
        Int32List.fromList([int.parse(scelte['nitidezza'] ?? '80')])),
    'sessionSetCustomImageQuality': (Map a) => tieni('nitidezza', a['value']),
    'sessionSetCustomFps': (Map a) => tieni('custom-fps', a['fps']),
    'sessionPeerOption': (Map a) => tieni(a['name'], a['value']),
    'sessionGetOption': (Map a) => Future<String?>.value(scelte[a['arg']]),
    'sessionSetFlutterOption': (Map a) => tieni(a['k'], a['v']),
    'sessionGetFlutterOption': (Map a) => Future<String?>.value(scelte[a['k']]),
    'sessionToggleOption': (Map a) {
      final k = a['value'];
      accese.remove(k) || accese.add(k);
      return Future<void>.value();
    },
    'sessionGetToggleOption': (Map a) =>
        Future<bool?>.value(accese.contains(a['arg'])),
    'sessionGetToggleOptionSync': (Map a) => accese.contains(a['arg']),
    'sessionGetReverseMouseWheelSync': (_) => scelte['rotellina'],
    'sessionSetReverseMouseWheel': (Map a) => tieni('rotellina', a['value']),
    'sessionGetDisplaysAsIndividualWindows': (_) => scelte['separate'] ?? '',
    'sessionSetDisplaysAsIndividualWindows': (Map a) =>
        tieni('separate', a['value']),
    'sessionGetCommonSync': 'true',
    'mainGetUserDefaultOption': (Map a) =>
        a['key'] == kKeyShowMonitorsToolbar ? 'Y' : '',
    'mainHasFileClipboard': true,
    'mainHandleRelayId': (Map a) => Future<String>.value(a['id']),
    'versionToNumber': (Map a) => numero(a['v']),
    'isSupportMultiUiSession': (Map a) =>
        numero(a['version']) >= numero('1.2.4'),
    'mainGetMainDisplay': '{"w": 1680, "h": 1050}',
    ...finti
  });
  await collegato(t, id,
      sistema: sistema,
      schermi: schermi,
      versione: versione,
      diretto: diretto,
      installato: installato,
      permessi: permessi,
      altro: altro);
  await immagine(t, id);
  await gira(t);
}

/// Come get_version_number in hbb_common.
int numero(String versione) {
  final n = versione.split('.').map((v) => int.tryParse(v) ?? 0);
  return n.fold(0, (a, b) => a * 1000 + b) + n.last * 9;
}

/// Tocca [testo], scritto o detto (l'ultimo, se c'è più volte: quello del menu),
/// e dice cosa ha chiesto al nucleo: la funzione e i suoi valori.
Future<List<String>> tocca(WidgetTester t, Object testo) async {
  finto.chiamate.clear();
  final f = testo is Finder
      ? testo
      : find.byWidgetPredicate(
          (w) => w is Text && w.data == testo || w is Tocco && w.dire == testo);
  await t.ensureVisible(f.last);
  await t.pump();
  await t.tap(f.last);
  await gira(t);
  return chieste();
}

List<String> chieste() => [
      for (final (f, a) in finto.chiamate)
        if (!RegExp('^translate|Get|^get|^is|Is|Has|Host|^host|^version|'
                    'Alternative|RelayId|Supported|SetSize|Texture|'
                    // il fuoco che torna sull'immagine
                    'EnterOrLeave|CurSessionId')
                .hasMatch(f) &&
            // il puntatore di là segue quello di qui
            a['msg']?.contains('"type":"","x"') != true)
          [
            f,
            for (final e in a.entries)
              if (!const ['sessionId', 'id', 'isDesktop', 'hint']
                  .contains(e.key))
                '${e.value}'
          ].join(' ')
    ];

/// Le righe del menu aperto, dall'alto: solo quello che c'è scritto.
List<String> righe(WidgetTester t) => [
      for (final e in find
          .descendant(
              of: find.byType(CustomSingleChildLayout).last,
              matching: find.byType(Text))
          .evaluate())
        (e.widget as Text).data!
    ];

Tocco _tocco(WidgetTester t, String testo) => t.widget<Tocco>(find
    .ancestor(of: find.text(testo).last, matching: find.byType(Tocco))
    .first);
bool? acceso(WidgetTester t, String testo) => _tocco(t, testo).acceso;
bool? scelto(WidgetTester t, String testo) => _tocco(t, testo).scelto;
bool fermo(WidgetTester t, String testo) => _tocco(t, testo).vai == null;

Finder chiamato(String nome) =>
    find.byWidgetPredicate((w) => w is Tocco && w.dire == nome,
        description: 'pulsante «$nome»');

/// Quello che c'è nella barra, nell'ordine in cui si vede.
List<String> barra(WidgetTester t) {
  final tutti = find
      .descendant(of: find.byType(BarraSessione), matching: find.byType(Tocco))
      .evaluate()
      .map((e) {
    final w = e.widget as Tocco;
    final testi = find
        .descendant(of: find.byWidget(w), matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data!)
        .where((s) => s.isNotEmpty);
    return (
      t.getRect(find.byWidget(w)).left,
      w.dire ?? testi.join(' '),
    );
  }).toList()
    ..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final v in tutti) v.$2];
}

/// Mette il fuoco su quello che si preme, come arrivandoci con Tab.
void fuoco(WidgetTester t, Finder tocco) => Focus.of(t.element(find
        .descendant(
            of: find.descendant(
                of: tocco, matching: find.byType(FocusableActionDetector)),
            matching: find.byType(GestureDetector))
        .first))
    .requestFocus();

Future<void> esc(WidgetTester t) async {
  await t.sendKeyEvent(LogicalKeyboardKey.escape);
  await gira(t);
}

/// Passa per i menu [via], dal pulsante in barra in giù.
Future<void> apri(WidgetTester t, List<String> via) async {
  for (final v in via) {
    await tocca(t, v);
  }
}

/// Quanto tempo passa prima che un menu mostri quello che c'è davvero.
Future<void> assesta(WidgetTester t) => gira(t, 10);

void main() {
  setUpAll(() async {
    // un clic che non arriva dove deve è un errore, non un avviso
    WidgetController.hitTestWarningShouldBeFatal = true;
    await preparaFinto();
  });
  tearDown(() => Finto.parole = false);

  // FINGI=windows (o linux) prova la barra come si vede lì
  final qui = TargetPlatformVariant.only(isWindows
      ? TargetPlatform.windows
      : (isLinux ? TargetPlatform.linux : TargetPlatform.macOS));

  void prova(String nome, Future<void> Function(WidgetTester) corpo) =>
      testWidgets(nome, (t) async {
        await corpo(t);
        await chiudiCollegata(t);
      }, variant: qui);

  prova('larga: tutto in barra, nell\'ordine del disegno', (t) async {
    await apriBarra(t);
    expect(barra(t), [
      'Sposta la barra',
      'Usa',
      'Guarda',
      'Schermo 1',
      'Schermo 2',
      'Tutti',
      'Azioni',
      'Schermo',
      'Tastiera',
      'Chat',
      'Registra',
      'Tieni aperta la barra',
      'Schermo intero',
      'Nascondi la barra',
      'Scollega'
    ]);
  });

  for (final lunghe in [false, true]) {
    prova(
        'da 1600 a 300 pixel tutto resta a portata di mano'
        '${lunghe ? ', con parole lunghe il doppio' : ''}', (t) async {
      Finto.parole = lunghe;
      await apriBarra(t, misura: const Size(1600, 760));
      const p = Finto.traduci;
      final altro = p('More');
      final viste = <String>{};
      for (final registra in [false, true]) {
        if (registra) {
          manda(reception, 'record_status', {'start': 'true'});
          UnreadChatCountState.find(reception).value = 128;
          ffiDi(reception).chatModel.voiceCallStatus.value =
              VoiceCallStatus.connected;
          await gira(t);
        }
        for (var l = 1600; l >= 300; l -= 20) {
          t.view.physicalSize = Size(l * 2, 1520);
          await gira(t, 3);
          expect(t.takeException(), isNull, reason: '$l');
          final tutta = t.renderObject<RenderFittedBox>(find
              .descendant(
                  of: find.byType(BarraSessione),
                  matching: find.byType(FittedBox))
              .first);
          expect(tutta.size.width, lessThanOrEqualTo(l), reason: '$l');
          if (l >= (lunghe ? 440 : 360)) {
            expect(tutta.child!.size.width, tutta.size.width,
                reason: 'a $l si è dovuta rimpicciolire');
          }
          final c = barra(t);
          expect(
              c,
              containsAll([
                p('Actions'),
                p('Screen'),
                p('Fullscreen'),
                p('Hide Toolbar'),
                p('Disconnect'),
                if (registra) p('Stop recording')
              ]),
              reason: '$l');
          // quello che non c'è è in «Altro»: si guarda una volta per tipo
          if (!viste.add(c.join('|'))) continue;
          if (!c.any((v) => v.startsWith(altro))) continue;
          await t.tap(find
              .descendant(
                  of: find.byType(BarraSessione),
                  matching: find.byWidgetPredicate((w) =>
                      w is Tocco && w.dire?.startsWith(altro) == true ||
                      w is Text && w.data == altro))
              .first);
          await gira(t);
          final m = [...c, ...righe(t)];
          expect(
              m,
              containsAll([
                p('Use'),
                p('Watch'),
                p('Keyboard'),
                p('Pin Toolbar'),
                p('#{1} monitor'),
                if (!registra) p('Record')
              ]),
              reason: '$l');
          expect(m.any((v) => v.startsWith(p('Chat'))), isTrue, reason: '$l');
          expect(t.takeException(), isNull, reason: 'menu a $l');
          await esc(t);
        }
      }
      expect(viste.length, greaterThan(10));
    });
  }

  // Cosa c'è nei menu verso un computer Windows di oggi, con tutti i permessi.
  const azioni = [
    'Apri',
    'Scambia file',
    'Telecamera',
    'Terminale',
    'Tunnel',
    'Invia',
    'Ctrl + Alt + Canc',
    'Password di sistema',
    'Testo copiato',
    'Altro computer',
    'Blocca lo schermo',
    'Blocca mouse e tastiera',
    'Riavvia',
    'Inverti i ruoli',
    'Questo collegamento',
    'Foto dello schermo',
    'Scrivi una nota',
    "Ricarica l'immagine"
  ];
  const schermo = [
    'Dimensione',
    'Adatta',
    'Reale',
    'Scelgo io',
    'Qualità',
    'Nitida',
    'Equilibrata',
    'Veloce',
    'Scelgo io',
    'Audio',
    'Copia e incolla',
    'Copia e incolla di file',
    'Mostra il suo puntatore',
    'Oscura il suo schermo',
    "Blocca l'altro computer alla fine",
    'Avanzate',
    'codec, risoluzione'
  ];
  const oscurare = ['Come oscurare', 'Modo 1'];
  const aggiunti = ['Schermi aggiunti', 'Per i computer senza monitor.', '0'];
  const segui = ['Segui il suo puntatore', 'Segui la finestra attiva'];
  const avanzate = [
    'Avanzate',
    'Codec',
    'Automatico',
    'Risoluzione',
    'Quella del computer',
    ...oscurare,
    ...aggiunti,
    "Ingrandisci il puntatore con l'immagine",
    ...segui,
    'Una finestra per ogni suo schermo',
    'Mostra i dati del collegamento'
  ];
  const lettere = [
    'I tasti arrivano come',
    'Stesso tasto',
    'Stessa lettera',
    'Se arriva un segno diverso, prova Stessa lettera.'
  ];
  const mioPuntatore = [
    'Mostra il mio puntatore',
    'Chi è lì vede dove indichi. Mouse e tastiera restano i suoi.'
  ];
  const giochi = [
    'Mouse per giochi e 3D',
    'Il puntatore resta chiuso nella finestra.'
  ];
  const mouse = ['Inverti la rotellina', 'Scambia i tasti del mouse'];
  final tastiera = [
    ...lettere,
    if (isMacOS) 'Scambia Ctrl e Cmd',
    ...mouse,
    ...mioPuntatore,
    ...giochi,
    'Velocità del trackpad',
    '100%',
    'Se i tasti non arrivano bene'
  ];
  const semplice = [
    'Modo semplice',
    'Per versioni vecchie, o se qualche tasto non arriva.'
  ];
  const nonArrivano = [
    'Se i tasti non arrivano bene',
    'Leggi i tasti',
    'Dal sistema',
    ...semplice
  ];
  final menu = <List<String>, List<String>>{
    ['Azioni']: azioni,
    ['Schermo']: schermo,
    ['Schermo', 'Avanzate']: avanzate,
    ['Tastiera']: tastiera,
    ['Tastiera', 'Se i tasti non arrivano bene']: nonArrivano
  };

  // Per ogni caso: cosa manca, cosa c'è in più, cosa si vede ma sta fermo.
  final casi = <(
    String,
    Future<void> Function(WidgetTester),
    List<String> senza,
    List<String> inPiu,
    List<String> ferme
  )>[
    ('Windows', apriBarra, const [], const [], const []),
    (
      'Windows, app non installata',
      (t) => apriBarra(t, installato: false),
      const ['Ctrl + Alt + Canc', ...aggiunti],
      const ['Permessi di amministratore'],
      const []
    ),
    (
      'Mac',
      // da Windows e da Linux la prima volta si chiede che tastiera si ha
      (t) => apriBarra(t,
          sistema: 'Mac OS', finti: {'getLocalKbLayoutType': 'Not ISO'}),
      [
        'Ctrl + Alt + Canc',
        'Blocca mouse e tastiera',
        ...oscurare,
        ...aggiunti,
        if (isMacOS) 'Scambia Ctrl e Cmd'
      ],
      [
        if (!isMacOS) ...['Scambia Ctrl e Cmd', 'La mia tastiera', 'Americana']
      ],
      const []
    ),
    (
      'Linux',
      (t) => apriBarra(t, sistema: 'Linux'),
      const ['Blocca mouse e tastiera', ...oscurare, ...aggiunti, ...giochi],
      const [],
      const []
    ),
    (
      'Linux con Wayland',
      (t) => apriBarra(t, sistema: 'Linux', altro: {
            'is_wayland': true
          }, finti: {
            // ha già scelto di far passare la tastiera
            'mainGetPeerOptionSync': (Map a) =>
                a['key'] == kPeerOptionAllowWaylandKeyboard ? 'Y' : ''
          }),
      const [
        'Blocca mouse e tastiera',
        'Mostra il suo puntatore',
        ...segui,
        ...oscurare,
        ...aggiunti,
        ...lettere,
        ...giochi,
        ...semplice
      ],
      const ['Chiedi di nuovo prima di scrivere'],
      const []
    ),
    (
      'telefono Android',
      (t) => apriBarra(t, sistema: 'Android'),
      const [
        'Ctrl + Alt + Canc',
        'Testo copiato',
        'Blocca mouse e tastiera',
        'Altro computer',
        'Riavvia',
        'Inverti i ruoli',
        'Mostra il suo puntatore',
        "Blocca l'altro computer alla fine",
        ...oscurare,
        ...aggiunti,
        "Ingrandisci il puntatore con l'immagine",
        ...segui,
        ...mioPuntatore
      ],
      const [
        'Telefono',
        'Indietro',
        'Home',
        'App aperte',
        'Volume +',
        'Volume -',
        'Alimentazione',
        "Mostra i suoi tasti sull'immagine"
      ],
      const []
    ),
    (
      'versione 1.1.9',
      (t) => apriBarra(t, versione: '1.1.9'),
      [
        'Inverti i ruoli',
        if (!isWindows) 'Copia e incolla di file',
        ...segui,
        'Una finestra per ogni suo schermo',
        ...giochi
      ],
      const [],
      const ['Usa', 'Guarda']
    ),
    (
      'solo guardare',
      (t) async {
        await apriBarra(t);
        await tocca(t, 'Guarda');
      },
      const [
        'Invia',
        'Ctrl + Alt + Canc',
        'Password di sistema',
        'Testo copiato',
        'Blocca lo schermo',
        ...giochi
      ],
      const [],
      [
        'Copia e incolla',
        'Copia e incolla di file',
        'Mostra il suo puntatore',
        'Oscura il suo schermo',
        "Blocca l'altro computer alla fine",
        'Modo 1',
        'Stesso tasto',
        'Stessa lettera',
        if (isMacOS) 'Scambia Ctrl e Cmd',
        ...mouse,
        'Dal sistema',
        ...semplice
      ]
    ),
    (
      'senza permesso per la tastiera',
      (t) => apriBarra(t, permessi: {'keyboard': false}),
      [
        'Invia',
        'Ctrl + Alt + Canc',
        'Password di sistema',
        'Testo copiato',
        'Blocca lo schermo',
        'Blocca mouse e tastiera',
        'Inverti i ruoli',
        'Copia e incolla',
        'Copia e incolla di file',
        'Oscura il suo schermo',
        "Blocca l'altro computer alla fine",
        'codec, risoluzione',
        'Risoluzione',
        'Quella del computer',
        ...oscurare,
        ...tastiera
      ],
      const ['codec'],
      const []
    ),
    (
      'senza gli altri permessi',
      (t) => apriBarra(t, permessi: {
            for (final p in [
              'clipboard',
              'audio',
              'file',
              'restart',
              'recording',
              'block_input',
              'privacy_mode'
            ])
              p: false
          }),
      const [
        'Blocca mouse e tastiera',
        'Riavvia',
        'Audio',
        'Copia e incolla',
        'Copia e incolla di file',
        'Oscura il suo schermo',
        ...oscurare
      ],
      const [],
      const []
    )
  ];
  for (final (nome, prepara, senza, inPiu, ferme) in casi) {
    prova('$nome: nei menu c\'è solo quello che lì vale', (t) async {
      await prepara(t);
      final altre = <String>[], fermi = <String>{};
      void guarda(List<String> testi) => fermi.addAll([
            for (final v in testi)
              if (find
                      .ancestor(of: find.text(v), matching: find.byType(Tocco))
                      .evaluate()
                  case final l
                  when l.isNotEmpty && (l.first.widget as Tocco).vai == null)
                v
          ]);
      guarda(['Usa', 'Guarda']);
      expect(barra(t), containsAll(const ['Azioni', 'Schermo', 'Chat']));
      final tasti = !senza.contains('Velocità del trackpad');
      for (final v in ['Usa', 'Guarda', 'Tastiera']) {
        expect(barra(t).contains(v), tasti, reason: v);
      }
      expect(
          find.descendant(
              of: find.byType(BarraSessione),
              matching: find.text('Solo guardare')),
          nome.contains('tastiera') ? findsOneWidget : findsNothing);
      expect(barra(t).contains('Registra'), !senza.contains('Audio'));
      for (final MapEntry(key: via, value: voci) in menu.entries) {
        if (via.first == 'Tastiera' && !tasti) continue;
        await apri(t, via);
        final viste = righe(t);
        expect(
            viste.where(voci.contains), voci.where((v) => !senza.contains(v)),
            reason: '$via');
        altre.addAll(viste.where((v) => !voci.contains(v)));
        guarda(viste);
        await esc(t);
      }
      expect(altre, inPiu);
      expect(fermi, ferme.toSet());
    });
  }

  prova('Azioni: ogni voce chiede la cosa giusta, e lo dice', (t) async {
    var copiato = '';
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
      return c.method == 'Clipboard.getData' ? {'text': copiato} : null;
    });
    await apriBarra(t);
    final avvisi = ffiDi(reception).dialogManager;
    Future<List<String>> azione(Object voce) async {
      await tocca(t, 'Azioni');
      final chiesto = await tocca(t, voce);
      expect(find.byType(CustomSingleChildLayout), findsNothing);
      return chiesto;
    }

    for (final (voce, chiesto, detto) in [
      ('Ctrl + Alt + Canc', 'sessionCtrlAltDel', 'Inviato a Ufficio-Reception'),
      (
        'Blocca lo schermo',
        'sessionLockScreen',
        'Schermo bloccato su Ufficio-Reception'
      ),
      ("Ricarica l'immagine", 'sessionRefresh 0', 'Immagine ricaricata'),
      ('Foto dello schermo', 'sessionTakeScreenshot 0', ''),
    ]) {
      expect(await azione(voce), [chiesto]);
      expect(find.text(detto), detto.isEmpty ? findsNothing : findsOneWidget);
      await t.pump(const Duration(seconds: 4));
    }

    // una foto alla volta: per mezzo minuto non se ne fanno altre
    await tocca(t, 'Azioni');
    expect(fermo(t, 'Foto dello schermo'), isTrue);
    await esc(t);
    await t.pump(const Duration(seconds: 30));
    await tocca(t, 'Azioni');
    expect(fermo(t, 'Foto dello schermo'), isFalse);
    await esc(t);

    expect(await azione('Testo copiato'), isEmpty);
    expect(find.text('Non hai ancora copiato niente'), findsOneWidget);
    copiato = 'Via Roma 12';
    expect(await azione('Testo copiato'), ['sessionInputString Via Roma 12']);

    // il blocco vale quando di là rispondono
    expect(await azione('Blocca mouse e tastiera'),
        ['sessionToggleOption block-input']);
    expect(find.text('Chi è lì non può usare mouse e tastiera'), findsNothing);
    manda(reception, 'update_block_input_state', {'input_state': 'on'});
    await gira(t);
    expect(
        find.text('Chi è lì non può usare mouse e tastiera'), findsOneWidget);
    expect(await azione('Sblocca mouse e tastiera'),
        ['sessionToggleOption unblock-input']);

    // queste prima chiedono, in una finestrella
    for (final voce in [
      'Password di sistema',
      chiamato('Cambia la password di sistema'),
      'Riavvia',
      'Inverti i ruoli'
    ]) {
      expect(await azione(voce), isEmpty);
      expect(avvisi.aperto, isTrue, reason: '$voce');
      avvisi.dismissAll();
      await gira(t);
    }
    scelte['os-password'] = 'k7m2xq';
    expect(
        await azione('Password di sistema'), ['sessionInputOsPassword k7m2xq']);
    expect(find.text('Password inviata'), findsOneWidget);

    // chi non è entrato con il suo account, prima entra
    finto.opzioni['access_token'] = 'x';
    await azione('Scrivi una nota');
    expect(avvisi.aperto, isTrue);
    avvisi.dismissAll();
    await gira(t);

    for (final (voce, tipo) in [
      ('Scambia file', 'isFileTransfer'),
      ('Telecamera', 'isViewCamera'),
      ('Terminale', 'isTerminal'),
      ('Tunnel', 'isTcpTunneling')
    ]) {
      alCapo.clear();
      await azione(voce);
      final (metodo, dati) = alCapo.singleWhere((c) => c.$1 == 'connect');
      expect((metodo, dati['arguments']['id'], dati['arguments'][tipo]),
          ('connect', reception, true));
    }
    await t.pump(const Duration(seconds: 5));
  });

  prova('i tasti di un telefono', (t) async {
    await apriBarra(t, sistema: 'Android');
    String mouse(String tipo, String tasto) =>
        'sessionSendMouse {"type":"$tipo","buttons":"$tasto"}';
    String tasto(int n, bool giu) =>
        'sessionHandleFlutterKeyEvent flutter_key $n 0 $giu';
    for (final (voce, chiesto, resta) in [
      ('Indietro', [mouse('down', 'back'), mouse('up', 'back')], false),
      ('Home', [mouse('down', 'wheel'), mouse('up', 'wheel')], false),
      ('App aperte', [mouse('down', 'wheel')], false),
      ('Alimentazione', [tasto(102, true), tasto(102, false)], false),
      // il volume si tocca più volte di fila
      ('Volume +', [tasto(128, true), tasto(128, false)], true),
      ('Volume -', [tasto(129, true), tasto(129, false)], true)
    ]) {
      if (find.text(voce).evaluate().isEmpty) await tocca(t, 'Azioni');
      expect(await tocca(t, voce), chiesto);
      expect(find.text(voce), resta ? findsOneWidget : findsNothing);
      await gira(t, 10);
    }
    final sopra = ffiDi(reception).dialogManager.mobileActionsOverlayVisible;
    final prima = sopra.value;
    await tocca(t, "Mostra i suoi tasti sull'immagine");
    expect(sopra.value, !prima);
    expect(acceso(t, "Mostra i suoi tasti sull'immagine"), !prima);
    await esc(t);
  });

  prova('guardando non si copia niente, e si vede', (t) async {
    await apriBarra(t);
    await tocca(t, 'Schermo');
    const voci = ['Copia e incolla', 'Copia e incolla di file'];
    expect([for (final v in voci) acceso(t, v)], [true, true]);
    await esc(t);
    await tocca(t, 'Guarda');
    await tocca(t, 'Schermo');
    expect([for (final v in voci) acceso(t, v)], [false, false]);
  });

  prova('i menu: ogni scelta arriva di là e si vede subito', (t) async {
    await apriBarra(t);
    String opzione(String nome) => 'sessionToggleOption $nome';
    for (final (via, voci) in [
      (
        ['Schermo'],
        [
          ('Reale', ['sessionSetViewStyle original']),
          ('Adatta', ['sessionSetViewStyle adaptive']),
          ('Nitida', ['sessionSetImageQuality best']),
          ('Veloce', ['sessionSetImageQuality low']),
          ('Equilibrata', ['sessionSetImageQuality balanced']),
          ('Audio', [opzione('disable-audio')]),
          ('Copia e incolla', [opzione('disable-clipboard')]),
          ('Copia e incolla di file', [opzione('enable-file-copy-paste')]),
          ('Mostra il suo puntatore', [opzione('show-remote-cursor')]),
          (
            'Oscura il suo schermo',
            ['sessionTogglePrivacyMode privacy_mode_impl_mag true']
          ),
          (
            "Blocca l'altro computer alla fine",
            [opzione('lock-after-session-end')]
          )
        ]
      ),
      (
        ['Schermo', 'Avanzate'],
        [
          ("Ingrandisci il puntatore con l'immagine", [opzione('zoom-cursor')]),
          ('Segui la finestra attiva', [opzione('follow-remote-window')]),
          (
            'Una finestra per ogni suo schermo',
            ['sessionSetDisplaysAsIndividualWindows Y']
          ),
          ('Mostra i dati del collegamento', [opzione('show-quality-monitor')])
        ]
      ),
      (
        ['Tastiera'],
        [
          ('Stessa lettera', ['sessionSetKeyboardMode translate']),
          ('Stesso tasto', ['sessionSetKeyboardMode map']),
          if (isMacOS) ('Scambia Ctrl e Cmd', [opzione('allow_swap_key')]),
          ('Inverti la rotellina', ['sessionSetReverseMouseWheel Y']),
          ('Scambia i tasti del mouse', [opzione('swap-left-right-mouse')])
        ]
      ),
      (
        ['Tastiera', 'Se i tasti non arrivano bene'],
        [
          ('Modo semplice', ['sessionSetKeyboardMode legacy'])
        ]
      )
    ]) {
      await apri(t, via);
      for (final (voce, chiesto) in voci) {
        final prima = acceso(t, voce);
        expect(await tocca(t, voce), chiesto, reason: voce);
        // subito, e anche dopo aver riletto com'è davvero
        for (var i = 0; i < 2; i++) {
          if (prima == null) {
            expect(scelto(t, voce), isTrue, reason: voce);
          } else if (i == 0 || voce != 'Oscura il suo schermo') {
            expect(acceso(t, voce), !prima, reason: voce);
          }
          await assesta(t);
        }
      }
      await esc(t);
    }
    await t.pump(const Duration(seconds: 4));
  });

  prova('dimensione e qualità a mano: il cursore vale quando lo si lascia',
      (t) async {
    await apriBarra(t);
    await tocca(t, 'Schermo');
    expect(find.byType(Slider), findsNothing);
    expect(await tocca(t, find.text('Scelgo io').first),
        ['sessionSetViewStyle custom']);
    expect(await tocca(t, 'Scelgo io'), [
      'sessionSetImageQuality custom',
      'sessionSetCustomImageQuality 80',
      'sessionSetCustomFps 30'
    ]);
    Finder cursore(int n) => find.byType(Slider).at(n);
    expect(find.byType(Slider), findsNWidgets(3));

    finto.chiamate.clear();
    final dito = await t.startGesture(t.getCenter(cursore(1)));
    await dito.moveBy(const Offset(30, 0));
    await gira(t, 2);
    expect(chieste(), isEmpty);
    expect(t.widget<Slider>(cursore(1)).value, greaterThan(55));
    await dito.up();
    await gira(t);
    final v = t.widget<Slider>(cursore(1)).value.round();
    expect(chieste(), ['sessionSetCustomImageQuality $v']);
    expect(find.text('$v%'), findsOneWidget);

    expect(await tocca(t, chiamato('Aumenta: Immagini al secondo')),
        ['sessionSetCustomFps 35']);
    expect(await tocca(t, chiamato('Diminuisci: Dimensione')), [
      'sessionSetFlutterOption custom_scale_percent 99',
      'sessionSetViewStyle custom'
    ]);
    // sotto il 100% c'è un terzo della linea, non un decimo
    for (final (posto, quanto) in [(1 / 6, 52), (1 / 3, 100)]) {
      finto.chiamate.clear();
      final linea = t.getRect(cursore(0)).deflate(14);
      await t.tapAt(linea.centerLeft + Offset(linea.width * posto, 0));
      await gira(t);
      final scala = chieste().first.split(' ');
      expect(scala[1], 'custom_scale_percent');
      expect(int.parse(scala[2]), closeTo(quanto, quanto == 100 ? 0 : 2));
    }

    // oltre il 100% solo se lo si chiede; togliendolo si torna a 100
    double massimo() => t.widget<Slider>(cursore(1)).max;
    expect(massimo(), 100);
    await tocca(t, 'Anche oltre il 100%');
    expect(massimo(), 2000);
    await t.tapAt(t.getTopRight(cursore(1)) + const Offset(-30, 15));
    await gira(t);
    expect(t.widget<Slider>(cursore(1)).value, greaterThan(1000));
    expect(await tocca(t, 'Anche oltre il 100%'),
        ['sessionSetCustomImageQuality 100']);
    await assesta(t);
    expect(massimo(), 100);
    await esc(t);
  });

  for (final (nome, diretto, versione, cursori, oltre) in [
    ('sul server di tutti', false, '1.4.5', 1, false),
    ('con la versione 1.2.1', true, '1.2.1', 2, false),
    ('con la versione 1.1.9', true, '1.1.9', 1, false)
  ]) {
    prova('qualità a mano $nome', (t) async {
      await apriBarra(t, diretto: diretto, versione: versione);
      await tocca(t, 'Schermo');
      await tocca(t, 'Scelgo io');
      expect(find.byType(Slider), findsNWidgets(cursori));
      expect(find.text('Anche oltre il 100%'),
          oltre ? findsOneWidget : findsNothing);
      await esc(t);
    });
  }

  prova('avanzate: codec, risoluzione, scorrimento, schermi aggiunti',
      (t) async {
    // più stretta dell'immagine, se no non c'è niente da scorrere
    await apriBarra(t, misura: const Size(600, 600));
    await tocca(t, 'Schermo');
    await tocca(t, 'Reale');
    await assesta(t);
    // con «Reale» la finestra può prendere la misura dell'immagine
    alCapo.clear();
    await tocca(t, 'Adatta la finestra allo schermo');
    expect(alCapo.any((c) => c.$1 == 'setFrame'), isTrue);

    await apri(t, ['Schermo', 'Avanzate']);
    await tocca(t, 'Automatico');
    expect(await tocca(t, 'H265'), [
      'sessionPeerOption codec-preference h265',
      'sessionChangePreferCodec'
    ]);
    expect(find.text('H265'), findsOneWidget);

    await tocca(t, 'Quella del computer');
    expect(
        await tocca(t, '1280 × 720'), ['sessionChangeResolution 0 1280 720']);
    expect(find.text('1280 × 720'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    await gira(t);
    // di là non è cambiata: si vede quella vera
    expect(find.text('Quella del computer'), findsOneWidget);

    await tocca(t, 'Scorre da solo');
    expect(await tocca(t, 'Scorre ai bordi'),
        ['sessionSetScrollStyle scrolledge']);
    expect(find.text('100 pixel'), findsOneWidget);
    expect(await tocca(t, chiamato('Aumenta: Larghezza del bordo')),
        ['sessionSetEdgeScrollEdgeThickness 105']);

    expect(await tocca(t, chiamato('Aggiungi uno schermo')),
        ['sessionToggleVirtualDisplay 1 true']);
    expect(find.text('1'), findsWidgets);
    expect(find.text('Togli tutti'), findsNothing);
    expect(await tocca(t, chiamato('Aggiungi uno schermo')),
        ['sessionToggleVirtualDisplay 2 true']);
    expect(await tocca(t, chiamato('Togli uno schermo')),
        ['sessionToggleVirtualDisplay 2 false']);
    await tocca(t, chiamato('Aggiungi uno schermo'));
    expect(await tocca(t, 'Togli tutti'),
        ['sessionToggleVirtualDisplay -1 false']);
    await esc(t);
    await t.pump(const Duration(seconds: 4));
  });

  prova('uno schermo aggiunto prende qualsiasi misura', (t) async {
    await apriBarra(t, schermi: 1);
    // senza una misura sua: così arriva uno schermo che non esiste davvero
    manda(reception, 'switch_display', {
      'display': '0',
      'x': '0',
      'y': '0',
      'width': '1920',
      'height': '1080',
      'cursor_embedded': '0',
      'original_width': '0',
      'original_height': '0',
      'resolutions': '[{"width": 1920, "height": 1080}]'
    });
    await gira(t);
    await apri(t, ['Schermo', 'Avanzate']);
    expect(find.text('1920 × 1080'), findsOneWidget);
    final cifre = find.descendant(
        of: find.byType(Cifra), matching: find.byType(EditableText));
    await t.enterText(cifre.at(0), '2560');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await gira(t, 2);
    // anche senza Invio: vale quello che c'è scritto
    await t.enterText(cifre.at(1), '1440');
    expect(await tocca(t, chiamato('Applica')),
        ['sessionChangeResolution 0 2560 1440']);
    await t.pump(const Duration(seconds: 4));
    await esc(t);
  });

  prova('colore reale, e più schermi qui: solo quando si può', (t) async {
    await apriBarra(t, finti: {
      'mainGetUseTextureRender': true,
      'mainGetDisplays': jsonEncode([
        for (final x in [0, 1680]) {'x': x, 'y': 0, 'w': 1680, 'h': 1050}
      ])
    });
    const reale = 'Colore reale (4:4:4)', miei = 'Usa tutti i miei schermi';
    await apri(t, ['Schermo', 'Avanzate']);
    expect(find.text(reale), findsNothing);
    expect(await tocca(t, miei),
        ['sessionSetUseAllMyDisplaysForTheRemoteSession Y']);
    await esc(t);
    // con i codec che lo sanno fare
    manda(reception, 'update_quality_status', {'codec_format': 'VP9'});
    await apri(t, ['Schermo', 'Avanzate']);
    await assesta(t);
    expect(await tocca(t, reale),
        ['sessionToggleOption i444', 'sessionChangePreferCodec']);
    expect(acceso(t, reale), isTrue);
    await esc(t);
  });

  prova('la tastiera di qui, chi legge i tasti, il trackpad', (t) async {
    var lettore = 'Input source 1', forma = 'ISO';
    await apriBarra(t, sistema: 'Mac OS', finti: {
      'mainGetInputSource': (_) => lettore,
      'mainSetInputSource': (Map a) {
        lettore = a['value'];
        return Future<void>.value();
      },
      'getLocalKbLayoutType': (_) => forma,
      'setLocalKbLayoutType': (Map a) {
        forma = a['kbLayoutType'];
        return Future<void>.value();
      }
    });
    addTearDown(() => stateGlobal.getInputSource(force: true));
    stateGlobal.getInputSource(force: true);
    KBLayoutType.value = forma;
    await tocca(t, 'Tastiera');
    expect(await tocca(t, chiamato('Aumenta: Velocità del trackpad')),
        ['sessionSetTrackpadSpeed 105']);
    expect(find.text('Stessa lettera'), findsOneWidget);
    await tocca(t, 'Se i tasti non arrivano bene');
    // la forma conta solo verso un Mac, da un altro sistema
    expect(find.text('Europea'), isMacOS ? findsNothing : findsOneWidget);
    if (!isMacOS) {
      await tocca(t, 'Europea');
      expect(await tocca(t, 'Americana'), ['setLocalKbLayoutType Not ISO']);
      expect(find.text('Americana'), findsOneWidget);
    }
    await tocca(t, 'Dal sistema');
    expect(await tocca(t, 'Dalla finestra'),
        contains('mainSetInputSource Input source 2'));
    expect(find.text('Dalla finestra'), findsOneWidget);
    // letti dalla finestra, i tasti arrivano in un modo solo
    expect(find.text('Modo semplice'), findsNothing);
    await tocca(t, 'Se i tasti non arrivano bene');
    expect(find.text('Stessa lettera'), findsNothing);
    await esc(t);
  });

  prova('con il mouse chiuso nella finestra la barra non c\'è', (t) async {
    await apriBarra(t,
        finti: {'mainSetCursorPosition': true, 'mainClipCursor': true});
    await tocca(t, 'Tastiera');
    expect(acceso(t, 'Mouse per giochi e 3D'), isFalse);
    final chiuso = ffiDi(reception).inputModel.relativeMouseMode;
    chiuso.value = true;
    await gira(t);
    expect(find.byType(CustomSingleChildLayout), findsNothing);
    expect(find.byType(BarraSessione), findsNothing);
    // come uscirne si legge sempre: se non c'è posto, dove stanno le schede
    final come = find.textContaining('per liberare il mouse');
    final scheda = find.text('Ufficio-Reception');
    for (final (larga, schede) in [(1000.0, true), (440.0, false)]) {
      t.view.physicalSize = Size(larga, 520) * t.view.devicePixelRatio;
      await gira(t);
      expect(come, findsOneWidget);
      expect(scheda, schede ? findsOneWidget : findsNothing);
      expect(t.getRect(come).right, lessThanOrEqualTo(larga));
    }
    chiuso.value = false;
    await gira(t);
    expect(come, findsNothing);
    expect(scheda, findsOneWidget);
    expect(find.text('Azioni'), findsOneWidget);
  });

  // i comandi andrebbero al computer di prima
  for (final (nome, schermi, voce) in [
    ('Azioni', 1, 'Blocca lo schermo'),
    ('Schermo 1', 2, 'Schermo 2')
  ]) {
    prova('il menu «$nome» si chiude se davanti arriva un\'altra scheda',
        (t) async {
      await apriBarra(t, schermi: schermi);
      // gli schermi in un elenco, e non uno accanto all'altro
      finto.fissi['mainGetUserDefaultOption'] = '';
      await tocca(t, 'Azioni');
      await esc(t);
      await tocca(t, find.text(nome));
      expect(find.text(voce), findsOneWidget);
      await altraScheda(t, '774120993', kWindowEventNewRemoteDesktop);
      await gira(t);
      expect(find.text(voce), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  prova('chi non vuole il pulsante per registrare non lo vede mai', (t) async {
    await apriBarra(t);
    finto.opzioni[kOptionHideRecordingButton] = 'Y';
    manda(reception, 'record_status', {'start': 'true'});
    await gira(t);
    expect(find.text('Registra'), findsNothing);
    expect(find.text('Ferma'), findsNothing);
  });

  prova('nascosta dal menu della sua scheda, e ritrovata lì', (t) async {
    await apriBarra(t);
    Future<List<String>> scheda(String voce) async {
      await t.tap(find.text('Ufficio-Reception'), buttons: kSecondaryButton);
      await gira(t);
      return tocca(t, voce);
    }

    expect(await scheda('Nascondi la barra'),
        ['sessionToggleOption hide-toolbar']);
    expect(find.text('Azioni'), findsNothing);
    expect(
        await scheda('Mostra la barra'), ['sessionToggleOption hide-toolbar']);
    expect(find.text('Azioni'), findsOneWidget);
  });

  prova('le scorciatoie, se ci sono, si vedono accanto alla voce', (t) async {
    await apriBarra(t);
    finto.opzioni[kShortcutLocalConfigKey] = jsonEncode({
      'enabled': true,
      'bindings': [
        for (final (azione, tasto) in [
          (kShortcutActionInsertLock, 'l'),
          (kShortcutActionToggleMute, 'm'),
          (kShortcutActionToggleReverseMouseWheel, 'r'),
          (kShortcutActionToggleShowMyCursor, 'p')
        ])
          {
            'action': azione,
            'mods': ['primary', 'alt'],
            'key': tasto
          }
      ]
    });
    final ctrl = isMacOS ? '⌥ ⌘ ' : 'Ctrl + Alt + ';
    await tocca(t, 'Azioni');
    expect(find.text('${ctrl}L'), findsOneWidget);
    await esc(t);
    await tocca(t, 'Schermo');
    expect(find.text('${ctrl}M'), findsOneWidget);
    await esc(t);
    await tocca(t, 'Tastiera');
    expect(find.text('${ctrl}R'), findsOneWidget);
    expect(find.text('${ctrl}P'), findsOneWidget);
    await esc(t);
  });

  prova('oscurare lo schermo: nel modo scelto, dallo Schermo 1', (t) async {
    await apriBarra(t);
    const secondo = 'privacy_mode_impl_virtual_display';
    await apri(t, ['Schermo', 'Avanzate', 'Modo 1']);
    expect(await tocca(t, 'Modo 2'), isEmpty);
    await tocca(t, 'Avanzate');
    expect(await tocca(t, 'Oscura il suo schermo'),
        ['sessionTogglePrivacyMode $secondo true']);
    // di là rispondono: ora resta un modo solo per vederlo, quello schermo
    accese.add('privacy-mode');
    scelte['privacy-mode-impl-key'] = secondo;
    manda(reception, 'update_privacy_mode');
    await t.pump(const Duration(seconds: 4));
    await gira(t);
    expect(acceso(t, 'Oscura il suo schermo'), isTrue);
    expect(barra(t), isNot(contains('Tutti')));
    expect(await tocca(t, 'Oscura il suo schermo'),
        ['sessionTogglePrivacyMode $secondo false']);
    accese.remove('privacy-mode');
    manda(reception, 'update_privacy_mode');
    await t.pump(const Duration(seconds: 4));
    await gira(t);
    expect(acceso(t, 'Oscura il suo schermo'), isFalse);
    await esc(t);

    await tocca(t, chiamato('Schermo 2'));
    await tocca(t, 'Schermo');
    expect(await tocca(t, 'Oscura il suo schermo'), isEmpty);
    // lo spiega una finestrella: il menu si toglie di mezzo
    expect(ffiDi(reception).dialogManager.aperto, isTrue);
    expect(find.byType(CustomSingleChildLayout), findsNothing);
  });

  prova('usare o guardare, e indicare con il proprio puntatore', (t) async {
    await apriBarra(t);
    expect((scelto(t, 'Usa'), scelto(t, 'Guarda')), (true, false));
    expect(await tocca(t, 'Guarda'), ['sessionToggleOption view-only']);
    expect((scelto(t, 'Usa'), scelto(t, 'Guarda')), (false, true));
    await tocca(t, 'Usa');
    await tocca(t, 'Tastiera');
    expect(await tocca(t, 'Mostra il mio puntatore'), [
      'sessionToggleOption show-my-cursor',
      'sessionToggleOption view-only'
    ]);
    expect(acceso(t, 'Mostra il mio puntatore'), isTrue);
    expect(scelto(t, 'Guarda'), isTrue);
    await esc(t);
  });

  prova('più schermi: uno, tutti, il prossimo, una finestra per ognuno',
      (t) async {
    await apriBarra(t, schermi: 3);
    expect(await tocca(t, chiamato('Schermo 2')), ['sessionSwitchDisplay [1]']);
    expect(t.widget<Tocco>(chiamato('Schermo 2')).scelto, isTrue);
    expect(await tocca(t, 'Tutti'), ['sessionSwitchDisplay [0, 1, 2]']);
    // una foto è di uno schermo solo
    await tocca(t, 'Azioni');
    expect(await tocca(t, 'Foto dello schermo'), isEmpty);
    expect(
        find.text('Scegli un solo schermo per fare la foto'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));

    scelte['separate'] = 'Y';
    alCapo.clear();
    expect(await tocca(t, chiamato('Schermo 3')), isEmpty);
    final (metodo, dati) =
        alCapo.singleWhere((c) => c.$1 == 'open_monitor_session');
    expect(jsonDecode(dati['arguments'])['display'], 2, reason: metodo);
    scelte.remove('separate');

    // se si è scelto di non tenerli in barra, c'è l'elenco
    finto.fissi['mainGetUserDefaultOption'] = '';
    await tocca(t, chiamato('Schermo 1'));
    expect(find.text('Tutti'), findsNothing);
    await tocca(t, find.text('Schermo 1'));
    expect(await tocca(t, 'Schermo 3'), ['sessionSwitchDisplay [2]']);

    // e il pulsante che passa al prossimo, anche a barra chiusa
    finto.opzioni['allow-monitor-switch-main-toolbar'] = 'Y';
    finto.opzioni['allow-monitor-switch-min-toolbar'] = 'Y';
    await tocca(t, 'Schermo');
    await esc(t);
    expect(await tocca(t, '3/3'), ['sessionSwitchDisplay [0]']);
    await tocca(t, chiamato('Nascondi la barra'));
    expect(barra(t), ['Mostra i comandi', 'Cambia schermo (1/3)']);
    expect(await tocca(t, '1/3'), ['sessionSwitchDisplay [1]']);
  });

  prova('un solo schermo: niente da scegliere', (t) async {
    await apriBarra(t, schermi: 1);
    expect(barra(t), isNot(contains('Schermo 1')));
    await apri(t, ['Schermo', 'Avanzate']);
    expect(find.text('Una finestra per ogni suo schermo'), findsNothing);
    expect(find.text('Segui il suo puntatore'), findsNothing);
    await esc(t);
  });

  prova('si chiude da sola dopo 5 secondi, se non è fissata', (t) async {
    await apriBarra(t);
    final aperta = find.text('Azioni');
    // il puntatore è altrove: resta
    await t.pump(const Duration(seconds: 6));
    expect(aperta, findsOneWidget);

    final topo = await t.createGesture(kind: PointerDeviceKind.mouse);
    await topo.addPointer(location: const Offset(600, 500));
    addTearDown(topo.removePointer);
    await gira(t, 2);
    await t.pump(const Duration(milliseconds: 4500));
    expect(aperta, findsOneWidget);
    finto.chiamate.clear();
    await t.pump(const Duration(seconds: 1));
    await gira(t);
    expect(aperta, findsNothing);
    // la prossima volta parte aperta come sempre
    expect(chieste(), isEmpty);

    expect(await tocca(t, 'Mostra i comandi'), isEmpty);
    expect(aperta, findsOneWidget);
    // con un menu aperto resta
    await tocca(t, 'Schermo');
    await t.pump(const Duration(seconds: 6));
    expect(find.text('Audio'), findsOneWidget);
    await esc(t);
    expect(aperta, findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await gira(t);
    expect(aperta, findsNothing);

    await tocca(t, 'Mostra i comandi');
    await tocca(t, chiamato('Tieni aperta la barra'));
    expect(find.text('Ora la barra resta aperta'), findsOneWidget);
    expect(finto.opzioni['remoteMenubarState'], '{"pin":true}');
    await t.pump(const Duration(seconds: 6));
    await gira(t);
    expect(aperta, findsOneWidget);
    await tocca(t, chiamato('La barra resta aperta'));
    await t.pump(const Duration(seconds: 6));
    await gira(t);
    expect(aperta, findsNothing);

    // chiusa a mano: quella è una scelta, e si ricorda
    await tocca(t, 'Mostra i comandi');
    expect(await tocca(t, chiamato('Nascondi la barra')),
        ['sessionToggleOption collapse_toolbar']);
    expect(await tocca(t, 'Mostra i comandi'),
        ['sessionToggleOption collapse_toolbar']);
  });

  prova('registrazione: il tempo, chiusa e aperta, e quando finisce',
      (t) async {
    await apriBarra(t);
    expect(await tocca(t, 'Registra'),
        ['sessionRefresh 0', 'sessionRecordScreen true']);
    manda(reception, 'record_status', {'start': 'true'});
    await gira(t);
    expect(find.text('Registra'), findsNothing);
    expect(find.text('Ferma'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 1100)));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('00:01'), findsOneWidget);
    await tocca(t, chiamato('Nascondi la barra'));
    expect(find.bySemanticsLabel(RegExp('Sto registrando')), findsOneWidget);
    await tocca(t, 'Mostra i comandi');
    expect(await tocca(t, chiamato('Ferma la registrazione')),
        ['sessionRecordScreen false']);
    expect(find.text('Registrazione salvata'), findsOneWidget);
    manda(reception, 'record_status', {'start': 'false'});
    await gira(t);
    expect(find.text('Registra'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
  });

  prova('chat: apre e chiude il pannello, dice quanti messaggi e se si parla',
      (t) async {
    await apriBarra(t);
    final pulsante = find.descendant(
        of: find.byType(BarraSessione), matching: find.text('Chat'));
    await tocca(t, pulsante);
    expect(find.byType(EditableText), findsOneWidget);
    await tocca(t, pulsante);
    expect(find.byType(EditableText), findsNothing);
    UnreadChatCountState.find(reception).value = 2;
    ffiDi(reception).chatModel.voiceCallStatus.value =
        VoiceCallStatus.connected;
    await gira(t);
    for (final letto in ['In chiamata', 'Messaggi da leggere: 2']) {
      expect(
          find.descendant(
              of: find.byType(BarraSessione),
              matching: find.bySemanticsLabel(RegExp(letto))),
          findsOneWidget);
    }
  });

  Rect dove(WidgetTester t) => t.getRect(find
      .descendant(
          of: find.byType(BarraSessione), matching: find.byType(FittedBox))
      .first);
  // senza la cornice della finestra
  Rect area(WidgetTester t) => t.getRect(find.byType(BarraSessione));

  prova('si sposta trascinandola e con le frecce, e lo ricorda', (t) async {
    await apriBarra(t);
    final prima = dove(t), corsa = area(t).width - prima.width;
    expect(prima.center.dx, closeTo(600, 1));
    await t.drag(chiamato('Sposta la barra'), const Offset(-60, 300));
    await gira(t);
    expect(dove(t).left, closeTo(prima.left - 60, 1));
    // di suo resta in alto
    expect(dove(t).top, prima.top);
    final x = double.parse(scelte['remote-menubar-frac']!);
    expect(x, closeTo(.5 - 60 / corsa, .01));
    expect(scelte['remote-menubar-edge'], 'top');
    expect(scelte['remote-menubar-drag-x'], '$x');

    // anche col dito fermo un momento prima di muoversi
    final dito = await t.startGesture(t.getCenter(chiamato('Sposta la barra')));
    await t.pump(const Duration(milliseconds: 700));
    await dito.moveBy(const Offset(40, 0)); // questo fa solo partire il gesto
    await dito.moveBy(const Offset(20, 0));
    await dito.up();
    await gira(t);
    expect(dove(t).left, closeTo(prima.left, 1));

    // non esce dalla finestra
    await t.drag(chiamato('Sposta la barra'), const Offset(-900, 0));
    await gira(t);
    expect(dove(t).left, area(t).left);

    fuoco(t, chiamato('Sposta la barra'));
    await gira(t, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await gira(t, 2);
    expect(dove(t).left, closeTo(area(t).left + corsa * .1, 1));
    expect(scelte['remote-menubar-frac'], startsWith('0.1'));
  });

  prova('anche in basso, per chi l\'ha chiesto: i menu si aprono in su',
      (t) async {
    await apriBarra(t);
    await tocca(t, 'Schermo');
    expect(t.getRect(find.byType(CustomSingleChildLayout)).top, 0);
    expect(t.getTopLeft(find.text('Audio')).dy, greaterThan(dove(t).bottom));
    await esc(t);

    finto.opzioni['allow-multi-edge-toolbar-dock'] = 'Y';
    // la pagina si ridisegna, come tornando dalle impostazioni
    t.element(find.byType(BarraSessione)).markNeedsBuild();
    ffiDi(reception).ffiModel.waitForFirstImage.refresh();
    await gira(t);
    await t.drag(chiamato('Sposta la barra'), const Offset(0, 600));
    await gira(t);
    expect(dove(t).bottom, area(t).bottom);
    expect(scelte['remote-menubar-edge'], 'bottom');
    await tocca(t, 'Schermo');
    expect(t.getBottomLeft(find.text('Avanzate')).dy, lessThan(dove(t).top));
    await esc(t);
    // la chat, che è in fondo, le fa posto
    manda(reception, 'chat_client_mode', {'text': 'Ciao'});
    await gira(t);
    double fondo() => t.getRect(find.byType(Chat)).bottom;
    expect(fondo(), lessThan(dove(t).top));
    await t.drag(chiamato('Sposta la barra'), const Offset(0, -600));
    await gira(t);
    expect(scelte['remote-menubar-edge'], 'top');
    expect(fondo(), greaterThan(area(t).bottom - 30));
  });

  prova('Linux con Wayland: prima di scriverci lo chiede', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async =>
            c.method == 'Clipboard.getData' ? {'text': 'Via Roma 12'} : null);
    await apriBarra(t, sistema: 'Linux', altro: {'is_wayland': true});
    Future<List<String>> scrivi() async {
      await tocca(t, 'Azioni');
      return tocca(t, 'Testo copiato');
    }

    expect(await scrivi(), isEmpty);
    expect(find.text('Scrivere su quel computer?'), findsOneWidget);
    expect(await tocca(t, 'Annulla'), isEmpty);
    expect(find.text('Scrivere su quel computer?'), findsNothing);
    await scrivi();
    expect(await tocca(t, 'Scrivi'), ['sessionInputString Via Roma 12']);
    // detto una volta, per questo collegamento vale
    expect(await scrivi(), ['sessionInputString Via Roma 12']);
  });

  prova('a schermo intero: si entra, si esce e si riduce dalla barra',
      (t) async {
    addTearDown(() => stateGlobal.setFullscreen(false, procWnd: false));
    await apriBarra(t);
    expect(barra(t), isNot(contains('Riduci a icona')));
    await tocca(t, chiamato('Schermo intero'));
    expect(find.text('Per uscire premi di nuovo il pulsante nella barra'),
        findsOneWidget);
    expect(find.text('Ufficio-Reception'), findsNothing);
    // su Mac una finestra a schermo intero non si riduce
    expect(barra(t).contains('Riduci a icona'), !isMacOS);
    if (!isMacOS) {
      alCapo.clear();
      await tocca(t, chiamato('Riduci a icona'));
      expect(alCapo.map((c) => c.$1), contains('minimize'));
    }
    await tocca(t, chiamato('Esci da schermo intero'));
    expect(stateGlobal.fullscreen.value, isFalse);
    expect(find.text('Ufficio-Reception'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
  });

  prova('un avviso toglie di mezzo il menu', (t) async {
    await apriBarra(t);
    await tocca(t, 'Schermo');
    manda(reception, 'msgbox', {
      'type': 'error',
      'title': 'Connection Error',
      'text': 'Reset by the peer',
      'link': '',
      'hasRetry': 'true'
    });
    await gira(t, 10);
    expect(find.text('Audio'), findsNothing);
    expect(ffiDi(reception).dialogManager.aperto, isTrue);
  });

  prova('la fine del collegamento chiude il menu', (t) async {
    await apriBarra(t);
    await tocca(t, 'Azioni');
    expect(find.text('Blocca lo schermo'), findsOneWidget);
    closeConnection(id: reception);
    await gira(t);
    expect(find.text('Blocca lo schermo'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final quale in [Finestra.sessione, Finestra.telecamera]) {
    prova('ricollegandosi la barra resta com\'era (${quale.name})', (t) async {
      await apriBarra(t, quale: quale);
      await t.drag(chiamato('Sposta la barra'), const Offset(-60, 0));
      await gira(t);
      final prima = dove(t), ffi = ffiDi(reception);
      ffi.ffiModel.reconnect(ffi.dialogManager, ffi.sessionId, false);
      await gira(t);
      // risponde, ma per un momento l'immagine non c'è
      await collegato(t, reception, schermi: 2, versione: '1.4.5');
      expect(t.takeException(), isNull);
      await immagine(t, reception);
      expect(t.takeException(), isNull);
      expect(find.byType(BarraSessione), findsOneWidget);
      expect(dove(t), prima);
      await tocca(t, 'Schermo');
      expect(find.text('Equilibrata'), findsOneWidget);
    });
  }

  prova('la pagina c\'è anche se in un\'altra scheda si è appena oscurato',
      (t) async {
    for (final quale in [Finestra.sessione, Finestra.telecamera]) {
      await apriCollegata(t, quale, const Size(1200, 760));
      togglePrivacyModeTime = DateTime.now();
      await collegato(t, reception);
      await immagine(t, reception);
      expect(find.byType(BarraSessione), findsOneWidget);
      await chiudiCollegata(t);
    }
  });

  prova('con la tastiera si arriva a tutto; Invio apre, Esc chiude', (t) async {
    await apriBarra(t);
    final tocchi = find.descendant(
        of: find.byType(BarraSessione), matching: find.byType(Tocco));
    fuoco(t, chiamato('Sposta la barra'));
    final passati = <Tocco>[];
    for (var i = 0; i < barra(t).length; i++) {
      await gira(t, 1);
      passati.add(FocusManager.instance.primaryFocus!.context!
          .findAncestorWidgetOfExactType<Tocco>()!);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    expect(passati, t.widgetList<Tocco>(tocchi));

    fuoco(t, find.ancestor(of: find.text('Schermo'), matching: tocchi));
    await gira(t, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await gira(t);
    expect(find.text('Audio'), findsOneWidget);
    await esc(t);
    expect(find.text('Audio'), findsNothing);
  });

  prova('la telecamera: la stessa barra, con quello che vale lì', (t) async {
    await apriBarra(t, quale: Finestra.telecamera);
    expect(barra(t), [
      'Sposta la barra',
      'Telecamera 1',
      'Telecamera 2',
      'Tutte',
      'Azioni',
      'Schermo',
      'Chat',
      'Registra',
      'Tieni aperta la barra',
      'Schermo intero',
      'Nascondi la barra',
      'Scollega'
    ]);
    finto.opzioni['allow-monitor-switch-main-toolbar'] = 'Y';
    await tocca(t, 'Azioni');
    expect(barra(t), contains('Telecamera (1/2)'));
    expect(righe(t),
        ['Questo collegamento', 'Foto dello schermo', "Ricarica l'immagine"]);
    await esc(t);
    await tocca(t, 'Schermo');
    expect(righe(t), [...schermo.take(9), 'Avanzate', 'codec']);
    await tocca(t, 'Avanzate');
    expect(righe(t), [
      'Avanzate',
      'Codec',
      'Automatico',
      'Una finestra per ogni telecamera',
      'Mostra i dati del collegamento'
    ]);
    await esc(t);
    expect(
        await tocca(t, chiamato('Telecamera 2')), ['sessionSwitchDisplay [1]']);
    expect(await tocca(t, 'Registra'), contains('sessionRecordScreen true'));
  });

  prova('Scollega chiude; con la nota di fine collegamento prima la chiede',
      (t) async {
    await apriBarra(t);
    finto.opzioni['allow-ask-for-note'] = 'Y';
    finto.fissi['sessionGetAuditServerSync'] = 'https://esempio.it';
    finto.fissi['sessionGetAuditGuid'] = 'x';
    finto.fissi['willSessionCloseCloseSession'] = true;
    await tocca(t, 'Scollega');
    expect(ffiDi(reception).dialogManager.aperto, isTrue);
    await tocca(t, 'Annulla');
    expect(find.text('Azioni'), findsOneWidget);
    finto.opzioni.clear();
    alCapo.clear();
    await tocca(t, 'Scollega');
    expect(find.text('Azioni'), findsNothing);
  });

  for (final (nome, chiaro, daDestra, lunghe) in [
    ('chiaro', true, false, false),
    ('da destra a sinistra', false, true, false),
    ('con parole lunghe il doppio', false, false, true)
  ]) {
    prova('$nome: a ogni larghezza i menu si leggono interi', (t) async {
      Finto.parole = lunghe;
      Future<String?> Function(Object?) sempre(String v) =>
          (_) => Future<String?>.value(v);
      // tutto quello che può comparire, con tutti i cursori
      await apriBarra(t, chiaro: chiaro, daDestra: daDestra, finti: {
        'sessionGetViewStyle': sempre(kRemoteViewStyleCustom),
        'sessionGetScrollStyle': sempre(kRemoteScrollStyleEdge),
        'sessionGetImageQuality': sempre(kRemoteImageQualityCustom)
      });
      const p = Finto.traduci;
      for (final (l, a) in [(1200, 760), (760, 600), (440, 520), (320, 480)]) {
        t.view.physicalSize = Size(l * 2, a * 2);
        await gira(t);
        for (final via in [
          ['Actions'],
          ['Screen'],
          ['Screen', 'Advanced'],
          ['Keyboard'],
          ['Keyboard', 'If the keys come out wrong'],
          if (barra(t).contains(p('More'))) ['More']
        ]) {
          if (!barra(t).contains(p(via.first))) via.insert(0, 'More');
          await apri(t, [for (final v in via) p(v)]);
          expect(t.takeException(), isNull, reason: '$l $via');
          final r = t.getRect(find
              .descendant(
                  of: find.byType(CustomSingleChildLayout).last,
                  matching: find.byType(Text))
              .first);
          expect(r.left >= 0 && r.right <= l, isTrue, reason: '$l $via');
          await esc(t);
        }
      }
    });
  }
}
