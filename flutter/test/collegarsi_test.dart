import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/piano.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/collegarsi.dart';
import 'package:flutter_hbb/desktop/casa/computer.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/pannello.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/pages/remote_page.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/widgets/kb_layout_type_chooser.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart'
    hide isLinux, isMacOS, isWindows;
import 'package:get/get.dart';

import 'casa_test.dart' show server, tagliate;
import 'collegata.dart';
import 'finto.dart';

// CondividOS: quello che si vede mentre ci si collega. A ogni messaggio del
// nucleo il suo pannello, e ogni pulsante fa quello che dice.

const id = '905771320', altro = '311902458';
const idScritto = '905\u00a0771\u00a0320';

void msg(String tipo,
        {String titolo = '',
        String testo = '',
        String link = '',
        bool riprova = false,
        String a = id}) =>
    manda(a, 'msgbox', {
      'type': tipo,
      'title': titolo,
      'text': testo,
      'link': link,
      'hasRetry': '$riprova'
    });

void rete(String testo, {bool riprova = false}) =>
    msg('error', titolo: 'Connection Error', testo: testo, riprova: riprova);

void accesso(String testo, [String link = '']) =>
    msg('error', titolo: 'Login Error', testo: testo, link: link);

/// Ci si collega e si vede l'altro schermo.
Future<void> dentro(WidgetTester t,
    {bool diretto = true, String chi = id}) async {
  await collegato(t, chi, diretto: diretto);
  msg('success',
      titolo: 'Successful', testo: 'Connected, waiting for image...', a: chi);
  await gira(t, 2);
  await immagine(t, chi);
}

/// Un mouse, con la finestra davanti: sul Mac se no non si scrive.
Future<TestGesture> conIlMouse(WidgetTester t) async {
  stateGlobal.isFocused.value = true;
  addTearDown(() => stateGlobal.isFocused.value = false);
  final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  return mouse;
}

/// Il computer a cui si scrive, se è la sua immagine ad avere la tastiera.
String? siScriveA() => FocusManager.instance.primaryFocus?.context
    ?.findAncestorWidgetOfExactType<RemotePage>()
    ?.id;

/// Con quali argomenti si è chiamata una funzione del nucleo.
List<Map<String, dynamic>> chiamate(String nome) => [
      for (final (n, a) in finto.chiamate)
        if (n == nome) a
    ];

List<String> schede() =>
    [for (final s in Get.find<DesktopTabController>().state.value.tabs) s.key];

Finder nelPannello(Finder cosa) =>
    find.descendant(of: find.byType(Finestrella), matching: cosa);

Future<void> premi(WidgetTester t, String testo) async {
  await t.tap(find.text(testo).last, kind: PointerDeviceKind.mouse);
  await gira(t);
}

Future<void> tasto(WidgetTester t, LogicalKeyboardKey k) async {
  await t.sendKeyEvent(k);
  await gira(t);
}

void nota() {
  finto.opzioni['allow-ask-for-note'] = 'Y';
  finto.fissi
    ..['sessionGetAuditServerSync'] = 'https://conti.example.com'
    ..['sessionGetAuditGuid'] = 'guid-1'
    ..['willSessionCloseCloseSession'] = true
    ..['mainGetApiServer'] = Future.value('https://conti.example.com');
  server((_) => {});
}

/// Quello che si è lasciato scritto sul server.
List<String> note() => [
      for (final a in chiamate('mainHttpRequest'))
        if (a['method'] == 'put') jsonDecode(a['body'])['note']
    ];

final aperti = <String>[];

// cosa succede premendo
void chiude() => expect(schede(), isEmpty);
void riprova() {
  expect(chiamate('sessionReconnect').single['forceRelay'], isFalse);
  expect(find.text('Lo sto cercando'), findsOneWidget);
}

void dalServer() {
  expect(chiamate('sessionReconnect').single['forceRelay'], isTrue);
  expect(find.text('Lo sto cercando'), findsOneWidget);
}

const sessioni = [
  {'sid': '1', 'name': 'Console: laura (running)'},
  {'sid': '2', 'name': 'RDP: marco'},
  {'sid': '3', 'name': 'RDP: giulia'}
];

typedef Caso = (
  Future<void> Function(WidgetTester t),
  List<String> siLegge,
  Map<String, VoidCallback> pulsanti
);

