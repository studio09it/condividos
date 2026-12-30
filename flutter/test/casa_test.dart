import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/hbbs/hbbs.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/casa.dart';
import 'package:flutter_hbb/desktop/casa/computer.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/menu.dart';
import 'package:flutter_hbb/desktop/casa/primo_avvio.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/models/ab_model.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/peer_tab_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'finto.dart';

// CondividOS: la finestra principale per computer. Stringendola non deve
// sparire niente: nella versione di prima le icone finivano fuori.

void azzera({bool dentro = true}) {
  // se no con un permesso in meno ci sarebbe quello (avvio_test.dart)
  primoAvvio.value = false;
  finto
    ..fissi.clear()
    ..fissi.addAll(fissi())
    ..opzioni.clear()
    ..chiamate.clear();
  Finto.parole = false;
  peerCardUiType.value = PeerUiType.grid;
  gFFI.userModel
    ..userName.value = dentro ? 'laura' : ''
    ..piano.value = 'free'
    ..secondiUsati.value = 11 * 60;
  stateGlobal.svcStatus.value = SvcStatus.ready;
  gFFI.peerTabModel.setCurrentTab(PeerTabIndex.recent.index);
  gFFI.abModel.reset();
  gFFI.groupModel.reset();
}

/// Un server finto: cosa risponde a ogni percorso, null se deve ancora farlo.
/// Senza, è come se non ci fosse la rete.
void server(Object? Function(String percorso) risposta) {
  finto.opzioni[kOptionEnableFlutterHttpOnRust] = 'Y';
  finto.fissi['mainGetHttpStatus'] = (Map a) {
    final r = risposta(Uri.parse(a['url']).path);
    return Future<String?>.value(r == null
        ? ' '
        : jsonEncode({
            'body': r is String ? r : jsonEncode(r),
            'headers': {},
            'status_code': 200
          }));
  };
}

Peer pc(int i, {List<String> tag = const [], String nota = ''}) {
  final (id, nome, utente, sistema) = computer[i];
  return Peer.fromJson({
    'id': id.replaceAll(' ', ''),
    'hostname': nome,
    'username': utente,
    'platform': sistema,
    'tags': tag,
    'note': nota
  });
}

void rubrica() {
  gFFI.abModel.addressbooks['Mia'] =
      Ab(AbProfile('g', 'Mia', 'laura', '', 3, null), true)
        ..initialized = true
        ..tags.addAll(['Clienti', 'Ufficio', 'Casa'])
        ..peers.addAll([
          for (var i = 0; i < computer.length; i++)
            pc(i, tag: ['Clienti'], nota: 'Solo al mattino')
        ]);
  gFFI.abModel.currentName.value = 'Mia';
  gFFI.peerTabModel.setCurrentTab(PeerTabIndex.ab.index);
}

final stati = <String, VoidCallback>{
  'computer': () {},
  'elenco': () =>
      finto.opzioni[kOptionPeerCardUiType] = '${PeerUiType.list.index}',
  'rubrica': rubrica,
  'senza account': () => azzera(dentro: false),
  'senza Internet': () => finto.fissi['mainGetConnectStatus'] =
      Future<String>.value(jsonEncode({'status_num': -1, 'id': ''})),
  'accesso spento': () => finto.opzioni[kOptionStopService] = 'Y',
  'senza permessi': () => finto.fissi['mainIsCanScreenRecording'] = false,
  'nessun computer': () => finto.fissi.addAll(fissi(quanti: 0))
};

/// I pulsanti finiti fuori dalla finestra, o coperti da altro.
List<String> persi(WidgetTester t, Size finestra) => [
      for (final e in find.byType(Tocco).evaluate())
        if ((e.widget as Tocco).vai != null)
          () {
            final box = e.renderObject! as RenderBox;
            final r = box.localToGlobal(Offset.zero) & box.size;
            // a quelli più in basso si arriva scorrendo
            if (r.bottom > finestra.height) return null;
            final siVede = r.left >= 0 &&
                r.right <= finestra.width &&
                t.hitTestOnBinding(r.center).path.any((x) => x.target == box);
            return siVede ? null : '${(e.widget as Tocco).dire} $r';
          }()
    ].whereType<String>().toList();

