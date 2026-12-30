import 'dart:convert';
import 'dart:io' show Directory;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/entrata_pezzi.dart';
import 'package:flutter_hbb/desktop/casa/finestra_entrata.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart'
    hide isLinux, isMacOS, isWindows;

import 'finto.dart';
import 'ricevuta.dart';

// CondividOS: la finestra di chi riceve un collegamento. Qui chi è davanti al
// computer decide chi entra: le prove guardano prima di tutto quello.

ServerModel get _model => gFFI.serverModel;
Client _chi(int id) => _model.clients.firstWhere((c) => c.id == id);

/// Il clic l'ha fatto adesso chi controlla il computer da lontano.
void _clicDaLontano() => fisso(
    'cmGetClickTime',
    (_) =>
        Future<double>.value(DateTime.now().millisecondsSinceEpoch.toDouble()));

/// Le opzioni di fabbrica, che nascondono o bloccano.
void _fabbrica(String chiave, String valore) =>
    fisso('mainGetBuildinOption', (Map a) => a['key'] == chiave ? valore : '');

/// L'interruttore del permesso [nome].
Finder _leva(String nome) => find.descendant(
    of: find.ancestor(of: find.text(nome), matching: find.byType(RigaEntrata)),
    matching: find.byType(Interruttore));

/// Un titolo, comunque vada a capo.
Finder _titolo(String testo) => find.byWidgetPredicate(
    (w) => w is Text && w.data?.replaceAll('\n', ' ') == testo);

/// Passa il mezzo secondo in cui Accetta non risponde.
Future<void> _pronta(WidgetTester t) => gira(t, 10);

void _prova(String nome, Future<void> Function(WidgetTester t) corpo) =>
    testWidgets(nome, corpo, variant: sistema);