/// Come arriva, cosa si legge e cosa fa ogni pulsante.
final casi = <String, Caso>{
  'lo cerca': (
    (t) async {},
    ['Ufficio-Reception', 'ID $idScritto', 'Lo sto cercando'],
    {'Annulla': chiude}
  ),
  'password': (
    (t) async => msg('input-password', titolo: 'Password Required'),
    ['Password', "È quella di CondividOS: chi è lì la legge sotto il suo ID."],
    {
      'Annulla': chiude,
      'Chiedi il permesso': () =>
          expect(find.textContaining('deve premere Accetta'), findsOneWidget),
      'Entra': () {
        expect(find.text('Manca la password'), findsOneWidget);
        expect(chiamate('sessionLogin'), isEmpty);
      }
    }
  ),
  'password sbagliata': (
    (t) async => msg('re-input-password',
        titolo: 'Wrong Password', testo: 'Do you want to enter again?'),
    ['Non è la password giusta. Controlla e riprova.'],
    {'Annulla': chiude}
  ),
  'codice': (
    (t) async => msg('input-2fa', titolo: '2FA Required'),
    [
      'Codice di verifica',
      'Sono 6 cifre: le ha sul telefono chi gestisce quel computer.',
      'Non chiederlo più su questo computer'
    ],
    {
      'Annulla': chiude,
      'Entra': () => expect(find.text('Manca il codice'), findsOneWidget)
    }
  ),
  'codice sbagliato': (
    (t) async => msg('input-2fa', titolo: 'Wrong 2FA Code'),
    ['Il codice non è giusto, oppure è scaduto. Riprova.'],
    {'Annulla': chiude}
  ),
  'si aspetta chi è lì': (
    (t) async => msg('wait-remote-accept-nook',
        titolo: 'Prompt',
        testo:
            'Please wait for the remote side to accept your session request...'),
    [
      "La tua richiesta è comparsa sull'altro computer: chi è lì deve premere Accetta."
    ],
    {
      'Annulla': chiude,
      'Ho la password': () => expect(find.text('Password'), findsOneWidget)
    }
  ),
  'rifiutato': (
    (t) async => rete('Closed manually by the peer'),
    ['Ufficio-Reception', 'Chi è lì non ha accettato.'],
    {'Chiudi': chiude, 'Chiedi di nuovo': riprova}
  ),
  'spento': (
    (t) async => rete('Remote desktop is offline'),
    ["È spento, senza Internet o con l'app chiusa."],
    {
      'Chiudi': chiude,
      'Riprova': riprova,
      // il pannello resta: ci mette un po' ad accendersi
      'Accendilo dalla rete': () {
        expect(chiamate('mainWol').single['id'], id);
        expect(find.text('Riprova'), findsOneWidget);
      }
    }
  ),
  'un ID che non esiste': (
    (t) async => rete('ID does not exist'),
    [
      'Nessun computer ha questo ID',
      idScritto,
      'Ricontrolla i numeri con chi te li ha dati, poi riprova.'
    ],
    {
      'Correggi': () {
        chiude();
        expect(aperti, contains(kWindowMainWindowOnTop));
      }
    }
  ),
  'ID non autorizzato': (
    (t) async => accesso('Your ID is blocked by the peer'),
    ['Ufficio-Reception'],
    {'Chiudi': chiude}
  ),
  'troppi tentativi': (
    (t) async => accesso('Please try 1 minute later'),
    ['Troppi tentativi sbagliati. Riprova tra un minuto.'],
    {'Chiudi': chiude}
  ),
  'non protetto': (
    (t) async => msg('insecure-connection-nocancel-hasclose',
        titolo: 'Warning', testo: 'x'),
    [
      'Collegamento non protetto',
      'Non riesco a verificare che nessuno possa leggerlo.',
      'Riprova tra poco: se continua, meglio non entrare.'
    ],
    {
      'Entra lo stesso': () {
        final a = chiamate('sessionSetCommon').single;
        expect((a['key'], a['value']), ('continue-insecure-connection', 'Y'));
        expect(schede(), [id]);
      },
      'Chiudi': () {
        final a = chiamate('sessionSetCommon').single;
        expect((a['key'], a['value']), ('continue-insecure-connection', 'N'));
        chiude();
      }
    }
  ),
  'più persone al lavoro': (
    (t) async {
      await collegato(t, id);
      manda(id, 'set_multiple_windows_session',
          {'windows_sessions': jsonEncode(sessioni)});
    },
    [
      'Ci sono più persone al lavoro su questo computer. Quale schermo vuoi vedere?',
      'laura',
      'Davanti al computer',
      'marco',
      'Da lontano, con Desktop remoto'
    ],
    {
      'Annulla': chiude,
      'giulia': () {
        expect(chiamate('sessionSendSelectedSessionId').single['sid'], '3');
        expect(find.text('Collegato'), findsOneWidget);
      }
    }
  ),
  'minuti finiti': (
    (t) async {
      await dentro(t);
      rete('Closed manually by web console');
    },
    [
      'Per oggi hai finito i minuti',
      'Domani ne hai altri 15. Con il piano Pro ti colleghi quando vuoi, senza limiti.'
    ],
    {
      'Chiudi': chiude,
      'Passa a Pro': () => expect(aperti, ['https://condividos.com/area.html'])
    }
  ),
  'caduto': (
    (t) async {
      await dentro(t);
      rete('Timeout', riprova: true);
    },
    ['Collegamento interrotto', 'Riprovo tra 1\u00a0s.'],
    {'Chiudi': chiude, 'Riprova ora': riprova, 'Passa dal server': dalServer}
  ),
  'chi è lì ha chiuso': (
    (t) async {
      await dentro(t);
      rete('Closed manually by the peer');
    },
    ['Chi è lì ha chiuso il collegamento'],
    {'Chiudi': chiude, 'Ricollegati': riprova}
  ),
  'forse dal server sì': (
    (t) async => msg('relay-hint2',
        titolo: 'Connection Error', testo: 'deadline has elapsed'),
    ['Non riesco a collegarmi'],
    {'Chiudi': chiude, 'Riprova': riprova, 'Passa dal server': dalServer}
  ),
  // su Windows, se l'altro chiude l'app, il nucleo consiglia il server
  'dal server, ma prima andava': (
    (t) async {
      await dentro(t);
      msg('relay-hint',
          titolo: 'Connection Error',
          testo: 'Connection reset by peer (os error 104)');
    },
    ['Collegamento interrotto', 'Riprovo tra 1\u00a0s.'],
    {'Chiudi': chiude, 'Riprova ora': riprova, 'Passa dal server': dalServer}
  ),
  'si riavvia': (
    (t) async {
      await dentro(t);
      msg('restarting-show',
          titolo: 'Restarting remote device',
          testo: 'Connection in progress. Please wait.');
    },
    [
      'Ufficio-Reception si sta riavviando',
      'Mi ricollego da solo appena torna.'
    ],
    {'Chiudi': chiude}
  ),
  "l'immagine non arriva": (
    (t) async {
      await collegato(t, id);
      msg('success',
          titolo: 'Successful', testo: 'Connected, waiting for image...');
      await t.pump(const Duration(seconds: 3));
    },
    [
      "Collegato, aspetto l'immagine",
      "Se non arriva, l'altro schermo potrebbe essere spento."
    ],
    {'Chiudi': chiude}
  ),
  'nessuno schermo': (
    (t) async {
      await dentro(t);
      manda(id, 'sync_peer_info', {'displays': '[]'});
    },
    [
      'Ufficio-Reception',
      'Quel computer non ha più nessuno schermo collegato.'
    ],
    {'Chiudi': chiude}
  ),
  // un messaggio mai visto si legge lo stesso, e dove manda si può andare
  'un errore sconosciuto': (
    (t) async => accesso('Something new', 'https://example.com/aiuto'),
    ['Ufficio-Reception', 'Something new'],
    {
      'Chiudi': chiude,
      'Vai alla pagina': () => expect(aperti, ['https://example.com/aiuto'])
    }
  ),
  'un errore di rete sconosciuto': (
    (t) async => rete('Something new'),
    ['Non riesco a collegarmi', 'Something new'],
    {'Chiudi': chiude, 'Riprova': riprova}
  )
};