/// Le scritte tagliate, tranne nomi e utenti dei computer.
List<String> tagliate(WidgetTester t) => {
      for (final p in t.allRenderObjects.whereType<RenderParagraph>())
        if (p.didExceedMaxLines) p.text.toPlainText()
    }.where((s) => !computer.any((c) => c.$2 == s || c.$3 == s)).toList();

/// Gli ID a cui ci si è collegati.
List<String> collegati() => [
      for (final (nome, dati) in finto.chiamate)
        if (nome == 'mainHandleRelayId') dati['id']
    ];

Future<void> gira(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 60));
  }
}

/// Una prova che parte da zero. Si azzera qui dentro, non in setUp: i Future
/// creati fuori da testWidgets qui non si completano mai.
void prova(String nome, Future<void> Function(WidgetTester) fai) =>
    testWidgets(nome, (t) async {
      azzera();
      await fai(t);
      gFFI.dialogManager.dismissAll();
      await gira(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 12));
    });

void main() {
  setUpAll(preparaFinto);

  for (final MapEntry(key: nome, value: prepara) in stati.entries) {
    for (final (come, daDestra, parole, passo) in [
      ('', false, false, 10),
      (', parole più lunghe', false, true, 30),
      (', da destra a sinistra', true, false, 30)
    ]) {
      prova('a ogni larghezza si vede tutto: $nome$come', (t) async {
        prepara();
        Finto.parole = parole;
        await apriFinestra(t, const Size(440, 700), daDestra: daDestra);
        for (var w = 440.0; w <= 1600; w += passo) {
          final finestra = Size(w, 700);
          t.view.physicalSize = finestra * 2;
          await t.pump();
          expect(t.takeException(), isNull, reason: '$nome, larga $w');
          expect(persi(t, finestra), isEmpty, reason: '$nome, larga $w');
          if (!parole) {
            expect(tagliate(t), isEmpty, reason: '$nome, larga $w');
          }
        }
      });
    }
  }

  Future<void> scrivi(WidgetTester t, String testo) async {
    await t.enterText(find.byType(EditableText).first, testo);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await gira(t);
  }

  prova('si scrive cliccando ovunque nel campo', (t) async {
    await apriFinestra(t, const Size(1000, 700));
    // come negli indirizzi dei browser, entrando si seleziona tutto
    await cliccaIRiquadri(t, 1, tutto: true);
  });

  prova('un doppio clic nel menu di un computer non ne collega un altro',
      (t) async {
    Future<void> clic(Offset dove, {int tasto = kPrimaryButton}) async {
      await t.tapAt(dove, kind: PointerDeviceKind.mouse, buttons: tasto);
      await t.pump(const Duration(milliseconds: 75));
      await t.pump(const Duration(milliseconds: 75));
    }

    /// Apre la finestra e il menu del computer [i]; torna dove sono i riquadri.
    Future<List<Rect>> menu(int i) async {
      gFFI.dialogManager.dismissAll();
      await t.pumpWidget(const SizedBox());
      await apriFinestra(t, const Size(1280, 800));
      final riquadri = [
        for (final e in find.byType(Riquadro).evaluate())
          t.getRect(find.byWidget(e.widget))
      ];
      await clic(riquadri[i].topLeft + const Offset(40, 40),
          tasto: kSecondaryButton);
      await gira(t);
      return riquadri;
    }

    var provati = 0;
    for (var i = 0; i < computer.length; i++) {
      final riquadri = await menu(i);
      // le voci sopra al nome di qualcuno: lì cade il secondo clic
      final voci = [
        for (final e in find.byType(Tocco).evaluate())
          if (e.findAncestorWidgetOfExactType<Riquadro>() == null)
            t.getCenter(find.byWidget(e.widget))
      ].where((v) => riquadri.any((r) =>
          Rect.fromLTRB(r.left, r.bottom - 40, r.right - 40, r.bottom)
              .contains(v)));
      for (final v in voci) {
        await menu(i);
        await clic(v);
        final prima = collegati().length;
        await clic(v);
        await gira(t);
        expect(collegati(), hasLength(prima), reason: '$i, $v');
        provati++;
      }
    }
    expect(provati, greaterThan(5));
  });

  prova('senza computer il pulsante si vede tutto senza scorrere', (t) async {
    // sul Mac sopra c'è anche la striscia dei permessi
    for (final nome in [
      'nessun computer',
      'senza permessi',
      'senza Internet'
    ]) {
      stati[nome]!();
    }
    for (final alta in [600.0, 640.0, 680.0, 720.0, 760.0]) {
      await apriFinestra(t, Size(1000, alta));
      final riprova = find.widgetWithText(Pulsante, Finto.traduci('Retry'));
      expect(t.getRect(riprova).bottom, lessThan(alta - 16), reason: '$alta');
    }
    expect(find.byType(Spenti), findsOneWidget);
    // nella finestra più piccola si legge almeno cosa succede
    await apriFinestra(t, const Size(440, 520));
    expect(find.byType(Spenti), findsNothing);
    final spiega = find.text(
        Finto.traduci('Check the Internet connection: I will keep trying.'));
    expect(t.getRect(spiega).bottom, lessThan(520));
  });

  prova('dal campo ci si collega con un ID o con un nome', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    await scrivi(t, '123 456 789');
    expect(collegati(), ['123456789']);
    await scrivi(t, 'nas-archivio');
    expect(collegati().last, '774120993');
    // due con lo stesso utente: non sceglie da solo
    await scrivi(t, 'laura');
    expect(collegati(), hasLength(2));
    expect(find.text(Finto.traduci('There is more than one: pick one below')),
        findsOneWidget);
  });

  prova('senza account si chiede di entrare', (t) async {
    azzera(dentro: false);
    await apriFinestra(t, const Size(1000, 680));
    await t.tap(find.byType(Riquadro).first);
    await gira(t);
    expect(collegati(), isEmpty);
    expect(find.byType(CustomAlertDialog), findsOneWidget);
  });

  prova('senza account si arriva lo stesso agli indirizzi della propria rete',
      (t) async {
    azzera(dentro: false);
    finto.fissi['mainLoadRecentPeers'] = (_) => evento('load_recent_peers', {
          'peers': jsonEncode([
            Peer.fromJson({'id': '192.168.1.20', 'hostname': 'NAS-Casa'})
                .toJson()
          ])
        });
    await apriFinestra(t, const Size(1000, 680));
    final invito = find.text(Finto.traduci('You need a free account'));
    final accedi = find.text(Finto.traduci('Login'));
    expect(invito, findsOneWidget);
    // dai recenti
    await t.tap(find.byType(Riquadro).first);
    await gira(t);
    expect(collegati(), ['192.168.1.20']);
    // scrivendo, il posto dell'invito lo prende «Connetti»
    await t.tapAt(t.getCenter(invito));
    await t.enterText(find.byType(EditableText).first, 'nas.lan:21118');
    await gira(t);
    expect(accedi, findsNothing);
    await scrivi(t, 'nas.lan:21118');
    expect(collegati().last, 'nas.lan:21118');
    expect(find.byType(CustomAlertDialog), findsNothing);
    // un ID passa dal nostro server: prima si entra
    await scrivi(t, '123456789');
    expect(collegati(), hasLength(2));
    expect(find.byType(CustomAlertDialog), findsOneWidget);
    gFFI.dialogManager.dismissAll();
    // cancellato quello che c'era scritto, torna l'invito; Invio fa «Accedi»
    await scrivi(t, '');
    expect(invito, findsOneWidget);
    expect(accedi, findsWidgets);
    expect(find.byType(CustomAlertDialog), findsOneWidget);
    expect(collegati(), hasLength(2));
    gFFI.dialogManager.dismissAll();
  });

  prova('con i minuti finiti lo dice invece di collegarsi', (t) async {
    gFFI.userModel.secondiUsati.value = 15 * 60;
    finto.opzioni['access_token'] = 'x';
    risposta(int secondi) => server(
        (_) => {'piano': 'free', 'secondi_usati': secondi, 'minuti_free': 15});
    risposta(15 * 60);
    await apriFinestra(t, const Size(1000, 680));
    await t.tap(find.byType(Riquadro).first);
    await gira(t);
    expect(find.text(Finto.traduci('You have used all your minutes for today')),
        findsOneWidget);
    expect(collegati(), isEmpty);
    gFFI.dialogManager.dismissAll();
    // un indirizzo o un ID di un altro server non passano dal nostro
    const altrove = ['192.168.1.20', 'nas.lan:21118', '123456789@altro.it'];
    for (final dove in altrove) {
      await scrivi(t, dove);
    }
    expect(collegati(), altrove);
    // il giorno dopo il server ne dà altri
    risposta(0);
    await t.pump(const Duration(seconds: 2));
    await scrivi(t, '123456789');
    expect(collegati().last, '123456789');
  });

  prova('il menu dei puntini non copre il suo computer', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    // nell'ultima colonna a destra non ci sta, e si apre dall'altra parte
    for (final (colonna, dopo) in [(0, true), (3, false)]) {
      final puntini = find.descendant(
          of: find.byType(Riquadro).at(colonna),
          matching: find.byType(PulsanteIcona));
      final dove = t.getRect(puntini);
      await t.tap(puntini);
      await gira(t);
      final voce = t.getRect(find.text(Finto.traduci('Remove from recents')));
      expect(dopo ? voce.left > dove.right : voce.right < dove.left, isTrue,
          reason: 'colonna $colonna: $voce accanto a $dove');
      expect(voce.bottom, lessThan(680));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await gira(t);
    }
  });

  prova('con Tab: solo cose che si vedono, e i puntini dopo il computer',
      (t) async {
    await apriFinestra(t, const Size(1000, 680));
    await gira(t);
    final giro = <String?>[];
    for (var i = 0; i < 30; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final c = FocusManager.instance.primaryFocus!.context!;
      expect(c.findAncestorWidgetOfExactType<Offstage>()?.offstage, isNot(true),
          reason: 'dopo $giro');
      giro.add(c.findAncestorWidgetOfExactType<Tocco>()?.dire);
    }
    for (final (_, nome, _, _) in computer.take(4)) {
      final i = giro.indexWhere((d) => d?.contains(nome) ?? false);
      expect(giro[i + 1], contains(nome));
    }
  });

  prova('un computer tolto si può rimettere', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    Future<void> togli() async {
      await t.tap(find.byType(Riquadro).first, buttons: kSecondaryButton);
      await gira(t);
      await t.tap(find.text(Finto.traduci('Remove from recents')));
      await gira(t);
      expect(find.text('Ufficio-Reception'), findsNothing);
    }

    bool cancellato() => finto.chiamate.any((c) => c.$1 == 'mainRemovePeer');
    await togli();
    await t.tap(find.text(Finto.traduci('Undo')));
    await t.pump(const Duration(seconds: 8));
    expect(find.text('Ufficio-Reception'), findsOneWidget);
    expect(cancellato(), false);
    await togli();
    await t.pump(const Duration(seconds: 8));
    expect(cancellato(), true);

    // l'app finisce prima del tempo: si cancella alla prossima apertura
    await apriFinestra(t, const Size(1000, 680));
    finto.chiamate.clear();
    expect(finto.opzioni['recents-to-remove'], '');
    await togli();
    expect(cancellato(), false);
    final rimasti = finto.opzioni['recents-to-remove']!;
    expect(rimasti, '905771320');
    await t.pumpWidget(const SizedBox());
    await gira(t);
    finto.opzioni['recents-to-remove'] = '$rimasti\n311902458';
    finto.chiamate.clear();
    await apriFinestra(t, const Size(1000, 680));
    expect([
      for (final (f, a) in finto.chiamate)
        if (f == 'mainRemovePeer') a['id']
    ], [
      '905771320',
      '311902458'
    ]);
    expect(finto.opzioni['recents-to-remove'], '');
  });

  prova('Annulla funziona anche dalla tastiera, ma non mentre si scrive',
      (t) async {
    await apriFinestra(t, const Size(1000, 680));
    final annulla =
        Platform.isMacOS ? LogicalKeyboardKey.meta : LogicalKeyboardKey.control;
    Future<void> premi() async {
      await t.sendKeyDownEvent(annulla);
      await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await t.sendKeyUpEvent(annulla);
      await gira(t);
    }

    await t.tap(find.byType(Riquadro).first, buttons: kSecondaryButton);
    await gira(t);
    await t.tap(find.text(Finto.traduci('Remove from recents')));
    await gira(t);
    await t.tap(find.byType(EditableText).first);
    await gira(t);
    await premi();
    expect(find.text('Ufficio-Reception'), findsNothing);
    FocusManager.instance.primaryFocus!.unfocus();
    await gira(t);
    await premi();
    expect(find.text('Ufficio-Reception'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
    expect(finto.chiamate.any((c) => c.$1 == 'mainRemovePeer'), false);
  });

  prova('i messaggi stanno in alto solo sopra una finestrella', (t) async {
    await apriFinestra(t, const Size(1000, 680));
    double alto(String s) => t.getCenter(find.text(Finto.traduci(s))).dy;
    cambiaNome(pc(0), inRubrica: false);
    await gira(t);
    dici('Prova');
    await gira(t);
    expect(alto('Prova'), lessThan(100));
    await t.enterText(find.byType(EditableText).last, 'Banco');
    await t.tap(find.text(Finto.traduci('Save')));
    await gira(t);
    expect(alto('Name changed'), greaterThan(500));
  });

  prova('le tessere piccole di prima diventano l\'elenco', (t) async {
    finto.opzioni[kOptionPeerCardUiType] = '${PeerUiType.tile.index}';
    await apriFinestra(t, const Size(1000, 680));
    expect(find.byType(Riquadro), findsNothing);
    expect(find.byType(Riga), findsWidgets);
  });

  prova('per un lettore di schermo: nome, pulsante e fuoco insieme', (t) async {
    final voce = t.ensureSemantics();
    for (final vista in [PeerUiType.grid, PeerUiType.list]) {
      finto.opzioni[kOptionPeerCardUiType] = '${vista.index}';
      await apriFinestra(t, const Size(1000, 680));
      for (final inizio in [
        'Connect to {Ufficio-Reception}',
        'More about {Ufficio-Reception}'
      ]) {
        final nome = Finto.traduci(inizio);
        final trovati =
            find.bySemanticsLabel(RegExp('^${RegExp.escape(nome)}'));
        expect(
            t.getSemantics(trovati.first),
            containsSemantics(
                isButton: true, isFocusable: true, hasTapAction: true),
            reason: '$vista $nome');
      }
      await t.pumpWidget(const SizedBox());
    }
    voce.dispose();
  });

  prova('il nome dato a un computer vale anche cercandolo', (t) async {
    final due = jsonDecode(computerJson(2)) as List;
    due[0]['alias'] = 'Banco della reception';
    finto.fissi['mainLoadRecentPeers'] =
        (_) => evento('load_recent_peers', {'peers': jsonEncode(due)});
    await apriFinestra(t, const Size(1000, 680));
    await t.enterText(find.byType(EditableText).first, 'banco');
    await gira(t);
    expect(find.text('Banco della reception'), findsOneWidget);
    await scrivi(t, 'banco');
    expect(collegati(), ['905771320']);
  });

  prova('nel menu di chi ha un indirizzo lungo si legge anche il nome',
      (t) async {
    final uno = jsonDecode(computerJson(1)) as List;
    uno[0]['id'] =
        'pc-amministrazione.studio-rossi-associati.example.com:21118';
    finto.fissi['mainLoadRecentPeers'] =
        (_) => evento('load_recent_peers', {'peers': jsonEncode(uno)});
    await apriFinestra(t, const Size(1000, 680));
    final nome = find.text('Ufficio-Reception');
    await t.tap(nome, buttons: kSecondaryButton);
    await gira(t);
    expect(t.takeException(), isNull);
    expect(t.getSize(nome.last).width, greaterThan(80));
  });

  prova('chi in rubrica ha un altro nome si trova con tutti e due', (t) async {
    rubrica();
    gFFI.abModel.current.peers.first.alias = 'Cassa 2';
    gFFI.peerTabModel.setCurrentTab(PeerTabIndex.recent.index);
    final due = jsonDecode(computerJson(2)) as List;
    due[0]['alias'] = 'Banco';
    finto.fissi['mainLoadRecentPeers'] =
        (_) => evento('load_recent_peers', {'peers': jsonEncode(due)});
    await apriFinestra(t, const Size(1000, 680));
    for (final nome in ['Banco', 'Cassa 2']) {
      await t.enterText(find.byType(EditableText).first, nome.toLowerCase());
      await gira(t);
      expect(find.text(nome), findsOneWidget);
    }
    // il nome che si vede è quello della rubrica: si cambia quello
    await t.tap(find.text('Cassa 2'), buttons: kSecondaryButton);
    await gira(t);
    await t.tap(find.text(Finto.traduci('Change the name')));
    await gira(t);
    final campo = t.widget<EditableText>(find.byType(EditableText).last);
    expect(campo.controller.text, 'Cassa 2');
    gFFI.dialogManager.dismissAll();
    await gira(t);
    // in due rubriche non si saprebbe quale
    gFFI.abModel.addressbooks['Altra'] =
        Ab(AbProfile('g2', 'Altra', 'marco', '', 3, null), false)
          ..initialized = true
          ..peers.add(pc(0));
    await t.tap(find.text('Cassa 2'), buttons: kSecondaryButton);
    await gira(t);
    expect(find.text(Finto.traduci('More options')), findsOneWidget);
    expect(find.text(Finto.traduci('Change the name')), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await gira(t);
    await scrivi(t, 'cassa 2');
    expect(collegati(), ['905771320']);
  });

  prova('se la rubrica non si rilegge, resta quella di prima', (t) async {
    rubrica();
    await apriFinestra(t, const Size(1000, 680));
    // qui la rete non c'è mai
    await gFFI.abModel.current.pullAb();
    await gira(t);
    expect(gFFI.abModel.current.pullError.value, isNotEmpty);
    expect(find.text('Ufficio-Reception'), findsOneWidget);
    expect(find.text('Clienti'), findsWidgets);
  });

  prova('il tasto destro su un\'etichetta la cambia', (t) async {
    rubrica();
    await apriFinestra(t, const Size(1000, 680));
    await t.tap(find.widgetWithText(Pastiglia, 'Clienti'),
        buttons: kSecondaryButton);
    await gira(t);
    expect(find.text(Finto.traduci('Change the tag')), findsOneWidget);
    gFFI.dialogManager.dismissAll();
  });

  prova('anche Recenti si nasconde, l\'ultima raccolta rimasta no', (t) async {
    final m = gFFI.peerTabModel, tutte = m.visibleEnabledOrderedIndexs;
    addTearDown(() {
      for (final i in tutte) {
        m.setTabVisible(i, true);
      }
    });
    await apriFinestra(t, const Size(1000, 680));
    raccolteDaMostrare();
    await gira(t);
    Interruttore leva(int i) => t.widget(find.byWidgetPredicate((w) =>
        w is Interruttore &&
        w.dire == Finto.traduci(nomiRaccolte[PeerTabIndex.values[i]]!)));
    expect(tutte.first, PeerTabIndex.recent.index);
    for (final i in tutte.take(tutte.length - 1)) {
      leva(i).vai!();
      await gira(t);
    }
    expect(m.visibleEnabledOrderedIndexs, [tutte.last]);
    expect(leva(tutte.last).vai, isNull);
    gFFI.dialogManager.dismissAll();
  });

  prova('nascosta la raccolta aperta, quella che ne prende il posto si cerca',
      (t) async {
    final m = gFFI.peerTabModel;
    final via = [PeerTabIndex.recent.index, PeerTabIndex.fav.index];
    addTearDown(() {
      for (final i in via) {
        m.setTabVisible(i, true);
      }
    });
    await apriFinestra(t, const Size(1000, 680));
    await gira(t);
    await t.tap(find.text(Finto.traduci('View mode')));
    await gira(t);
    await t.tap(find.text(Finto.traduci('Collections to show')));
    await gira(t);
    finto.chiamate.clear();
    for (final i in via) {
      m.setTabVisible(i, false);
    }
    await gira(t);
    await t.tap(find.text(Finto.traduci('Done')));
    await gira(t);
    expect(m.currentTab, PeerTabIndex.lan.index);
    expect([for (final (nome, _) in finto.chiamate) nome],
        containsAll(['mainLoadLanPeers', 'mainDiscover']));
  });

  prova('eliminata l\'etichetta con cui si filtra, si rivedono tutti',
      (t) async {
    rubrica();
    final ab = gFFI.abModel;
    await apriFinestra(t, const Size(1000, 680));
    await t.tap(find.text('Clienti').first);
    await gira(t);
    expect(ab.selectedTags, ['Clienti']);
    // non riesce: il filtro resta
    expect(await ab.deleteTag('Clienti'), isFalse);
    expect(ab.selectedTags, ['Clienti']);
    var etichette = ['Ufficio'];
    server((p) => switch (p) {
          '/api/ab/peers' => {
              'total': 1,
              'data': [
                {'id': '905771320', 'hostname': 'Ufficio-Reception', 'tags': []}
              ]
            },
          '/api/ab/tags/g' => [
              for (final e in etichette) {'name': e, 'color': 0xFF3C66FF}
            ],
          _ => ''
        });
    expect(await ab.deleteTag('Clienti'), isTrue);
    await gira(t);
    expect(ab.selectedTags, isEmpty);
    expect(find.text('Ufficio-Reception'), findsOneWidget);
    expect(find.text('Clienti'), findsNothing);
    // e se cambia nome o l'elimina qualcun altro
    await t.tap(find.text('Ufficio'));
    etichette = ['Studio'];
    expect(await ab.renameTag('Ufficio', 'Studio'), isTrue);
    expect(ab.selectedTags, ['Studio']);
    etichette = [];
    await ab.current.pullAb();
    expect(ab.selectedTags, isEmpty);
  });

  prova('finché la rubrica non è arrivata non dice che è vuota', (t) async {
    gFFI.peerTabModel.setCurrentTab(PeerTabIndex.ab.index);
    server((_) => null);
    await apriFinestra(t, const Size(1000, 680));
    final vuota = find.text(Finto.traduci('There is nothing here yet'));
    final nessuno = find.text(Finto.traduci('No computers here'));
    expect(vuota, findsNothing);
    // salta la rete, e si riprova
    finto.fissi.remove('mainGetHttpStatus');
    await gira(t);
    expect(nessuno, findsOneWidget);
    server((_) => null);
    await t.tap(find.text(Finto.traduci('Retry')));
    await gira(t);
    expect(nessuno, findsNothing);
    expect(vuota, findsNothing);
    server((p) => switch (p) {
          '/api/ab/personal' => {'guid': 'g', 'name': 'laura'},
          '/api/ab/settings' => {'max_peer_one_ab': 100},
          '/api/ab/tags/g' => [],
          _ => {'total': 0, 'data': []}
        });
    await gira(t);
    expect(vuota, findsOneWidget);
  });

  prova('gli errori tecnici non si leggono in un messaggio', (t) async {
    rubrica();
    gFFI.abModel.current.peers.removeLast();
    await apriFinestra(t, const Size(1000, 680));
    finto.opzioni[kOptionEnableFlutterHttpOnRust] = 'Y';
    inRubrica([pc(computer.length - 1)]);
    await gira(t);
    expect(
        find.text(Finto.traduci('It did not work: try again')), findsOneWidget);
  });

  prova('nei preferiti solo chi lì si può vedere', (t) async {
    rubrica();
    finto.fissi.addAll(fissi(quanti: 2));
    await apriFinestra(t, const Size(1000, 680));
    for (final (nome, si) in [
      ('Ufficio-Reception', true),
      ('Casa-Mamma', false)
    ]) {
      await t.enterText(find.byType(EditableText).first, nome.toLowerCase());
      await gira(t);
      await t.tap(find.text(nome), buttons: kSecondaryButton);
      await gira(t);
      expect(find.text(Finto.traduci('More options')), findsOneWidget);
      expect(find.text(Finto.traduci('Add to Favorites')),
          si ? findsOneWidget : findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await gira(t);
    }
  });

  test('a chi ci si collega con quello che è scritto', () {
    Peer p(String id, [String nome = '']) =>
        Peer.fromJson({'id': id, 'alias': nome});
    String? id(String testo, List<Peer> l) =>
        aChi(testo, l.where((p) => corrisponde(p, testo)).toList()).$1?.id;
    // quello scritto, anche se comincia come uno già visto
    expect(id('192.168.1.20', [p('192.168.1.200')]), '192.168.1.20');
    expect(id('123 456 789', [p('1234567890')]), '123456789');
    expect(id('mario-pc1', [p('mario-pc12')]), 'mario-pc1');
    // uno già visto, per ID o per nome
    expect(id('mario-pc12', [p('mario-pc12')]), 'mario-pc12');
    expect(id('nas', [p('774120993', 'NAS-Archivio')]), '774120993');
    expect(id('ufficio-roma', [p('111222333', 'Ufficio-Roma-2')]), '111222333');
    expect(id('7741', [p('774120993', 'NAS')]), '774120993');
    // un nome con la chiocciola, intero; altrimenti è un ID con il suo server
    expect(id('Cassa@Milano', [p('111222333', 'Cassa@Milano')]), '111222333');
    expect(id('Cassa@Mil', [p('111222333', 'Cassa@Milano')]), 'Cassa@Mil');
    // due con lo stesso nome: non se ne sceglie uno a caso
    final due = [p('111222333', 'Cassa'), p('444555666', 'Cassa')];
    expect(id('cassa', due), null);
    expect(aChi('cassa', due).$2, 'There is more than one: pick one below');
    expect(aChi('anna', []).$2, 'No computer has this name');
  });

  test('che cosa pare un ID', () {
    for (final s in [
      '482 913 207',
      '482913207/r',
      'ufficio-roma',
      '192.168.1.20',
      '192.168.1.20:21118',
      'pc.example.com:21118',
      '482913207@server',
      'fe80::1'
    ]) {
      expect(pareUnId(s), true, reason: s);
    }
    for (final s in ['laura', '12345', 'Server Contabilità', '-prova', '']) {
      expect(pareUnId(s), false, reason: s);
    }
  });

  test('si cerca per nome, utente, nota e ID, anche a metà', () {
    final p = pc(3, nota: 'Terzo piano');
    for (final s in ['casa', 'MAMMA', 'terzo', '620 4', '620448107', '107']) {
      expect(corrisponde(p, s), true, reason: s);
    }
    // nel campo le cifre vanno a gruppi di tre, nel nome no
    expect(
        corrisponde(Peer.fromJson({'id': '1', 'alias': 'Cassa 1234'}), '1 234'),
        true);
    for (final s in ['449', 'ufficio']) {
      expect(corrisponde(p, s), false, reason: s);
    }
  });

  test('ne basta una, o servono tutte le etichette', () {
    final p = pc(0, tag: ['Casa', 'Clienti']), senza = pc(1);
    bool c(Peer p, List<String> t, bool tutte) =>
        conEtichette(p, t, tutte: tutte);
    expect(c(p, [], true), true);
    expect(c(p, ['Casa', 'Ufficio'], false), true);
    expect(c(p, ['Casa', 'Ufficio'], true), false);
    expect(c(p, ['Casa', 'Clienti'], true), true);
    expect(c(senza, [kUntagged], false), true);
    expect(c(p, [kUntagged], false), false);
    expect(c(senza, ['Casa'], false), false);
  });
}