void main() {
  setUpAll(preparaFinto);
  tearDown(() => Finto.parole = false);

  group('richiesta', () {
    for (final (tipo, titolo, avviso) in [
      ('schermo', 'Marco vuole vedere e usare il tuo computer', ''),
      (
        'file',
        'Marco vuole aprire i tuoi file',
        'Può vederli, copiarli ed eliminarli.'
      ),
      ('cam', 'Marco vuole guardare la tua telecamera', ''),
      (
        'term',
        'Marco vuole dare comandi al tuo computer',
        'Può fare tutto, e tu non vedi cosa fa.'
      ),
      (
        'tunnel',
        'Marco vuole usare la tua rete',
        'Da qui arriva a \u2066192.168.1.20\u2069, porta 5432.'
      )
    ]) {
      _prova('$tipo: dice cosa vuole, e si accetta o si rifiuta', (t) async {
        await apriRicevuta(t);
        // chi è già dentro non deve essere quello a cui si risponde
        await arriva(t, collegamento('schermo', nome: 'Anna', dentro: true));
        final si = await arriva(t, collegamento(tipo));
        expect(find.text('Richiesta di collegamento'), findsOneWidget);
        expect(_titolo(titolo), findsOneWidget);
        expect(
            find.text('ID \u2066351\u00a0906\u00a0284\u2069'), findsOneWidget);
        if (avviso.isNotEmpty) expect(find.text(avviso), findsOneWidget);
        expect(find.text('Cosa potrà fare'),
            ['schermo', 'cam'].contains(tipo) ? findsOneWidget : findsNothing);
        await _pronta(t);
        await premi(t, 'Accetta');
        expect(chiamate('cmLogin'), ['cmLoginRes $si true']);
        expect(chiamate('cmClose'), isEmpty);
        expect(find.text('Collegamento attivo'), findsOneWidget);

        final no = await arriva(t, collegamento(tipo, nome: 'Piero'));
        await premi(t, 'Rifiuta');
        expect(chiamate('cmClose'), ['cmCloseConnection $no']);
        expect(chiamate('cmLogin'), hasLength(1));
      });
    }

    _prova('appena compare Accetta non risponde, Rifiuta sì', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo'));
      await premi(t, 'Accetta');
      expect(chiamate('cmLogin'), isEmpty);
      await premi(t, 'Rifiuta');
      expect(chiamate('cmClose'), ['cmCloseConnection $id']);
    });

    _prova('non si accetta da tastiera', (t) async {
      // nemmeno se chi è collegato può usare questa finestra col mouse
      finto.opzioni[kOptionAllowRemoteCmModification] = 'Y';
      addTearDown(() => finto.opzioni.remove(kOptionAllowRemoteCmModification));
      await apriRicevuta(t);
      await arriva(t, collegamento('schermo'));
      await _pronta(t);
      final accetta = t
          .element(find.widgetWithText(Pulsante, 'Accetta'))
          .findRenderObject();
      for (var i = 0; i < 12; i++) {
        for (final tasto in [
          LogicalKeyboardKey.enter,
          // su Windows è lo stesso tasto
          if (!isWindows) LogicalKeyboardKey.numpadEnter,
          LogicalKeyboardKey.space,
          LogicalKeyboardKey.tab
        ]) {
          await t.sendKeyEvent(tasto);
          await gira(t, 3);
        }
        var su =
            FocusManager.instance.primaryFocus?.context?.findRenderObject();
        while (su != null) {
          expect(su, isNot(accetta), reason: 'il fuoco è su Accetta');
          su = su.parent;
        }
      }
      expect(chiamate('cmLogin'), isEmpty);
      expect(chiamate('cmClose'), isEmpty);
      expect(find.text('Accetta'), findsOneWidget);
    });

    _prova('i clic di chi controlla da lontano non contano', (t) async {
      await apriRicevuta(t);
      _clicDaLontano();
      await arriva(t, collegamento('schermo'));
      await _pronta(t);
      await premi(t, 'Accetta');
      await premi(t, 'Rifiuta');
      await premi(t, 'Cosa potrà fare');
      await premi(t, _leva('Mouse e tastiera'));
      expect(chiamate('cmLogin'), isEmpty);
      expect(chiamate('cmClose'), isEmpty);
      expect(chiamate('cmSwitch'), isEmpty);
      expect(_model.clients.single.keyboard, isTrue);
    });

    _prova('con la sola password non c\'è niente da accettare', (t) async {
      finto.opzioni['approve-mode'] = 'password';
      addTearDown(() => finto.opzioni.remove('approve-mode'));
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('file'));
      expect(_titolo('Marco vuole entrare con la password'), findsOneWidget);
      expect(find.text('ID \u2066351\u00a0906\u00a0284\u2069, file'),
          findsOneWidget);
      expect(find.text('Accetta'), findsNothing);
      await premi(t, 'Rifiuta');
      expect(chiamate('cmClose'), ['cmCloseConnection $id']);
    });

    _prova('entra con la password mentre si sta decidendo', (t) async {
      await apriRicevuta(t);
      final c = collegamento('schermo');
      await arriva(t, c);
      await arriva(t, {...c, 'authorized': true});
      expect(_model.clients, hasLength(1));
      expect(find.text('Accetta'), findsNothing);
      expect(_titolo('Marco sta usando il tuo computer'), findsOneWidget);
    });

    _prova('permessi di amministratore, se si possono dare', (t) async {
      await apriRicevuta(t);
      await arriva(t, collegamento('schermo'));
      await premi(t, 'Cosa potrà fare');
      final leva = _leva('Permessi di amministratore');
      expect(leva, findsNothing);

      fisso('cmCanElevate', true);
      dice('show_elevation', {'show': 'true'});
      await gira(t);
      await premi(t, leva);
      await premi(t, 'Accetta');
      final id = _model.clients.single.id;
      expect(chiamate('cmLogin'), ['cmLoginRes $id true']);
      expect(chiamate('cmElevate'), ['cmElevatePortable $id']);
      expect(find.text('Windows ti chiede conferma'), findsOneWidget);
      // chiesti una volta, non si chiedono più
      expect(find.text('Permessi di amministratore'), findsNothing);
      await secondi(t, 3);
    });

    _prova('la fabbrica può togliere i permessi di amministratore', (t) async {
      await apriRicevuta(t);
      fisso('cmCanElevate', true);
      _fabbrica(kOptionHideElevateButtonInAcceptWindow, 'Y');
      _model.setShowElevation(true);
      await arriva(t, collegamento('schermo'));
      await premi(t, 'Cosa potrà fare');
      expect(find.text('Permessi di amministratore'), findsNothing);
    });

    _prova('un nome costruito male non cambia la frase', (t) async {
      await apriRicevuta(t);
      await arriva(
          t,
          collegamento('schermo',
              nome: ' Marco\n\n\u202eetnemaccots\u2066 \u200b'));
      expect(nomeDi(_model.clients.single), 'Marco etnemaccots');
      final lungo = Client.fromJson(collegamento('schermo', nome: 'è' * 300));
      expect(nomeDi(lungo), '${'è' * 40}…');
      final vuoto = Client.fromJson(collegamento('schermo', nome: ' \u200f'));
      expect(nomeDi(vuoto), '351\u00a0906\u00a0284');
      final rete = Client.fromJson(collegamento('tunnel',
          altro: {'port_forward': 'fe80::1\u202e x:22'}));
      expect(tipoDi(rete).avviso,
          'Da qui arriva a \u2066fe80::1 x\u2069, porta 22.');
    });
  });

  group('permessi', () {
    const nomi = {
      'Mouse e tastiera': 'keyboard',
      'Copia e incolla': 'clipboard',
      'Audio': 'audio',
      'Copia e incolla di file': 'file',
      'Riavvio': 'restart',
      'Registrazione': 'recording',
      'Bloccarti mouse e tastiera': 'block_input',
      'Oscurarti lo schermo': 'privacy_mode'
    };

    for (final dentro in [false, true]) {
      _prova(
          '${dentro ? 'da collegato' : 'nella richiesta'} ognuno scrive il suo',
          (t) async {
        await apriRicevuta(t);
        final id = await arriva(t, collegamento('schermo', dentro: dentro));
        if (!dentro) await premi(t, 'Cosa potrà fare');
        for (final MapEntry(key: nome, value: chiave) in nomi.entries) {
          // solo Windows sa bloccare mouse e tastiera
          if (chiave == 'block_input' && !isWindows) {
            expect(find.text(nome), findsNothing);
            continue;
          }
          for (final si in [false, true]) {
            finto.chiamate.clear();
            await premi(t, _leva(nome));
            expect(chiamate('cmSwitchPermission'),
                ['cmSwitchPermission $id $chiave $si']);
            expect(t.widget<Interruttore>(_leva(nome)).acceso, si);
          }
        }
      });
    }

    _prova('la telecamera ne ha due, file terminale e rete nessuno', (t) async {
      await apriRicevuta(t);
      for (final (tipo, quanti) in [
        ('cam', 2),
        ('file', 0),
        ('term', 0),
        ('tunnel', 0)
      ]) {
        final id = await arriva(t, collegamento(tipo, dentro: true));
        expect(find.byType(Interruttore), findsNWidgets(quanti));
        expect(find.text('Per fermarlo subito premi Scollega.'),
            ['term'].contains(tipo) ? findsOneWidget : findsNothing);
        await seNeVa(t, id);
      }
    });

    _prova('chi non può oscurare lo schermo non vede la riga', (t) async {
      await apriRicevuta(t);
      fisso('mainSupportedPrivacyModeImpls', '[]');
      await arriva(t, collegamento('schermo', dentro: true));
      expect(find.text('Oscurarti lo schermo'), findsNothing);
      expect(find.text('Registrazione'), findsOneWidget);
    });

    _prova('bloccati dalla fabbrica si vedono e basta', (t) async {
      await apriRicevuta(t);
      _fabbrica(kOptionEnablePermChangeInAcceptWindow, 'N');
      await arriva(
          t, collegamento('schermo', dentro: true, altro: {'audio': false}));
      expect(t.widget<Interruttore>(_leva('Audio')).acceso, isFalse);
      await t.tap(_leva('Audio'), warnIfMissed: false);
      await gira(t);
      expect(chiamate('cmSwitch'), isEmpty);
    });

    _prova('il riassunto dice la verità', (t) async {
      await apriRicevuta(t);
      await gira(t, 10);
      fisso('mainSupportedPrivacyModeImpls', '[]');
      String r(String tipo, Map<String, dynamic> altro) =>
          riassunto(Client.fromJson(collegamento(tipo, altro: altro)));
      const no = {
        'keyboard': false,
        'clipboard': false,
        'audio': false,
        'file': false,
        'restart': false,
        'recording': false,
        'block_input': false,
        'privacy_mode': false
      };
      expect(
          r('schermo', {}),
          'Tutto: usare mouse e tastiera, copiare file, registrare, riavviare '
          'e altro');
      expect(r('schermo', {'file': false, 'restart': false}),
          'Tutto tranne: copia e incolla di file, riavvio');
      expect(r('schermo', {...no, 'audio': true}), 'Solo: audio');
      expect(r('schermo', no), 'Solo guardare');
      expect(r('cam', {}), 'Audio e registrazione');
      expect(r('cam', no), 'Solo guardare');
      // uno su due: «Tutto tranne» farebbe credere che possa quasi tutto
      expect(r('cam', {'audio': false}), 'Solo: registrazione');
    });

    _prova('quelli cambiati qui restano quando il nucleo rimanda l\'elenco',
        (t) async {
      await apriRicevuta(t);
      final uno = collegamento('schermo', dentro: true);
      final due = collegamento('file', dentro: true);
      await arriva(t, uno);
      await arriva(t, due);
      _model.jumpTo(uno['id']);
      await gira(t);
      await premi(t, _leva('Audio'));
      isTest = false;
      addTearDown(() => isTest = true);
      final tre = collegamento('term', nome: 'Piero');
      fisso('cmGetClientsState',
          (_) => Future<String>.value(jsonEncode([uno, due])));
      _model.updateClientState();
      await gira(t);
      expect(_chi(uno['id']).audio, isFalse);
      expect(_model.davanti?.id, uno['id']);
      // chi chiede ora passa davanti
      finto.fissi['cmGetClientsState'] =
          (_) => Future<String>.value(jsonEncode([uno, due, tre]));
      _model.updateClientState();
      await gira(t);
      expect(_model.davanti?.id, tre['id']);
      expect(
          _titolo('Piero vuole dare comandi al tuo computer'), findsOneWidget);
    });
  });

  group('collegato', () {
    _prova('chi è, da quanto, e come si ferma', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      expect(
          find.text(
              'ID \u2066351\u00a0906\u00a0284\u2069, da meno di un minuto'),
          findsOneWidget);
      cmRiposa = false;
      await secondi(t, 130);
      expect(find.text('ID \u2066351\u00a0906\u00a0284\u2069, da 2 minuti'),
          findsOneWidget);
      _clicDaLontano();
      await premi(t, 'Scollega');
      expect(chiamate('cmClose'), isEmpty);
      finto.fissi['cmGetClickTime'] = (_) => Future<double>.value(0);
      await premi(t, 'Scollega');
      expect(chiamate('cmClose'), ['cmCloseConnection $id']);
      expect([quanto(59), quanto(60), quanto(3599), quanto(3600 * 5 + 720)],
          ['meno di un minuto', '1 minuto', '59 minuti', '5 h 12 min']);
    });

    _prova('riprende il controllo chi ha scambiato i lati', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t,
          collegamento('schermo', dentro: true, altro: {'from_switch': true}));
      await _pronta(t);
      await premi(t, 'Riprendi il controllo');
      expect(chiamate('cmSwitchBack'), ['cmSwitchBack $id']);
      expect(find.text('Ora sei di nuovo tu a controllare'), findsOneWidget);
      await secondi(t, 3);
    });

    _prova('concede i permessi di amministratore', (t) async {
      await apriRicevuta(t);
      fisso('cmCanElevate', true);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      expect(find.text('Concedi'), findsNothing);
      _model.setShowElevation(true);
      await gira(t);
      await premi(t, 'Concedi');
      expect(chiamate('cmElevate'), ['cmElevatePortable $id']);
      expect(find.text('Concedi'), findsNothing);
      await secondi(t, 3);
    });

    _prova('la rete dice dove arriva anche dopo', (t) async {
      await apriRicevuta(t);
      await arriva(t, collegamento('tunnel', dentro: true));
      expect(find.textContaining('porta 5432'), findsOneWidget);
      expect(find.textContaining('premi Scollega'), findsOneWidget);
    });
  });

  group('più persone', () {
    _prova('chi chiede passa davanti e un messaggio non lo sposta', (t) async {
      await apriRicevuta(t);
      final a =
          await arriva(t, collegamento('schermo', nome: 'Anna', dentro: true));
      final m = await arriva(t, collegamento('file'));
      expect(_model.davanti?.id, m);
      expect(find.text('Anna, schermo'), findsOneWidget);
      expect(find.text('Marco, file'), findsOneWidget);
      expect(find.bySemanticsLabel('Marco, file. Richiesta di collegamento'),
          findsOneWidget);
      await scrive(t, a, 'Ci sei?');
      expect(_model.davanti?.id, m);
      expect(find.text('Accetta'), findsOneWidget);
      expect(gFFI.chatModel.isShowCMSidePage, isFalse);
      expect(_chi(a).unreadChatMessageCount.value, 1);
      expect(find.bySemanticsLabel('Anna, schermo. Messaggi da leggere: 1'),
          findsOneWidget);
      // quanti sono sta sull'icona, e non copre il nome
      _chi(a).unreadChatMessageCount.value = 12;
      await gira(t);
      expect(t.getRect(find.byType(Conta)).right,
          lessThanOrEqualTo(t.getRect(find.text('Anna, schermo')).left));
      // andando a vedere i messaggi si aprono
      await premi(t, 'Anna, schermo');
      await gira(t);
      expect(gFFI.chatModel.isShowCMSidePage, isTrue);
      expect(find.text('Ci sei?'), findsOneWidget);
      expect(_chi(a).unreadChatMessageCount.value, 0);
    });

    _prova('un clic di troppo su Accetta o Rifiuta non scollega nessuno',
        (t) async {
      for (final (pulsante, chiamata) in const [
        ('Accetta', 'cmLoginRes'),
        ('Rifiuta', 'cmClose')
      ]) {
        await apriRicevuta(t);
        await arriva(t, collegamento('schermo', nome: 'Anna', dentro: true));
        final id = await arriva(t, collegamento('schermo'));
        await _pronta(t);
        finto.chiamate.clear();
        final punto = t.getCenter(find.text(pulsante));
        await t.tapAt(punto, kind: PointerDeviceKind.mouse);
        // il tempo che serve per sapere chi l'ha fatto
        await t.pump(const Duration(milliseconds: 150));
        await t.pump();
        expect(chiamate(chiamata), hasLength(1));
        if (pulsante == 'Rifiuta') await seNeVa(t, id);
        await t.tapAt(punto, kind: PointerDeviceKind.mouse);
        await gira(t);
        expect(chiamate('cmClose'), hasLength(pulsante == 'Rifiuta' ? 1 : 0));
      }
    });

    _prova('quella aperta da chi è davanti risponde subito', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      await arriva(t, collegamento('file', nome: 'Anna', dentro: true));
      await _pronta(t);
      final sua = find.byWidgetPredicate(
          (w) => w is Tocco && (w.dire ?? '').startsWith('Marco'));
      await t.tapAt(t.getCenter(sua.first), kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 150));
      expect(gFFI.serverModel.davanti?.id, id);
      await t.tapAt(t.getCenter(find.text('Scollega')),
          kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 150));
      await gira(t);
      expect(chiamate('cmClose'), ['cmCloseConnection $id']);
    });

    _prova('se i nomi non ci stanno, i messaggi non coprono le icone',
        (t) async {
      await apriRicevuta(t);
      for (final tipo in const ['schermo', 'file', 'term', 'cam']) {
        final c = await arriva(t, collegamento(tipo, dentro: true));
        _chi(c).unreadChatMessageCount.value = 12;
      }
      await gira(t);
      Rect dove(Element e) => t.getRect(find.byElementPredicate((x) => x == e));
      final numeri = find.byType(Conta).evaluate().map(dove).toList();
      final icone = find
          .byWidgetPredicate((w) => w is Icona && w.lato == 17)
          .evaluate()
          .map(dove);
      expect(icone, isNotEmpty);
      for (final icona in icone) {
        expect(numeri.where((n) => n.overlaps(icona)), isEmpty);
      }
    });

    _prova('Scollega tutti lo chiede, e lascia chi sta chiedendo', (t) async {
      await apriRicevuta(t);
      final a = await arriva(t, collegamento('schermo', dentro: true));
      expect(find.text('Scollega tutti'), findsNothing);
      final b = await arriva(t, collegamento('file', dentro: true));
      await arriva(t, collegamento('term', nome: 'Piero'));
      _model.jumpTo(b);
      _model.tabController.jumpToByKey('$b');
      await _pronta(t);
      await premi(t, 'Scollega tutti');
      expect(find.text('Scollegare tutti?'), findsOneWidget);
      // Invio non risponde per chi è davanti, Esc annulla
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await gira(t);
      expect(find.text('Scollegare tutti?'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await gira(t);
      expect(find.text('Scollegare tutti?'), findsNothing);
      expect(chiamate('cmClose'), isEmpty);

      await premi(t, 'Scollega tutti');
      await premi(t, 'Chiedilo ogni volta');
      await premi(t, find.text('Scollega tutti').last);
      expect(chiamate('cmClose'),
          ['cmCloseConnection $a', 'cmCloseConnection $b']);
      expect(finto.opzioni['enable-confirm-closing-tabs'], 'N');

      // la volta dopo non chiede più
      addTearDown(() => finto.opzioni.remove('enable-confirm-closing-tabs'));
      finto.chiamate.clear();
      await premi(t, 'Scollega tutti');
      expect(find.text('Scollegare tutti?'), findsNothing);
      expect(chiamate('cmClose'), hasLength(2));
    });

    _prova('quelle che non ci stanno sono in un menu', (t) async {
      await apriRicevuta(t);
      await stati['nove']!(t);
      _model.clients[6].unreadChatMessageCount.value = 3;
      await gira(t);
      // quante, lo decide quanto è larga
      await premi(t, find.textContaining(RegExp(r'^\+[45]$')));
      expect(find.text('Messaggi da leggere: 3'), findsOneWidget);
      await premi(t, 'Persona 5, file');
      expect(_model.davanti?.name, 'Persona 5');
    });
  });

  group('chat', () {
    _prova('si apre con un messaggio e si chiude', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      expect(find.byType(Interruttore), findsWidgets);
      await scrive(t, id, 'Guarda qui');
      expect(find.text('Guarda qui'), findsOneWidget);
      expect(find.byType(Interruttore), findsNothing);
      expect(find.text('Scollega').hitTestable(), findsOneWidget);
      await premi(t, find.bySemanticsLabel('Chiudi la chat').first);
      expect(find.text('Guarda qui'), findsNothing);
      expect(find.byType(Interruttore), findsWidgets);
      await premi(t, find.widgetWithText(Pulsante, 'Chat'));
      expect(find.text('Guarda qui'), findsOneWidget);
    });

    _prova('si risponde, e da lontano non si scrive da qui', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      await _pronta(t);
      await premi(t, find.widgetWithText(Pulsante, 'Chat'));
      _clicDaLontano();
      Future<void> manda() async {
        await t.enterText(find.byType(TextField), 'Va bene');
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await gira(t);
      }

      await manda();
      expect(chiamate('cmSendChat'), isEmpty);
      finto.fissi['cmGetClickTime'] = (_) => Future<double>.value(0);
      await manda();
      expect(chiamate('cmSendChat'), ['cmSendChat $id Va bene']);
      expect(find.text('Va bene'), findsOneWidget);
    });

    _prova('non c\'è per file, terminale e rete', (t) async {
      await apriRicevuta(t);
      for (final tipo in ['file', 'term', 'tunnel']) {
        final id = await arriva(t, collegamento(tipo, dentro: true));
        expect(find.widgetWithText(Pulsante, 'Chat'), findsNothing);
        await seNeVa(t, id);
      }
    });
  });

  group('chiamata', () {
    _prova('passa davanti, si risponde o no', (t) async {
      await apriRicevuta(t);
      final c = collegamento('schermo', dentro: true);
      await arriva(t, c);
      await arriva(t, collegamento('file', nome: 'Anna', dentro: true));
      await chiama(t, c, arriva: true);
      expect(_model.davanti?.id, c['id']);
      expect(find.text('Marco ti sta chiamando'), findsOneWidget);
      _clicDaLontano();
      await premi(t, 'Rispondi');
      expect(chiamate('cmHandle'), isEmpty);
      finto.fissi['cmGetClickTime'] = (_) => Future<double>.value(0);
      await premi(t, 'Rispondi');
      await premi(t, 'No');
      expect(chiamate('cmHandle'), [
        'cmHandleIncomingVoiceCall ${c['id']} true',
        'cmHandleIncomingVoiceCall ${c['id']} false'
      ]);
    });

    _prova('in corso si sceglie il microfono e si riaggancia', (t) async {
      await apriRicevuta(t);
      fisso('mainGetSoundInputs',
          (_) => Future.value(['Microfono integrato', 'Cuffie di Giulia']));
      fisso('getVoiceCallInputDevice',
          (_) => Future.value('Microfono integrato'));
      final c = collegamento('schermo', dentro: true);
      await arriva(t, c);
      await chiama(t, c, inCorso: true);
      expect(find.text('In chiamata'), findsOneWidget);
      await premi(t, 'Microfono integrato');
      await premi(t, 'Cuffie di Giulia');
      expect(chiamate('setVoiceCallInputDevice'),
          ['setVoiceCallInputDevice true Cuffie di Giulia']);
      expect(find.text('Cuffie di Giulia'), findsOneWidget);
      await premi(t, 'Riaggancia');
      expect(chiamate('cmCloseVoice'), ['cmCloseVoiceCall ${c['id']}']);
      await chiama(t, c);
      expect(find.text('In chiamata'), findsNothing);
    });

    _prova('lo dice se non c\'è un microfono', (t) async {
      await apriRicevuta(t);
      await stati['chiamata-chat']!(t);
      expect(find.text("Non c'è nessun microfono."), findsOneWidget);
    });
  });

  group('file', () {
    _prova('si vede quello che succede', (t) async {
      await apriRicevuta(t, misura: const Size(380, 900));
      final id = await arriva(t, collegamento('file', dentro: true));
      expect(find.text('Nessun trasferimento in corso'), findsOneWidget);
      tocca(id, registro);
      Map<String, dynamic> uno(int i, Map<String, dynamic> altro) => {
            'transfer': {
              'id': i,
              'dataSource': 'C:\\Giulia\\Documento $i.txt',
              'isRemote': false,
              'totalSize': 900,
              ...altro
            }
          };
      tocca(id, [
        uno(5, {'error': 'Permission denied'}),
        uno(6, {'cancel': true}),
        uno(7, {}),
        {
          'rename': {'path': 'C:\\Giulia\\Vecchio.txt', 'newName': 'Nuovo.txt'}
        }
      ]);
      await gira(t);
      final scritte = [
        for (final w in t.widgetList<Text>(find.descendant(
            of: find.byType(Registro), matching: find.byType(Text))))
          w.data!.replaceAll(RegExp('[\u2066\u2069]'), '')
      ];
      // dal più recente: i nomi sono quelli dei file, non i percorsi
      expect(scritte.first, 'Nuovo.txt');
      expect(
          scritte,
          containsAll([
            'Rinominato da Marco',
            'Prima si chiamava Vecchio.txt',
            'Documento 5.txt',
            'Listino primavera.pdf',
            'Mandato da Marco, 2,4\u00a0MB',
            'Foto vetrina.zip',
            'Marco lo sta copiando, 62%'
          ]));
      expect(
          scritte.where((s) => s.contains('Permission denied')), hasLength(1));
      expect(peso(1), '\u20661\u00a0B\u2069');
      expect(peso(5.5 * 1024 * 1024 * 1024), '\u20665,5\u00a0GB\u2069');

      // quello che resta a metà lo si sa anche dopo
      await seNeVa(t, id, resta: true);
      expect(find.text('Marco lo sta copiando, 62%'), findsNothing);
      expect(find.textContaining('Non finito, 62%, '), findsOneWidget);

      // e di chi va via senza aver toccato niente non c'è da dire altro
      final b =
          await arriva(t, collegamento('file', nome: 'Anna', dentro: true));
      expect(find.text('Nessun trasferimento in corso'), findsOneWidget);
      await seNeVa(t, b, resta: true);
      expect(find.text('Nessun trasferimento in corso'), findsNothing);
    });

    _prova('si contano finché non si guardano', (t) async {
      await apriRicevuta(t);
      final f = await arriva(t, collegamento('file', dentro: true));
      final s = await arriva(t, collegamento('schermo', dentro: true));
      tocca(f, registro);
      await gira(t);
      expect(_chi(f).unreadChatMessageCount.value, registro.length);
      await premi(t, 'Marco, file');
      expect(_chi(f).unreadChatMessageCount.value, 0);
      expect(gFFI.chatModel.isShowCMSidePage, isFalse);
      tocca(f, registro);
      await gira(t);
      expect(_chi(f).unreadChatMessageCount.value, 0);
      expect(_chi(s).unreadChatMessageCount.value, 0);
    });
  });

  group('fine', () {
    _prova('lo dice prima di chiudere', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      await seNeVa(t, id);
      expect(find.text('Collegamento chiuso'), findsOneWidget);
      expect(_titolo('Il collegamento con Marco è finito'), findsOneWidget);
      expect(find.text('Ora qui non è collegato nessuno.'), findsOneWidget);
      expect(comandi, isNot(contains('close')));
      await premi(t, 'Chiudi');
      expect(comandi, contains('close'));
    });

    for (final (nome, rifiuta) in [('rifiutata', true), ('annullata', false)]) {
      _prova('richiesta $nome', (t) async {
        await apriRicevuta(t);
        final id = await arriva(t, collegamento('schermo'));
        if (rifiuta) await premi(t, 'Rifiuta');
        await seNeVa(t, id);
        expect(find.text('Richiesta $nome'), findsOneWidget);
        expect(find.text('Marco non ha avuto accesso al tuo computer.'),
            findsOneWidget);
      });
    }

    _prova('con la finestra nascosta si chiude e basta', (t) async {
      await apriRicevuta(t);
      _model.hideCm = true;
      addTearDown(() => _model.hideCm = false);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      await secondi(t, 5);
      expect(cmStretta.value, isFalse);
      await seNeVa(t, id);
      expect(_model.ultimo, isNull);
      expect(comandi, contains('close'));
    });

    _prova('i messaggi restano da leggere finché non si chiude', (t) async {
      await apriRicevuta(t);
      final id = await arriva(t, collegamento('schermo', dentro: true));
      await scrive(t, id, 'Ho finito');
      await seNeVa(t, id, resta: true);
      expect(find.text('Ho finito'), findsOneWidget);
      // non c'è più a chi scrivere
      expect(find.byType(TextField), findsNothing);
      await premi(t, 'Chiudi');
      expect(chiamate('cmRemove'), ['cmRemoveDisconnectedConnection $id']);
      expect(comandi, contains('close'));
    });
  });

  group('striscia', () {
    Future<int> dentro(WidgetTester t) async {
      await apriRicevuta(t);
      return arriva(t, collegamento('schermo', dentro: true));
    }

    /// Dopo tre secondi, da sola. Su Linux va a icona, o si terrebbe la
    /// tastiera: lì diventa una striscia solo se lo si chiede.
    Future<void> siRiduce(WidgetTester t) async {
      comandi.clear();
      await secondi(t, 4);
      if (isLinux) {
        expect(comandi, ['minimize']);
        expect(cmStretta.value, isFalse);
        // riaperta da chi è davanti, resta aperta
        await secondi(t, 8);
        expect(comandi, ['minimize']);
        await premi(t, find.bySemanticsLabel('Riduci a una striscia').first);
        cmRiposa = true;
      }
      expect(cmStretta.value, isTrue);
    }

    _prova('due o tre clic per ridurla non scollegano nessuno', (t) async {
      await dentro(t);
      await siRiduce(t);
      await premi(t, find.bySemanticsLabel('Apri i dettagli').first,
          resta: true);
      await t.pump(const Duration(seconds: 1));
      final punto =
          t.getCenter(find.bySemanticsLabel('Riduci a una striscia').first);
      // il mouse resta fermo, la finestra no
      final schermo = finestra.topLeft + punto;
      finto.chiamate.clear();
      for (var i = 0; i < 3; i++) {
        await t.tapAt(schermo - finestra.topLeft,
            kind: PointerDeviceKind.mouse);
        await t.pump(const Duration(milliseconds: 260));
        expect(cmStretta.value, isTrue);
      }
      await gira(t);
      expect(chiamate('cmClose'), isEmpty);
      expect(cmStretta.value, isTrue);
    });

    _prova('si legge il nome di chi è collegato, in ogni lingua', (t) async {
      addTearDown(() => Finto.lingua = 'it');
      for (final f in Directory('../src/lang').listSync()) {
        final nome = f.uri.pathSegments.last;
        if (!nome.endsWith('.rs') || nome == 'template.rs') continue;
        Finto.lingua = nome.replaceFirst('.rs', '');
        await apriRicevuta(t);
        await arriva(
            t, collegamento('schermo', nome: 'Marco Rossi', dentro: true));
        cmRiduci();
        await gira(t, 10);
        final frase = Finto.traduci('{Marco Rossi} is connected');
        final riga = t.renderObject<RenderParagraph>(find.descendant(
            of: find.text(frase), matching: find.byType(RichText)));
        expect(riga.didExceedMaxLines, isFalse,
            reason: '${Finto.lingua}: $frase');
      }
    });

    _prova('finché la finestra è alta non si vede la striscia', (t) async {
      await dentro(t);
      cmStretta.value = true; // la misura nuova arriva dopo
      await t.pump();
      expect(find.bySemanticsLabel('Apri i dettagli'), findsNothing);
      expect(find.bySemanticsLabel('Riduci a una striscia'), findsWidgets);
      cmStretta.value = false;
    });

    _prova('un menu rimasto aperto non la copre', (t) async {
      await apriRicevuta(t);
      await stati['chiamata']!(t);
      await premi(t, find.byType(Tendina<String>));
      expect(find.text('Microfono integrato'), findsOneWidget);
      await siRiduce(t);
      expect(find.text('Microfono integrato'), findsNothing);
    });

    _prova('da sola dopo tre secondi, e dice chi è collegato', (t) async {
      final id = await dentro(t);
      final angolo = finestra.topRight;
      await secondi(t, 2);
      expect(cmStretta.value, isFalse);
      await siRiduce(t);
      expect(finestra.size, kConnectionManagerStripSize);
      // sotto ai pulsanti delle finestre a tutto schermo
      expect(finestra.topRight, angolo + const Offset(0, 44));
      expect(find.text('Marco è in collegamento'), findsOneWidget);
      expect(find.text('Da meno di un minuto'), findsOneWidget);
      expect(find.text('Mouse e tastiera'), findsNothing);
      _clicDaLontano();
      await premi(t, 'Scollega');
      expect(chiamate('cmClose'), isEmpty);
      finto.fissi['cmGetClickTime'] = (_) => Future<double>.value(0);
      await premi(t, 'Scollega');
      expect(chiamate('cmClose'), ['cmCloseConnection $id']);
      await seNeVa(t, id);
      expect(find.text('Il collegamento con Marco è finito'), findsOneWidget);
      await premi(t, 'Chiudi');
      expect(comandi, contains('close'));
    });

    _prova('non mentre la si usa o c\'è da rispondere', (t) async {
      final id = await dentro(t);
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(100, 100));
      await mouse.moveTo(const Offset(120, 120));
      await secondi(t, 6);
      expect(cmStretta.value, isFalse, reason: 'il mouse è sulla finestra');
      await mouse.removePointer();
      await scrive(t, id, 'Ciao');
      await secondi(t, 6);
      expect(cmStretta.value, isFalse, reason: 'la chat è aperta');
      await premi(t, find.widgetWithText(Pulsante, 'Chat'));
      final altro = await arriva(t, collegamento('file', nome: 'Anna'));
      await secondi(t, 6);
      expect(cmStretta.value, isFalse, reason: 'Anna aspetta una risposta');
      await seNeVa(t, altro);
      final c = {...collegamento('schermo', dentro: true), 'id': id};
      await chiama(t, c, arriva: true);
      await secondi(t, 6);
      expect(cmStretta.value, isFalse, reason: 'il telefono sta suonando');
      await chiama(t, c, inCorso: true);
      stateGlobal.setMinimized(true);
      addTearDown(() => stateGlobal.setMinimized(false));
      await secondi(t, 6);
      expect(cmStretta.value, isFalse, reason: 'è ridotta a icona');
      stateGlobal.setMinimized(false);
      await siRiduce(t);
    });

    _prova('chi chiede la fa tornare grande, e poi si riduce di nuovo',
        (t) async {
      await dentro(t);
      await siRiduce(t);
      final prima = finestra.topRight;
      final altro = await arriva(t, collegamento('file', nome: 'Anna'));
      expect(finestra.size, kConnectionManagerWindowSize);
      expect(finestra.topRight, prima);
      await _pronta(t);
      await premi(t, 'Accetta');
      await siRiduce(t);
      expect(finestra.size, kConnectionManagerStripSize);
      expect(find.text('Collegamenti attivi: 2'), findsOneWidget);
      await premi(t, 'Scollega tutti');
      expect(chiamate('cmClose'), hasLength(2));
      expect(chiamate('cmClose'), contains('cmCloseConnection $altro'));
    });

    _prova('aperta da chi è davanti resta aperta', (t) async {
      await dentro(t);
      await premi(t, find.bySemanticsLabel('Riduci a una striscia').first);
      expect(finestra.size, kConnectionManagerStripSize);
      await premi(t, find.bySemanticsLabel('Apri i dettagli').first);
      expect(finestra.size, kConnectionManagerWindowSize);
      await secondi(t, 8);
      expect(cmStretta.value, isFalse);
      expect(find.text('Mouse e tastiera'), findsOneWidget);
    });

    _prova('torna grande anche se è a icona, o piccola per sbaglio', (t) async {
      await dentro(t);
      await secondi(t, 4);
      stateGlobal.setMinimized(true);
      addTearDown(() => stateGlobal.setMinimized(false));
      await arriva(t, collegamento('file', nome: 'Anna'));
      expect(comandi, contains('restore'));
      expect(finestra.size, kConnectionManagerWindowSize);
      stateGlobal.setMinimized(false);

      await misuraCm(kConnectionManagerStripSize);
      await gira(t);
      expect(cmStretta.value, isFalse);
      await premi(t, find.bySemanticsLabel('Apri i dettagli').first);
      expect(finestra.size, kConnectionManagerWindowSize);
      expect(find.text('Accetta'), findsOneWidget);
    });

    _prova('ridà la tastiera a chi stava scrivendo altrove', (t) async {
      await apriRicevuta(t);
      tastiera = 77;
      await secondi(t, 1);
      tastiera = 0; // comparendo se la prende
      await arriva(t, collegamento('schermo', dentro: true));
      await siRiduce(t);
      // sul Mac non si può
      expect(ridata, isWindows ? [77] : isEmpty);

      // se intanto si è passati a un altro programma non la tocca
      ridata.clear();
      await premi(t, find.bySemanticsLabel('Apri i dettagli').first);
      tastiera = 88;
      await premi(t, find.bySemanticsLabel('Riduci a una striscia').first);
      expect(cmStretta.value, isTrue);
      expect(ridata, isEmpty);
    });

    _prova('dalla striscia si va alla chat', (t) async {
      final id = await dentro(t);
      await siRiduce(t);
      _chi(id).unreadChatMessageCount.value = 2;
      await gira(t);
      expect(find.text('2'), findsOneWidget);
      await premi(
          t, find.bySemanticsLabel('Chat. Messaggi da leggere: 2').first);
      expect(finestra.size, kConnectionManagerWindowSize);
      expect(gFFI.chatModel.isShowCMSidePage, isTrue);
      expect(_chi(id).unreadChatMessageCount.value, 0);
    });
  });

  group('misure', () {
    for (final MapEntry(key: nome, value: fai) in stati.entries) {
      _prova(nome, (t) async {
        for (final (misura, chiaro, daDestra, parole) in [
          (kConnectionManagerWindowSize, false, false, false),
          (kConnectionManagerWindowSize, true, true, false),
          (const Size(380, 480), false, false, false),
          (const Size(380, 416), true, false, false),
          (kConnectionManagerWindowSize, false, false, true),
          (const Size(380, 480), false, true, true)
        ]) {
          Finto.parole = parole;
          await apriRicevuta(t,
              misura: misura, chiaro: chiaro, daDestra: daDestra);
          await fai(t);
          await gira(t);
          final come = '$nome a $misura'
              '${chiaro ? ' chiara' : ''}${daDestra ? ' da destra' : ''}'
              '${parole ? ' con parole lunghe' : ''}';
          expect(t.takeException(), isNull, reason: come);
          // i pulsanti che decidono si vedono sempre, senza scorrere
          if (nome == 'domanda') continue;
          final chi = _model.davanti ?? _model.ultimo!;
          for (final testo in [
            if (chi.disconnected)
              'Close'
            else if (chi.authorized)
              'Disconnect'
            else ...['Decline', if (nome != 'password') 'Accept'],
            if (chi.incomingVoiceCall) 'Answer'
          ]) {
            expect(
                find
                    .widgetWithText(Pulsante, translate(testo))
                    .hitTestable(at: const Alignment(0, .9)),
                findsOneWidget,
                reason: '$testo, $come');
          }
        }
      });
    }
  });
}