void main() {
  setUpAll(preparaFinto);
  // lo stesso sistema che vede il codice, dovunque girino le prove
  final sistema = TargetPlatformVariant.only(isWindows
      ? TargetPlatform.windows
      : isLinux
          ? TargetPlatform.linux
          : TargetPlatform.macOS);

  /// Una finestra che parte da zero, con il collegamento che si cerca.
  void prova(String nome, Future<void> Function(WidgetTester) fai,
          {Finestra finestra = Finestra.sessione,
          Size misura = const Size(1000, 700),
          bool daDestra = false,
          String di = id,
          VoidCallback? prima}) =>
      testWidgets(nome, (t) async {
        finto
          ..fissi.clear()
          ..fissi.addAll(fissi())
          ..opzioni.clear()
          ..chiamate.clear();
        finto.fissi
          ..['sessionGetRemember'] = ((_) => Future<bool?>.value(false))
          ..['sessionGetEnableTrustedDevices'] = true
          ..['mainGetLanPeers'] = ((_) => Future.value('[{"id":"$id"}]'));
        Finto.parole = false;
        gFFI.userModel.minutiFree.value = 15;
        minutiInFine.value = 0;
        aperti.clear();
        prima?.call();
        await apriCollegata(t, finestra, misura, id: di, daDestra: daDestra);
        for (final (canale, cosa) in [
          ('plugins.flutter.io/url_launcher', (Object? a) => (a as Map)['url']),
          ('mixin.one/flutter_multi_window_channel', null)
        ]) {
          t.binding.defaultBinaryMessenger
              .setMockMethodCallHandler(MethodChannel(canale), (c) async {
            aperti.add(cosa?.call(c.arguments) ?? c.method);
            return true;
          });
        }
        await fai(t);
        await chiudiCollegata(t);
      }, variant: sistema);

  for (final MapEntry(key: nome, value: (arriva, siLegge, pulsanti))
      in casi.entries) {
    for (final MapEntry(key: scritta, value: fatto) in pulsanti.entries) {
      prova('$nome: «$scritta»', (t) async {
        await arriva(t);
        await gira(t);
        for (final s in siLegge) {
          expect(nelPannello(find.text(s)), findsWidgets, reason: s);
        }
        await premi(t, scritta);
        fatto();
      });
    }

    for (final daDestra in [false, true]) {
      prova('$nome: ci sta in ogni finestra${daDestra ? ', da destra' : ''}',
          (t) async {
        await arriva(t);
        await gira(t);
        // le altre lingue hanno parole più lunghe
        for (final parole in [false, true]) {
          Finto.parole = parole;
          for (final misura in const [
            Size(1200, 760),
            Size(600, 600),
            Size(440, 520),
            Size(360, 520),
            Size(400, 330)
          ]) {
            t.view.physicalSize = misura * 2;
            await gira(t, 3);
            expect(t.takeException(), isNull, reason: '$misura');
            expect(tagliate(t), isEmpty, reason: '$misura');
            final finestra = Offset.zero & misura;
            for (final p in nelPannello(find.byType(Pulsante)).evaluate()) {
              final box = p.renderObject! as RenderBox;
              final r = box.localToGlobal(Offset.zero) & box.size;
              expect(finestra.expandToInclude(r), finestra,
                  reason: '$misura ${(p.widget as Pulsante).testo}');
            }
          }
        }
      }, daDestra: daDestra);
    }
  }

  prova('la password: Invio la manda, vuota non parte', (t) async {
    msg('input-password');
    await gira(t);
    // il cursore è già lì
    t.testTextInput.enterText(' k7m2xq ');
    await premi(t, 'Ricordala, se è quella fissa');
    expect(
        t.widget<EditableText>(find.byType(EditableText)).obscureText, isTrue);
    await t.tap(conAiuto('Mostra'), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(
        t.widget<EditableText>(find.byType(EditableText)).obscureText, isFalse);
    // e ci è rimasto
    await t.testTextInput.receiveAction(TextInputAction.done);
    await gira(t);
    final a = chiamate('sessionLogin').single;
    expect((a['password'], a['remember']), ('k7m2xq', true));
    expect(find.text('Sto entrando'), findsOneWidget);
  });

  prova('il codice: sei cifre, a gruppi di tre', (t) async {
    msg('input-2fa');
    await gira(t);
    final campo = find.byType(EditableText);
    await t.enterText(campo, '12a4');
    await premi(t, 'Entra');
    expect(find.textContaining('6 cifre'), findsOneWidget);
    expect(chiamate('sessionSend2Fa'), isEmpty);
    await t.enterText(campo, '1234567');
    await gira(t);
    expect(t.widget<EditableText>(campo).controller.text, '123 456');
    await premi(t, 'Non chiederlo più su questo computer');
    await premi(t, 'Entra');
    final a = chiamate('sessionSend2Fa').single;
    expect((a['code'], a['trustThisDevice']), ('123456', true));
  });

  prova("il codice: se l'altro non vuole ricordare, non si chiede", (t) async {
    msg('input-2fa');
    await gira(t);
    expect(find.byType(Casella), findsNothing);
  }, prima: () => finto.fissi['sessionGetEnableTrustedDevices'] = false);

  prova('chi ha chiesto il permesso non si vede più chiedere la password',
      (t) async {
    msg('input-password');
    await gira(t);
    await premi(t, 'Chiedi il permesso');
    msg('input-password');
    await gira(t);
    expect(find.byType(EditableText), findsNothing);
    await premi(t, 'Ho la password');
    expect(find.byType(EditableText), findsOneWidget);
  });

  prova('riprova da solo, ogni volta aspettando il doppio', (t) async {
    await dentro(t);
    for (final (i, secondi) in [1, 2, 4].indexed) {
      rete('Timeout', riprova: true);
      await t.pump();
      await t.pump();
      for (var s = secondi; s > 0; s--) {
        expect(find.text('Riprovo tra $s\u00a0s.'), findsOneWidget);
        expect(chiamate('sessionReconnect').length, i);
        await t.pump(const Duration(seconds: 1));
      }
      await gira(t);
      expect(find.text('Lo sto cercando'), findsOneWidget);
      expect(chiamate('sessionReconnect').length, i + 1);
    }
    // premendo, il conto non deve riprovare una seconda volta
    rete('Timeout', riprova: true);
    await gira(t);
    await premi(t, 'Riprova ora');
    await t.pump(const Duration(seconds: 10));
    expect(chiamate('sessionReconnect').length, 4);
    // e quando torna lo dice
    await dentro(t);
    expect(find.byType(Pannello), findsNothing);
    expect(find.text('Di nuovo collegato'), findsOneWidget);
  });

  prova('se manca la rete riprova finché torna', (t) async {
    await dentro(t);
    for (final s in [1, 2, 4]) {
      rete('Failed to connect to rendezvous server: Please try later');
      await t.pump();
      await t.pump();
      expect(find.text('Riprovo tra $s\u00a0s.'), findsOneWidget);
      expect(find.textContaining('Riprova più tardi'), findsNothing);
      await t.pump(Duration(seconds: s));
      await gira(t);
    }
    expect(chiamate('sessionReconnect'), hasLength(3));
  });

  prova('se manca la rete la prima volta lo dice, e aspetta', (t) async {
    rete('Failed to connect to rendezvous server: Please try later');
    await gira(t);
    expect(find.textContaining('Non riesco a raggiungere il server'),
        findsOneWidget);
    await t.pump(const Duration(seconds: 10));
    expect(chiamate('sessionReconnect'), isEmpty);
  });

  prova('di nuovo dentro, la prossima attesa riparte da un secondo', (t) async {
    await collegato(t, id);
    for (final s in [1, 2]) {
      rete('Timeout', riprova: true);
      await t.pump();
      await t.pump();
      expect(find.text('Riprovo tra $s\u00a0s.'), findsOneWidget);
      await t.pump(Duration(seconds: s));
    }
    await collegato(t, id);
    rete('Timeout', riprova: true);
    await t.pump();
    await t.pump();
    expect(find.text('Riprovo tra 1\u00a0s.'), findsOneWidget);
  }, finestra: Finestra.terminale);

  prova("un riavvio lascia l'ultima immagine, poi dice che si aspetta",
      (t) async {
    await dentro(t);
    msg('restarting',
        titolo: 'Restarting remote device',
        testo: 'Connection in progress. Please wait.');
    await gira(t);
    expect(find.byType(Pannello), findsNothing);
    expect(chiamate('sessionReconnect'), hasLength(1));
    await t.pump(const Duration(seconds: 5));
    await gira(t);
    const riavvia = 'Ufficio-Reception si sta riavviando';
    expect(find.text(riavvia), findsOneWidget);
    // anche se per un po' non risponde
    rete('Remote desktop is offline', riprova: true);
    await gira(t);
    expect(find.text(riavvia), findsOneWidget);
    await dentro(t);
    expect(find.byType(Pannello), findsNothing);
  });

  prova("con l'immagine il pannello se ne va, e intanto si può già usare",
      (t) async {
    await collegato(t, id);
    expect(find.text('Collegato'), findsOneWidget);
    await ffiDi(id).onEvent2UIRgba();
    await t.pump(const Duration(milliseconds: 100));
    expect(
        t
            .widgetList<IgnorePointer>(find.ancestor(
                of: find.text('Collegato'),
                matching: find.byType(IgnorePointer)))
            .any((i) => i.ignoring),
        isTrue);
    await gira(t);
    expect(find.byType(Pannello), findsNothing);
  });

  prova('il pannello è sempre lo stesso, e non cambia larghezza', (t) async {
    final prima = t.state(find.byType(Pannello));
    double largo() => t
        .getSize(find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(Material))
            .first)
        .width;
    expect(largo(), 440);
    for (final arriva in [
      () => msg('input-password'),
      // chi sta scrivendo ha qualcosa agganciato al campo: se ne va con lui
      () => t.testTextInput.enterText('k7m'),
      () => msg('re-input-password'),
      () => msg('wait-remote-accept-nook'),
      () => rete('Remote desktop is offline')
    ]) {
      arriva();
      await gira(t);
      expect(t.state(find.byType(Pannello)), same(prima));
      expect(largo(), 440);
    }
  });

  prova('Invio fa la cosa principale, Esc rinuncia', (t) async {
    // mentre si aspetta, Invio non chiude
    await tasto(t, LogicalKeyboardKey.enter);
    expect(schede(), [id]);
    rete('Remote desktop is offline');
    await gira(t);
    await tasto(t, LogicalKeyboardKey.enter);
    riprova();
    await tasto(t, LogicalKeyboardKey.escape);
    chiude();
  });

  prova('con Tab si arriva a tutto, senza uscire dal pannello', (t) async {
    msg('input-password');
    await gira(t);
    final visti = <String?>{};
    for (var i = 0; i < 12; i++) {
      await tasto(t, LogicalKeyboardKey.tab);
      String? nome;
      FocusManager.instance.primaryFocus!.context!.visitAncestorElements((e) {
        final w = e.widget;
        nome = w is Pulsante
            ? w.testo
            : w is PulsanteIcona
                ? w.dire
                : w is Casella
                    ? w.testo
                    : w is CampoTesto
                        ? w.campo.nome
                        : null;
        return nome == null;
      });
      visti.add(nome);
    }
    expect(visti, {
      'Password',
      'Mostra',
      'Ricordala, se è quella fissa',
      'Chiedi il permesso',
      'Annulla',
      'Entra'
    });
  });

  for (final k in [LogicalKeyboardKey.enter, LogicalKeyboardKey.escape]) {
    prova('un collegamento non protetto: ${k.keyLabel} non entra', (t) async {
      msg('insecure-connection-nocancel-hasclose');
      await gira(t);
      await tasto(t, k);
      expect(chiamate('sessionSetCommon').single['value'], 'N');
      chiude();
    });
  }

  prova('due schede: ognuna ha il suo pannello', (t) async {
    msg('input-password');
    await gira(t);
    await t.enterText(find.byType(EditableText), 'k7m');
    unawaited(t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'mixin.one/flutter_multi_window_channel',
        const StandardMethodCodec().encodeMethodCall(MethodCall(
            kWindowEventNewRemoteDesktop,
            {'fromWindowId': 0, 'arguments': '{"id":"$altro"}'})),
        (_) {}));
    await gira(t);
    expect(schede(), [id, altro]);
    expect(nelPannello(find.text('MacBook-Laura')), findsOneWidget);
    expect(find.text('Lo sto cercando'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);

    // Esc è della scheda aperta, e chiude solo quella
    await tasto(t, LogicalKeyboardKey.escape);
    expect(schede(), [id]);
    expect(nelPannello(find.text('Ufficio-Reception')), findsOneWidget);
    // con quello che si era scritto, e il cursore al suo posto
    expect(find.text('k7m'), findsOneWidget);
    final password = t.widget<EditableText>(find.byType(EditableText));
    expect(password.focusNode.hasFocus, isTrue);
    expect(password.controller.selection,
        const TextSelection.collapsed(offset: 3));
  });

  prova('due schede: le domande rispondono ai tasti tornando alla loro',
      (t) async {
    await dentro(t);
    final fatte = <String>[];
    Future<void> chiede(String nome) async {
      unawaited(modulo(
          da: ffiDi(id).dialogManager,
          titolo: nome,
          pulsante: 'Vai',
          fai: (_) async {
            fatte.add(nome);
            return null;
          }));
      await gira(t);
    }

    Future<void> scheda(String nome) async {
      await t.tap(find.text(nome).first, kind: PointerDeviceKind.mouse);
      await gira(t);
    }

    // aperta prima di andare di là
    await chiede('Uno');
    await altraScheda(t, altro, kWindowEventNewRemoteDesktop);
    await gira(t);
    await scheda('Ufficio-Reception');
    expect(find.text('Uno'), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(fatte, ['Uno']);
    // arrivata mentre si è di là
    await scheda('MacBook-Laura');
    await chiede('Due');
    expect(find.text('Due'), findsNothing);
    await scheda('Ufficio-Reception');
    expect(find.text('Due'), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(fatte, ['Uno', 'Due']);
    expect(find.byType(Finestrella), findsNothing);
  });

  prova('cambiando scheda i tasti non vanno a un computer che non si vede',
      (t) async {
    const terzo = '774120993';
    final mouse = await conIlMouse(t);
    await dentro(t);
    await altraScheda(t, altro, kWindowEventNewRemoteDesktop);
    await gira(t);
    await t.tap(find.text('Ufficio-Reception').first);
    await gira(t);
    await mouse.moveTo(t.getCenter(find.byType(RemotePage)));
    await gira(t);
    expect(siScriveA(), id);
    // il secondo si collega adesso, e la tastiera resta dov'è
    await dentro(t, chi: altro);
    expect(siScriveA(), id);
    // aprendolo no: sul Mac la lascia, e la riprende dove passa il mouse
    await mouse.moveTo(const Offset(500, 4));
    await t.tap(find.text('MacBook-Laura').first);
    await gira(t);
    isMacOS
        ? expect(chiamate('sessionEnterOrLeave').last['enter'], isFalse)
        : expect(siScriveA(), altro);
    await t.tap(find.text('Ufficio-Reception').first);
    await gira(t);
    await mouse.moveTo(t.getCenter(find.byType(RemotePage)));
    await gira(t);
    expect(siScriveA(), id);
    await mouse.moveTo(const Offset(500, 4));
    // uno nuovo chiede la password, e intanto si va a guardare il secondo
    await altraScheda(t, terzo, kWindowEventNewRemoteDesktop);
    await gira(t);
    msg('input-password', a: terzo);
    await gira(t);
    // dalle altre parti si riscrive subito, senza ripassare con il mouse
    // sull'immagine: anche la seconda volta, quando quello ha già avuto la sua
    for (var i = 0; i < 2; i++) {
      await t.tap(find.text('MacBook-Laura').first);
      await gira(t);
      isMacOS
          ? expect(FocusManager.instance.primaryFocus?.debugLabel,
              isNot('rawkeyFocusNode'))
          : expect(siScriveA(), altro, reason: '$i');
      // su Linux il nucleo guarda solo il mouse, che è sulle schede
      expect(chiamate('sessionEnterOrLeave').last['enter'], isWindows);
      await t.tap(find.text('NAS-Archivio').first);
      await gira(t);
      expect(
          t
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasPrimaryFocus,
          isTrue);
    }
  });

  prova('a schermo intero la finestra torna davanti e i tasti restano lì',
      (t) async {
    final mouse = await conIlMouse(t);
    await dentro(t);
    await mouse.moveTo(t.getCenter(find.byType(RemotePage)));
    addTearDown(() => stateGlobal.setFullscreen(false, procWnd: false));
    stateGlobal.setFullscreen(true, procWnd: false);
    await gira(t);
    expect(siScriveA(), id);
    Future<void> evento(String nome) async {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'mixin.one/flutter_multi_window_channel',
          const StandardMethodCodec().encodeMethodCall(MethodCall('onEvent', {
            'fromWindowId': 0,
            'arguments': {'eventName': nome, 'windowId': 1}
          })),
          (_) {});
      await gira(t);
    }

    msg('input-password');
    await gira(t);
    final password = t.widget<EditableText>(find.byType(EditableText));
    expect(password.focusNode.hasPrimaryFocus, isTrue);
    await evento('blur');
    await evento('focus');
    expect(password.focusNode.hasPrimaryFocus, isTrue);
  });

  prova('cade mentre si scrive: Invio riprova', (t) async {
    final mouse = await conIlMouse(t);
    await dentro(t);
    await mouse.moveTo(t.getCenter(find.byType(RemotePage)));
    await gira(t);
    expect(siScriveA(), id);
    rete('Something new');
    await gira(t);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(chiamate('sessionReconnect'), hasLength(1));
  });

  prova('un tunnel che non va non chiude la finestra', (t) async {
    desktopType = DesktopType.portForward;
    addTearDown(() => desktopType = null);
    rete('Something new');
    await gira(t);
    await premi(t, 'Chiudi');
    expect(find.byType(Pannello), findsNothing);
    expect(schede(), [id]);
    // riprovando si torna all'elenco: non c'è niente da aspettare
    rete('Something new');
    await gira(t);
    await premi(t, 'Riprova');
    expect(chiamate('sessionReconnect'), hasLength(1));
    expect(find.byType(Pannello), findsNothing);
    msg('error',
        titolo: 'Error',
        testo:
            'Failed to listen on 8080: Address already in use (os error 48)');
    await gira(t);
    expect(
        nelPannello(find.text(
            "La porta 8080 non è libera su questo computer: scegline un'altra")),
        findsWidgets);
    await premi(t, 'Chiudi');
    expect(schede(), [id]);
  }, finestra: Finestra.tunnel);

  prova('un tunnel che cade lo dice, e non riprova da solo', (t) async {
    desktopType = DesktopType.portForward;
    addTearDown(() => desktopType = null);
    await collegato(t, id);
    for (final (testo, motivo) in [
      (
        'Failed to connect to rendezvous server: Please try later',
        'Non riesco a raggiungere il server'
      ),
      ('Timeout', 'Non risponde.'),
      ('deadline has elapsed', 'Non risponde.'),
      (
        'Connection closed: Connection reset by peer (os error 54)',
        'Non risponde.'
      ),
    ]) {
      rete(testo, riprova: testo == 'Timeout');
      await gira(t);
      await t.pump(const Duration(seconds: 10));
      expect(find.text('Collegamento interrotto'), findsOneWidget);
      expect(find.textContaining(motivo), findsWidgets, reason: motivo);
      expect(chiamate('sessionReconnect'), isEmpty);
      await premi(t, 'Chiudi');
    }
  }, finestra: Finestra.tunnel);

  // a un indirizzo ci si collega solo in modo diretto: il server non c'entra
  const indirizzo = '192.168.1.50';
  for (final (come, tipo, testo) in [
    ('non risponde', 'relay-hint2', 'deadline has elapsed'),
    (
      'rifiuta',
      'error',
      'Failed to connect to $indirizzo: Connection refused (os error 61): Please try later'
    )
  ]) {
    prova('un indirizzo che $come', (t) async {
      expect(nelPannello(find.text('ID $indirizzo')), findsNothing);
      msg(tipo, titolo: 'Connection Error', testo: testo, a: indirizzo);
      await gira(t);
      for (final s in [
        'Non riesco a collegarmi',
        '$indirizzo non risponde: controlla che sia acceso, poi riprova.',
        'Chiudi'
      ]) {
        expect(nelPannello(find.text(s)), findsWidgets, reason: s);
      }
      expect(find.text('Passa dal server'), findsNothing);
      await premi(t, 'Riprova');
      riprova();
    }, di: indirizzo);
  }

  // serve un account di quel computer; a volte anche la password di sempre, e a
  // volte dopo tocca a chi è lì
  for (final (tipo, conPassword, poi) in [
    ('terminal-admin-login', false, 'Sto entrando'),
    ('terminal-admin-login-password', true, 'Sto entrando'),
    ('terminal-admin-login-request-approval', false, null)
  ]) {
    prova('il terminale da amministratore: $tipo', (t) async {
      msg(tipo);
      await gira(t);
      expect(find.text('Terminale da amministratore'), findsOneWidget);
      await premi(t, 'Apri');
      expect(chiamate('sessionLogin'), isEmpty);
      final campi = find.byType(EditableText);
      expect(campi, findsNWidgets(conPassword ? 3 : 2));
      // si vedono interi anche nella finestra più piccola
      t.view.physicalSize = const Size(440, 520) * 2;
      await gira(t, 3);
      expect(t.getRect(campi.last).bottom,
          lessThan(t.getRect(find.text('Apri')).top));
      t.view.physicalSize = const Size(1000, 700) * 2;
      await gira(t, 3);
      await t.enterText(campi.at(0), 'admin');
      await t.enterText(campi.at(1), 'segreta');
      if (conPassword) {
        await premi(t, 'Apri');
        expect(find.text('Manca la password'), findsOneWidget);
        await t.enterText(campi.at(2), 'k7m2xq');
      }
      await premi(t, 'Apri');
      final a = chiamate('sessionLogin').single;
      expect((a['osUsername'], a['osPassword'], a['password']),
          ('admin', 'segreta', conPassword ? 'k7m2xq' : ''));
      expect(
          poi == null
              ? find.textContaining('deve premere Accetta')
              : find.text(poi),
          findsOneWidget);
    }, finestra: Finestra.terminale);
  }

  String? striscia() {
    final s = find.byType(Striscia).evaluate();
    return s.isEmpty ? null : (s.single.widget as Striscia).testo;
  }

  const protetta =
      "L'altro computer mostra una finestra protetta: per ora mouse e tastiera sono fermi.";
  const aspetto = 'Aspetto che chi è lì prema Sì.';

  prova("sopra l'immagine un avviso alla volta", (t) async {
    await dentro(t);
    minutiInFine.value = 2;
    await gira(t);
    expect(striscia(), 'Minuti rimasti per oggi: 2.');
    msg('on-uac');
    await gira(t);
    expect(striscia(), protetta);
    await premi(t, 'Chiedi i permessi');
    expect(find.text('Permessi di amministratore'), findsOneWidget);
    // solo il nome non basta
    await t.enterText(find.byType(EditableText).first, 'admin');
    await premi(t, 'Chiedi');
    expect(find.text('Manca la password'), findsOneWidget);
    await t.enterText(find.byType(EditableText).first, '');
    await premi(t, 'Chiedi');
    expect(chiamate('sessionElevateDirect'), hasLength(1));
    expect(find.byType(Finestrella), findsNothing);
    expect(striscia(), aspetto);
    // mentre si aspetta, la finestra protetta è proprio quella
    msg('on-uac');
    await gira(t);
    expect(striscia(), aspetto);
    manda(id, 'cancel_msgbox', {'tag': 'wait-uac'});
    msg('elevation-error', testo: 'The operation was canceled (os error 1223)');
    await gira(t);
    expect(striscia(), 'Permesso negato.');
    expect(find.text('Riprova'), findsOneWidget);
    await t.tap(conAiuto("Chiudi l'avviso"), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(striscia(), 'Minuti rimasti per oggi: 2.');
    await t.tap(conAiuto("Chiudi l'avviso"), kind: PointerDeviceKind.mouse);
    await gira(t);
    expect(striscia(), isNull);
  });

  prova('la finestra protetta si chiude: se ne va anche l’avviso', (t) async {
    await dentro(t);
    msg('on-foreground-elevated');
    await gira(t);
    expect(striscia(), protetta);
    manda(id, 'cancel_msgbox', {'tag': 'on-foreground-elevated'});
    await gira(t);
    expect(striscia(), isNull);
  });

  prova('gli avvisi stanno in ogni finestra', (t) async {
    await dentro(t);
    msg('on-uac');
    for (final parole in [false, true]) {
      Finto.parole = parole;
      for (final w in [1200.0, 760.0, 600.0, 440.0, 360.0]) {
        t.view.physicalSize = Size(w, 520) * 2;
        await gira(t, 3);
        expect(t.takeException(), isNull, reason: '$w');
        final r = t.getRect(find.byType(Striscia));
        expect(r.left >= 12 && r.right <= w - 12, isTrue, reason: '$w $r');
        // in una finestra stretta prende tutto, meno i bordi della finestra
        if (w < 600) expect(r.width, greaterThan(w - 40), reason: '$w');
        expect(conAiuto(translate('Close this notice')).hitTestable(),
            findsOneWidget,
            reason: '$w');
      }
    }
  }, daDestra: true);

  // il disegno si fa piccolo, o se ne va: le persone contano di più
  prova('chi è al lavoro si vede tutto anche nella finestra più piccola',
      (t) async {
    await collegato(t, id);
    manda(id, 'set_multiple_windows_session',
        {'windows_sessions': jsonEncode(sessioni)});
    await gira(t);
    expect(t.getRect(find.text('giulia')).bottom,
        lessThan(t.getRect(find.widgetWithText(Pulsante, 'Annulla')).top));
  }, misura: const Size(440, 520));

  // i pulsanti vanno su due righe: il disegno lascia il posto alla casella
  prova('la casella della password si vede anche con le parole lunghe',
      (t) async {
    Finto.parole = true;
    addTearDown(() => Finto.parole = false);
    msg('input-password');
    await gira(t);
    expect(find.byType(Casella).hitTestable(), findsOneWidget);
  }, misura: const Size(440, 520));

  // la cartella arriva, ma un'immagine da aspettare qui non c'è
  prova('scelto chi è al lavoro, nei file si entra subito', (t) async {
    await collegato(t, id);
    manda(id, 'set_multiple_windows_session',
        {'windows_sessions': jsonEncode(sessioni)});
    await gira(t);
    await premi(t, 'laura');
    await pannelli(t, id);
    await t.pump(const Duration(seconds: 4));
    await gira(t);
    expect(find.byType(Finestrella), findsNothing);
    expect(find.text('Ordini dicembre.xlsx'), findsWidgets);
  }, finestra: Finestra.file);

  prova('i minuti che finiscono, finché non si è letto', (t) async {
    var usati = 0;
    finto.opzioni['access_token'] = 'x';
    server((p) => {'piano': 'free', 'secondi_usati': usati, 'minuti_free': 15});
    final timer = avvisoMinutiFree();
    Future<void> passano(int secondi) async {
      usati = secondi;
      await t.pump(const Duration(seconds: 30));
      await gira(t, 20);
    }

    await dentro(t);
    await passano(12 * 60);
    expect(striscia(), isNull);
    await passano(13 * 60 + 10);
    expect(striscia(), 'Minuti rimasti per oggi: 2.');
    await passano(14 * 60 + 20);
    expect(striscia(), contains('meno di un minuto'));
    await t.tap(conAiuto("Chiudi l'avviso"), kind: PointerDeviceKind.mouse);
    await passano(14 * 60 + 40);
    expect(striscia(), isNull);
    timer.cancel();
  });

  prova('la nota: mai più di 256 caratteri', (t) async {
    await dentro(t);
    showAuditDialog(ffiDi(id));
    await gira(t);
    await t.enterText(find.byType(EditableText), 'x' * 300);
    await premi(t, 'Salva');
    expect(chiamate('sessionSendNote').single['note'], 'x' * 256);
  });

  prova('chiudendo si può lasciare una nota, e ripensarci', (t) async {
    await dentro(t);
    clientClose(ffiDi(id).sessionId, ffiDi(id));
    await gira(t);
    expect(find.text('Scollegare Ufficio-Reception?'), findsOneWidget);
    await premi(t, 'Annulla');
    expect(schede(), [id]);
    clientClose(ffiDi(id).sessionId, ffiDi(id));
    await gira(t);
    await t.enterText(find.byType(EditableText), 'Stampante a posto');
    await premi(t, 'Chiedila ogni volta');
    await premi(t, 'Scollega');
    await t.pump(const Duration(seconds: 1));
    expect(note(), ['Stampante a posto']);
    expect(finto.opzioni['allow-ask-for-note'], isNot('Y'));
    chiude();
  }, prima: nota);

  prova('premere due volte × fa una domanda sola, e solo un sì chiude',
      (t) async {
    await dentro(t);
    final x = conAiuto('Scollega, Ufficio-Reception');
    for (var i = 0; i < 2; i++) {
      await t.tap(x, kind: PointerDeviceKind.mouse);
      await gira(t);
      expect(find.text('Scollegare Ufficio-Reception?'), findsOneWidget);
    }
    // un avviso arrivato intanto prende il posto della domanda
    msg('custom-nook-nocancel-hasclose', titolo: 'Prompt', testo: 'Qualcosa');
    await gira(t);
    expect(find.text('Scollegare Ufficio-Reception?'), findsNothing);
    expect(find.text('Qualcosa'), findsOneWidget);
    expect(schede(), [id]);
  }, prima: nota);

  prova('se chiude chi è lì, la nota è nel pannello', (t) async {
    await dentro(t);
    rete('Closed manually by the peer');
    await gira(t);
    expect(find.text('Chi è lì ha chiuso il collegamento'), findsOneWidget);
    await t.enterText(find.byType(EditableText), 'Finito');
    await premi(t, 'Chiudi');
    await t.pump(const Duration(seconds: 1));
    expect(note(), ['Finito']);
    chiude();
  }, prima: nota);

  // la × della scheda fa quello che fa Chiudi: la sua domanda resterebbe sotto
  for (final x in [false, true]) {
    prova('se cade, la nota si chiede solo a chi rinuncia${x ? ', con ×' : ''}',
        (t) async {
      Future<void> chiudi() async {
        if (!x) return premi(t, 'Chiudi');
        await t.tap(conAiuto('Scollega, Ufficio-Reception'),
            kind: PointerDeviceKind.mouse);
        await gira(t);
      }

      await dentro(t);
      rete('Timeout', riprova: true);
      await gira(t);
      expect(find.byType(EditableText), findsNothing);
      await chiudi();
      expect(find.byType(EditableText), findsOneWidget);
      // e il conto si ferma
      await t.pump(const Duration(seconds: 5));
      expect(chiamate('sessionReconnect'), isEmpty);
      expect(schede(), [id]);
      await t.enterText(find.byType(EditableText), 'Finito');
      await chiudi();
      await t.pump(const Duration(seconds: 1));
      expect(note(), ['Finito']);
      chiude();
    }, prima: nota);
  }

  prova('chiudere una finestra con più collegamenti', (t) async {
    await dentro(t);
    bool? chiudi;
    // si può rifare: Invio conferma, Esc no
    for (final k in [LogicalKeyboardKey.enter, LogicalKeyboardKey.escape]) {
      chiudi = null;
      closeConfirmDialog().then((si) => chiudi = si);
      await gira(t);
      expect(find.text('Scollegare tutti?'), findsOneWidget);
      await tasto(t, k);
      expect(chiudi, k == LogicalKeyboardKey.enter, reason: k.keyLabel);
    }
    closeConfirmDialog().then((si) => chiudi = si);
    await gira(t);
    await premi(t, 'Chiedilo ogni volta');
    await premi(t, 'Scollega tutti');
    expect(chiudi, isTrue);
    expect(finto.opzioni[kOptionEnableConfirmClosingTabs], 'N');
  });

  prova('riavvio e ruoli invertiti si confermano', (t) async {
    await dentro(t);
    final ffi = ffiDi(id), s = ffi.sessionId, da = ffi.dialogManager;
    showRestartRemoteDevice(ffi.ffiModel.pi, id, s, da);
    await gira(t);
    await premi(t, 'Annulla');
    expect(chiamate('sessionRestartRemoteDevice'), isEmpty);
    showRestartRemoteDevice(ffi.ffiModel.pi, id, s, da);
    await gira(t);
    await premi(t, 'Riavvia');
    expect(chiamate('sessionRestartRemoteDevice'), hasLength(1));
    showConfirmSwitchSidesDialog(s, id, da);
    await gira(t);
    await premi(t, 'Inverti');
    expect(chiamate('sessionSwitchSides'), hasLength(1));
    chiude();
  });

  prova(
      'la password di sistema: mandata a ogni collegamento, si blocca alla fine',
      (t) async {
    await dentro(t);
    final ffi = ffiDi(id);
    Map<String, String> salvate() => {
          for (final a in chiamate('sessionPeerOption'))
            if (['os-password', 'auto-login'].contains(a['name']))
              a['name'] as String: a['value'] as String
        };
    showSetOSPassword(ffi.sessionId, true, ffi.dialogManager, null, null);
    await gira(t);
    await premi(t, 'Salva e invia');
    expect(find.text('Manca la password'), findsOneWidget);
    expect(salvate(), isEmpty);
    await t.enterText(find.byType(EditableText), 'k7m2xq');
    await premi(t, 'Inviala a ogni collegamento');
    await premi(t, 'Salva e invia');
    expect(salvate(), {'os-password': 'k7m2xq', 'auto-login': 'Y'});
    expect(chiamate('sessionInputOsPassword').last['value'], 'k7m2xq');
    expect(chiamate('sessionToggleOption').map((a) => a['value']),
        contains('lock-after-session-end'));
    // quella già salvata si può togliere
    showSetOSPassword(ffi.sessionId, false, ffi.dialogManager, 'k7m2xq', null);
    await gira(t);
    await premi(t, 'Toglila');
    expect(salvate(), {'os-password': '', 'auto-login': ''});
  });

  prova('una stampa in arrivo', (t) async {
    await dentro(t);
    manda(id, 'printer_request', {'id': 7, 'path': '/tmp/x'});
    await gira(t);
    await t.tap(find.text('Stampante predefinita'),
        kind: PointerDeviceKind.mouse);
    await gira(t);
    await premi(t, 'HP Ufficio');
    await premi(t, 'Non chiederlo più');
    await premi(t, 'Stampa');
    final a = chiamate('sessionPrinterResponse').single;
    expect((a['id'], a['path'], a['printerName']), (7, '/tmp/x', 'HP Ufficio'));
    expect(finto.opzioni[kKeyPrinterIncomingJobAction],
        kValuePrinterIncomingJobSelected);
    expect(finto.opzioni[kKeyPrinterAllowAutoPrint], 'Y');
    // e se non si vuole stampare, non lo chiede più nemmeno quello
    manda(id, 'printer_request', {'id': 8, 'path': '/tmp/y'});
    await gira(t);
    await premi(t, 'Non chiederlo più');
    await premi(t, 'Annulla');
    expect(chiamate('sessionPrinterResponse'), hasLength(1));
    expect(finto.opzioni[kKeyPrinterIncomingJobAction],
        kValuePrinterIncomingJobDismiss);
  }, prima: () => finto.fissi['mainGetPrinterNames'] = '["HP Ufficio"]');

  prova('la tastiera si sceglie dal tasto Invio', (t) async {
    await dentro(t);
    showKBLayoutTypeChooser(kPeerPlatformMacOS, ffiDi(id).dialogManager);
    await gira(t);
    await premi(t, 'Europea');
    expect(chiamate('setLocalKbLayoutType').single['kbLayoutType'], 'ISO');
    expect(find.byType(Finestrella), findsNothing);
  });

  prova('uno schermo staccato si dice, e si passa a un altro', (t) async {
    await collegato(t, id, schermi: 2);
    await immagine(t, id);
    final pi = ffiDi(id).ffiModel.pi..currentDisplay = 1;
    manda(id, 'sync_peer_info',
        {'displays': '[{"x":0,"y":0,"width":1920,"height":1080}]'});
    await gira(t);
    expect(find.text(translate('display_is_plugged_out_msg')), findsOneWidget);
    expect(chiamate('sessionSwitchDisplay'), hasLength(1));
    expect(pi.displays, hasLength(1));
    await premi(t, 'Chiudi');
    expect(schede(), [id]);
  });

  prova('una cosa da sapere non ferma il collegamento', (t) async {
    // sopra il pannello bastano due parole
    msg('custom-nook-nocancel-hasclose', titolo: 'Prompt', testo: 'Qualcosa');
    await gira(t);
    expect(find.text('Lo sto cercando'), findsOneWidget);
    expect(find.text('Qualcosa'), findsOneWidget);
    await dentro(t);
    msg('custom-nook-nocancel-hasclose',
        titolo: 'remote-printing-disallowed-tile-tip',
        testo: 'remote-printing-disallowed-text-tip');
    await gira(t);
    expect(find.text('Stampa non permessa'), findsOneWidget);
    await premi(t, 'Chiudi');
    expect(find.byType(Finestrella), findsNothing);
    expect(schede(), [id]);
  });

  test('chi lavora su un Windows, e da dove', () {
    const qui = 'Davanti al computer', da = 'Da lontano, con Desktop remoto';
    for (final (nome, atteso) in [
      ('Console: laura (running)', ('laura', qui)),
      ('Console: laura', ('laura', qui)),
      ('Console', (qui, '')),
      ('RDP: marco (sid = 2) (running)', ('marco (2)', da)),
      ('RDP-Tcp#4: marco (sid = 3)', ('marco (3)', da)),
      ('RDP-Tcp#4', (da, '')),
      ('Qualcosa di nuovo', ('Qualcosa di nuovo', ''))
    ]) {
      expect(Collegarsi.chiLavora(nome), atteso);
    }
  });

  test('quello che dice il nucleo, tradotto a pezzi', () {
    expect(translateText('Failed to turn off'), isNot(contains('Failed')));
    for (final (nucleo, chi) in [
      (
        'Failed to connect to 192.168.1.50:21118: Connection refused (os error 61): Please try later',
        '192.168.1.50:21118'
      ),
      (
        'Failed to access remote 192.168.1.9:80. Please make sure it is reachable/open.',
        '192.168.1.9:80'
      ),
      (
        'Failed to access remote RDP. Please make sure it is reachable/open.',
        'RDP'
      )
    ]) {
      expect(translateText(nucleo),
          '$chi non risponde: controlla che sia acceso, poi riprova.');
    }
    // l'altro computer è acceso: manca il suo programma
    for (final qui in ['localhost', '127.0.0.1', '[::1]']) {
      expect(
          translateText(
              'Failed to access remote $qui:80. Please make sure it is reachable/open.'),
          "Sulla porta 80 dell'altro computer non risponde nessun programma: "
          'avvialo, poi riprova.');
    }
    expect(translateText('relay_hint_tip Something'),
        '${translate('relay_hint_tip')} Something');
    // il server non è un computer che si può accendere
    expect(
        translateText(
            'Failed to connect to rendezvous server: Please try later'),
        'Non riesco a raggiungere il server: Riprova più tardi');
    for (final senzaRete in [
      'Host sconosciuto. (os error 11001)',
      'WebSocket error: IO error: failed to lookup address information: Name or service not known'
    ]) {
      expect(translateText(senzaRete), 'Non riesco a raggiungere il server');
    }
  });

  test('un indirizzo non si chiama ID', () {
    for (final (chi, atteso) in [
      ('613208447', 'ID 613\u{a0}208\u{a0}447'),
      ('192.168.1.50', '192.168.1.50'),
      ('ufficio.local:21118', 'ufficio.local:21118'),
      ('613208447@mio.server.it', 'ID 613208447@mio.server.it')
    ]) {
      expect(conId(chi), atteso);
    }
  });
}
