import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart' show kWindowEventNewFileTransfer;
import 'package:flutter_hbb/desktop/casa/file_coda.dart';
import 'package:flutter_hbb/desktop/casa/file_pannello.dart';
import 'package:flutter_hbb/desktop/casa/file_testi.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle_sessione.dart'
    show scollegaTutti;
import 'package:flutter_hbb/desktop/casa/menu.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/pages/file_manager_page.dart'
    show FileManagerPage;
import 'package:flutter_hbb/desktop/widgets/list_search_action_listener.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/utils/event_loop.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart' hide isMacOS;
import 'package:image_picker/image_picker.dart' show XFile;

import 'casa_test.dart' show tagliate;
import 'collegata.dart';
import 'finto.dart';

// CondividOS: lo scambio dei file. Ogni comando deve arrivare al nucleo con il
// computer, i percorsi e i nomi giusti, e quello che non va si deve leggere.

const id = '905771320';
const la = r'C:\Users\reception\Desktop';

/// Un percorso di questo computer, che con FINGI=windows è un PC.
final suWindows = Platform.environment['FINGI'] == 'windows';
String mia(String percorso) =>
    suWindows ? 'C:${percorso.replaceAll('/', r'\')}' : percorso;
final qui = mia('/Users/giulia/Documenti');
String inQui(String nome) => mia('/Users/giulia/Documenti/$nome');
const quiFile = [
  'Fatture 2026',
  'Preventivi',
  'Contratto Rossi.docx',
  'Foto vetrina.zip',
  'Listino primavera.pdf',
  'Note riunione.txt'
];

FileModel get file => ffiDi('ft_$id').fileModel;
FileController get mio => file.localController;
FileController get suo => file.remoteController;
List<JobProgress> get coda => file.jobController.jobTable;
List<String> scelti(FileController di) =>
    di.selectedItems.items.map((e) => e.name).toList();
Entry voce(FileController di, String nome) =>
    di.directory.value.entries.firstWhere((e) => e.name == nome);

/// Gli argomenti di ogni volta che si è chiamato [comando].
List<Map<String, dynamic>> chiamate(String comando) => [
      for (final (nome, a) in finto.chiamate)
        if (nome == comando) a
    ];

/// Quello che c'è nel pannello di questo computer (0) o dell'altro (1).
Finder nel(int lato, Finder f) =>
    find.descendant(of: find.byType(Pannello).at(lato), matching: f);
Finder col(String nome) => find.bySemanticsLabel(nome);

Future<void> tocca(WidgetTester t, Finder f, {int buttons = 1}) async {
  await t.tap(f, buttons: buttons);
  await gira(t, 5);
}

Future<void> tasto(WidgetTester t, LogicalKeyboardKey k,
    {LogicalKeyboardKey? con}) async {
  if (con != null) await t.sendKeyDownEvent(con);
  await t.sendKeyEvent(k);
  if (con != null) await t.sendKeyUpEvent(con);
  await gira(t, 2);
}

Future<void> con(
    WidgetTester t, LogicalKeyboardKey k, Future<void> Function() fai) async {
  await t.sendKeyDownEvent(k);
  await fai();
  await t.sendKeyUpEvent(k);
  await gira(t, 1);
}

/// Quanto pesa un lavoro, e di quanti file è fatto.
void peso(int job, int byte, [int file = 1]) =>
    manda(id, 'update_folder_files', {
      'info': jsonEncode(
          {'id': job, 'num_entries': file, 'total_size': byte.toDouble()})
    });

/// Il nucleo risponde a [comando]: [errore] per ogni percorso, null se va bene.
void risponde(String comando, [String? Function(Map a)? errore]) =>
    finto.fissi[comando] = (Map a) {
      final e = errore?.call(a);
      manda(id, e == null ? 'job_done' : 'job_error', {
        'id': '${a['actId']}',
        'file_num': '${a['fileNum'] ?? 0}',
        if (e != null) 'err': e
      });
      return Future<void>.value();
    };

/// Quello che c'è dentro ogni cartella, da eliminare.
void dentro(Map<String, List<String>> cosa) =>
    finto.fissi['sessionReadDirToRemoveRecursive'] = (Map a) {
      manda(id, 'file_dir', {
        'is_local': '${!(a['isRemote'] as bool)}',
        'value': jsonEncode({
          'id': a['actId'],
          'path': a['path'],
          'entries': [
            for (final n in cosa[a['path']]!)
              {'name': n, 'entry_type': 4, 'size': 1, 'modified_time': 0}
          ]
        })
      });
      return Future<void>.value();
    };

/// I pulsanti finiti fuori dalla finestra, o coperti da altro; quelli degli
/// elenchi no, che scorrono.
List<String> persi(WidgetTester t, Size finestra) => [
      for (final e in find.byType(Tocco).evaluate())
        if ((e.widget as Tocco).vai != null &&
            e.findAncestorWidgetOfExactType<ListView>() == null)
          () {
            final box = e.renderObject! as RenderBox;
            final r = box.localToGlobal(Offset.zero) & box.size;
            // «Chiudi» di Windows arriva fino al bordo
            final tutta = (Offset.zero & finestra).inflate(.1);
            final siVede = tutta.contains(r.topLeft) &&
                tutta.contains(r.bottomRight) &&
                t.hitTestOnBinding(r.center).path.any((x) => x.target == box);
            return siVede ? null : '${(e.widget as Tocco).dire} $r';
          }()
    ].whereType<String>().toList();

void main() {
  setUpAll(() async {
    await preparaFinto();
    if (!suWindows) return;
    for (final d in cartelle.keys.where((d) => d.startsWith('/U')).toList()) {
      cartelle[mia(d)] = cartelle.remove(d)!;
    }
  });

  void prova(String nome, Future<void> Function(WidgetTester t) fai,
      {Size misura = const Size(1000, 700),
      String sistema = 'Windows',
      String versione = '1.4.4',
      bool chiaro = false,
      bool daDestra = false,
      bool parole = false}) {
    testWidgets(nome,
        variant: TargetPlatformVariant.only(
            suWindows ? TargetPlatform.windows : TargetPlatform.macOS),
        (t) async {
      finto
        ..fissi.clear()
        ..fissi.addAll(fissi())
        ..opzioni.clear()
        ..chiamate.clear();
      Finto.parole = parole;
      finto.fissi['mainGetLocalOption'] =
          (Map a) => a['key'] == 'lang' ? 'it' : finto.opzioni[a['key']] ?? '';
      finto.fissi['sessionReadLocalEmptyDirsRecursiveSync'] =
          Future<String>.value('[]');
      finto.fissi['sessionReadRemoteEmptyDirsRecursiveSync'] = (Map a) {
        Future.delayed(
            const Duration(milliseconds: 1),
            () => manda(id, 'empty_dirs', {
                  'is_local': 'false',
                  'value': jsonEncode({'path': a['path'], 'empty_dirs': []})
                }));
        return Future<void>.value();
      };
      finto.fissi['versionToNumber'] = (Map a) => (a['v'] as String)
          .split('.')
          .fold<int>(0, (n, p) => n * 1000 + int.parse(p));
      TimeoutStringBuffer.timeoutMilliSec = 1500;
      await apriCollegata(t, Finestra.file, misura,
          chiaro: chiaro, daDestra: daDestra);
      finto.fissi['mainGetHomeDir'] = Future.value(qui);
      await collegato(t, id, sistema: sistema, versione: versione);
      await pannelli(t, id);
      await fai(t);
      ffiDi('ft_$id').dialogManager.dismissAll();
      await t.pump(const Duration(seconds: 31));
      await chiudiCollegata(t);
    });
  }

  // per prima: fra una prova e l'altra Flutter dimentica chi ascolta i tasti, e
  // il contorno non si vedrebbe più
  prova('si sceglie con la tastiera', (t) async {
    final comando =
        isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
    const giu = LogicalKeyboardKey.arrowDown, su = LogicalKeyboardKey.arrowUp;
    const maiusc = LogicalKeyboardKey.shiftLeft;
    await tocca(t, nel(0, find.text('Preventivi')));
    await tasto(t, giu);
    expect(scelti(mio), ['Contratto Rossi.docx']);
    await tasto(t, giu, con: maiusc);
    await tasto(t, giu, con: maiusc);
    expect(scelti(mio), quiFile.sublist(2, 5));
    await tasto(t, su, con: maiusc);
    expect(scelti(mio), quiFile.sublist(2, 4));
    await tasto(t, LogicalKeyboardKey.home);
    expect(scelti(mio), ['Fatture 2026']);
    await tasto(t, LogicalKeyboardKey.end, con: maiusc);
    expect(scelti(mio), quiFile);
    await tasto(t, LogicalKeyboardKey.pageUp);
    expect(scelti(mio), ['Fatture 2026']);
    await tasto(t, LogicalKeyboardKey.pageDown);
    expect(scelti(mio), ['Note riunione.txt']);

    // con Cmd ci si muove senza scegliere, poi lo Spazio aggiunge
    await tasto(t, su, con: comando);
    await tasto(t, su, con: comando);
    expect(scelti(mio), ['Note riunione.txt']);
    // dov'è si vede: solo lì il contorno
    expect(
        find.ancestor(
            of: nel(0, find.text('Foto vetrina.zip')),
            matching: find.byWidgetPredicate((w) =>
                w is Container &&
                (w.foregroundDecoration as BoxDecoration?)?.border != null)),
        findsOneWidget);
    await tasto(t, LogicalKeyboardKey.space);
    expect(scelti(mio), ['Note riunione.txt', 'Foto vetrina.zip']);
    await tasto(t, LogicalKeyboardKey.keyA, con: comando);
    expect(scelti(mio), quiFile);

    // le prime lettere, anche ripetute, poi Invio
    TimeoutStringBuffer.timeoutMilliSec = -1; // è passato del tempo
    await tasto(t, LogicalKeyboardKey.keyF);
    expect(scelti(mio), ['Fatture 2026']);
    TimeoutStringBuffer.timeoutMilliSec = 1500;
    await tasto(t, LogicalKeyboardKey.keyF);
    expect(scelti(mio), ['Foto vetrina.zip']);
    await tasto(t, LogicalKeyboardKey.keyF);
    expect(scelti(mio), ['Fatture 2026']);
    TimeoutStringBuffer.timeoutMilliSec = -1;
    await tasto(t, LogicalKeyboardKey.keyP);
    expect(scelti(mio), ['Preventivi']);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(mio.directory.value.path, inQui('Preventivi'));
    // Canc non elimina niente: non lo faceva nemmeno prima
    await tasto(t, giu);
    expect(scelti(mio), hasLength(1));
    await tasto(t, LogicalKeyboardKey.delete);
    expect(find.byType(Finestrella), findsNothing);
  });

  prova('con Tab si resta nella scheda che si vede', (t) async {
    const altro = '311902458';
    await altraScheda(t, altro, kWindowEventNewFileTransfer);
    await gira(t);
    await collegato(t, altro);
    await pannelli(t, altro);
    final visti = <String>{};
    for (var i = 0; i < 60; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final dove = FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<FileManagerPage>();
      if (dove != null) visti.add(dove.id);
    }
    expect(visti, {altro});
    // l'altra scheda aspetta ancora la sua cartella
    await t.pump(const Duration(seconds: 31));
  });

  prova('tornando su una scheda i tasti riprendono da dove erano', (t) async {
    const altro = '311902458';
    await altraScheda(t, altro, kWindowEventNewFileTransfer);
    await gira(t);
    await collegato(t, altro);
    await pannelli(t, altro);
    Future<void> scheda(String nome) async {
      await t.tap(find.text(nome).first, kind: PointerDeviceKind.mouse);
      await gira(t, 6);
    }

    final mio = ffiDi('ft_$id').fileModel.localController;
    await scheda('Ufficio-Reception');
    await tocca(t, nel(0, find.text('Contratto Rossi.docx')));
    await scheda('MacBook-Laura');
    await scheda('Ufficio-Reception');
    await tasto(t, LogicalKeyboardKey.arrowDown);
    expect(scelti(mio), ['Foto vetrina.zip']);
    // e anche dentro una domanda lasciata aperta
    await tocca(t, nel(0, col('Rinomina')));
    await scheda('MacBook-Laura');
    expect(find.byType(Finestrella), findsNothing);
    await scheda('Ufficio-Reception');
    expect(find.byType(Finestrella), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.escape);
    expect(find.byType(Finestrella), findsNothing);
    // chiusa quella, di nuovo all'elenco
    await tasto(t, LogicalKeyboardKey.arrowUp);
    expect(scelti(mio), ['Contratto Rossi.docx']);
    // l'altra scheda aspetta ancora la sua cartella
    await t.pump(const Duration(seconds: 31));
  });

  prova('tornando su una scheda i messaggi non coprono la coda', (t) async {
    await tocca(t, nel(0, col('Scegli Listino primavera.pdf')));
    await tocca(t, col('Invia, 1'));
    manda(id, 'job_done', {'id': '${coda.single.id}', 'file_num': '1'});
    await gira(t);
    const altro = '311902458';
    await altraScheda(t, altro, kWindowEventNewFileTransfer);
    await gira(t);
    await collegato(t, altro);
    await pannelli(t, altro);
    await t.tap(find.text('Ufficio-Reception').first,
        kind: PointerDeviceKind.mouse);
    await gira(t, 6);
    dici('Fatto');
    await gira(t);
    expect(t.getRect(find.text('Fatto')).bottom,
        lessThan(t.getRect(find.byType(Coda).first).top));
    zitto();
    // l'altra scheda aspetta ancora la sua cartella
    await t.pump(const Duration(seconds: 31));
  });

  prova('quello che arriva mentre si è di là prende poi la tastiera',
      (t) async {
    const altro = '311902458';
    await tocca(t, nel(0, col('Scegli Listino primavera.pdf')));
    await tocca(t, col('Invia, 1'));
    peso(coda.single.id, 1000);
    // con Invio si aprirebbe, sotto la domanda
    await tocca(t, nel(0, find.text('Preventivi')));
    await altraScheda(t, altro, kWindowEventNewFileTransfer);
    await gira(t);
    await collegato(t, altro);
    await pannelli(t, altro);
    Future<void> scheda(String nome) async {
      await t.tap(find.text(nome).first, kind: PointerDeviceKind.mouse);
      await gira(t, 6);
    }

    manda(id, 'override_file_confirm', {
      'id': '${coda.single.id}',
      'file_num': '0',
      'read_path': inQui('Listino primavera.pdf'),
      'is_upload': 'true',
      'is_identical': 'false'
    });
    await gira(t);
    expect(find.byType(Finestrella), findsNothing);
    await scheda('Ufficio-Reception');
    expect(find.text("C'è già Listino primavera.pdf"), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(find.byType(Finestrella), findsNothing);
    expect(mio.directory.value.path, qui);

    // risposto dopo un'altra andata e ritorno, si torna all'elenco di qui:
    // anche se erano due, una sopra l'altra
    await tocca(t, nel(0, find.text('Contratto Rossi.docx')));
    await scheda('MacBook-Laura');
    for (final titolo in ['Senti', 'Ancora']) {
      unawaited(modulo(da: ffiDi('ft_$id').dialogManager, titolo: titolo));
      await gira(t);
    }
    for (final nome in ['Ufficio-Reception', 'MacBook-Laura']) {
      await scheda(nome);
    }
    await scheda('Ufficio-Reception');
    for (final quante in [2, 1]) {
      expect(find.byType(Finestrella), findsNWidgets(quante));
      await tasto(t, LogicalKeyboardKey.escape);
    }
    expect(find.byType(Finestrella), findsNothing);
    await tasto(t, LogicalKeyboardKey.arrowDown);
    expect(scelti(mio), ['Foto vetrina.zip']);

    await scheda('MacBook-Laura');
    manda(id, 'msgbox', {
      'type': 'error',
      'title': 'Connection Error',
      'text': 'Reset by the peer',
      'link': '',
      'hasRetry': 'false'
    });
    await gira(t);
    await scheda('Ufficio-Reception');
    expect(find.byType(Finestrella), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(chiamate('sessionReconnect'), hasLength(1));
    // l'altra scheda aspetta ancora la sua cartella
    await t.pump(const Duration(seconds: 31));
  });

  prova('un no che arriva mentre si è di là non cambia la scheda che si vede',
      (t) async {
    const altro = '311902458';
    await altraScheda(t, altro, kWindowEventNewFileTransfer);
    await gira(t);
    await collegato(t, altro);
    await pannelli(t, altro);
    late Map letta;
    finto.fissi['sessionReadDirToRemoveRecursive'] = (Map a) {
      letta = a;
      return Future<void>.value();
    };
    await tocca(t, nel(0, find.text('Preventivi')));
    await tocca(t, nel(0, col('Elimina')));
    await tocca(t, find.text('Ufficio-Reception').first);
    manda(altro, 'job_error', {
      'id': '${letta['actId']}',
      'file_num': '0',
      'err': 'Permission denied (os error 13)'
    });
    await gira(t, 6);
    expect(t.widget<FileManagerPage>(find.byType(FileManagerPage)).id, id);
    await tocca(t, find.text('MacBook-Laura').first);
    await gira(t, 6);
    expect(find.text('Preventivi non si apre. Non hai il permesso'),
        findsOneWidget);
    // l'altra scheda aspetta ancora la sua cartella
    await t.pump(const Duration(seconds: 31));
  });

  prova('dopo una domanda i tasti valgono di nuovo per l\'elenco', (t) async {
    await tocca(t, nel(0, find.text('Contratto Rossi.docx')));
    for (final (apre, chiude) in <(Future<void> Function(), Finder)>[
      (() => tocca(t, nel(0, col('Elimina'))), find.text('Annulla')),
      (() => tocca(t, nel(0, col('Rinomina'))), find.text('Annulla')),
      (
        () async {
          await tocca(t, nel(0, col('Altro')));
          await tocca(t, find.text('Nuova cartella'));
        },
        find.text('Annulla')
      )
    ]) {
      await apre();
      expect(find.byType(Finestrella), findsOneWidget);
      await tocca(t, chiude);
      expect(find.byType(Finestrella), findsNothing);
      final prima = scelti(mio);
      await tasto(t, LogicalKeyboardKey.arrowDown);
      expect(scelti(mio), isNot(prima));
      await tasto(t, LogicalKeyboardKey.arrowUp);
      expect(scelti(mio), prima);
    }
  });

  prova('si gira fra le cartelle', (t) async {
    expect(mio.directory.value.path, qui);
    expect(suo.directory.value.path, la);
    expect(nel(0, find.text('Documenti')), findsOneWidget);

    // la freccia, il doppio clic, Invio
    await tocca(t, col('Apri Preventivi'));
    expect(mio.directory.value.path, inQui('Preventivi'));
    await tocca(t, nel(0, col('Indietro')));
    expect(mio.directory.value.path, qui);
    await t.tap(find.text('Preventivi'));
    await tocca(t, find.text('Preventivi'));
    expect(mio.directory.value.path, inQui('Preventivi'));
    expect(scelti(mio), isEmpty);
    await tocca(t, nel(0, col('Cartella superiore')));
    expect(mio.directory.value.path, qui);

    // dal menu: quella che contiene l'altra, e i dischi
    await tocca(t, col('Cambia cartella, Desktop'));
    expect(find.text('Users'), findsOneWidget);
    await tocca(t, find.text('D:'));
    expect(suo.directory.value.path, r'D:\');
    expect(nel(1, find.text("Qui non c'è niente")), findsOneWidget);
    await tocca(t, nel(1, col('Indietro')));
    expect(suo.directory.value.path, la);
    await tocca(t, col('Cambia cartella, Desktop'));
    await tocca(t, find.text('Questo PC'));
    expect(suo.directory.value.path, '/');
    // un disco non si sceglie e da qui non si sale
    expect(
        t
            .widget<Tocco>(find
                .ancestor(
                    of: nel(
                        1,
                        find.byWidgetPredicate(
                            (w) => w is Icona && w.nome == 'su')),
                    matching: find.byType(Tocco))
                .first)
            .vai,
        isNull);
    await tocca(t, find.text('C:'));
    expect(scelti(suo), isEmpty);
    await tocca(t, col('Apri C:'));
    expect(suo.directory.value.path, r'C:\');
    expect(nel(1, find.text('Windows')), findsOneWidget);
  });

  prova('il percorso si può scrivere', (t) async {
    await tocca(t, col('Cambia cartella, Desktop'));
    await tocca(t, find.text('Scrivi il percorso'));
    final campo = find.byType(EditableText);
    expect(t.widget<EditableText>(campo).controller.text, la);

    // non si apre: lo dice lì, e sotto resta la cartella di prima
    final legge = finto.fissi['sessionReadRemoteDir'];
    finto.fissi['sessionReadRemoteDir'] = (Map a) {
      manda(id, 'job_error', {'id': '0', 'file_num': '0', 'err': 'no'});
      return Future<void>.value();
    };
    await t.enterText(campo, r'C:\nono');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await gira(t);
    expect(find.text("Non si apre: controlla com'è scritto"), findsOneWidget);
    expect(suo.directory.value.path, la);
    expect(nel(1, find.text('Listini')), findsOneWidget);

    finto.fissi['sessionReadRemoteDir'] = legge;
    await t.enterText(campo, r'C:\Users\reception');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await gira(t);
    expect(suo.directory.value.path, r'C:\Users\reception');
    expect(campo, findsNothing);
  });

  prova('si sceglie con il mouse', (t) async {
    finto.fissi['getDoubleClickTime'] = 0;
    final comando =
        isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
    Finder riga(String nome) => nel(0, find.text(nome));
    await tocca(t, riga('Foto vetrina.zip'));
    expect(scelti(mio), ['Foto vetrina.zip']);
    await tocca(t, riga('Listino primavera.pdf'));
    expect(scelti(mio), ['Listino primavera.pdf']);
    await con(t, comando, () => t.tap(riga('Preventivi')));
    expect(scelti(mio), ['Listino primavera.pdf', 'Preventivi']);
    await con(t, comando, () => t.tap(riga('Listino primavera.pdf')));
    expect(scelti(mio), ['Preventivi']);
    await con(t, LogicalKeyboardKey.shiftLeft,
        () => t.tap(riga('Listino primavera.pdf')));
    expect(scelti(mio), quiFile.sublist(1, 5));
    await con(
        t, LogicalKeyboardKey.shiftLeft, () => t.tap(riga('Fatture 2026')));
    expect(scelti(mio).toSet(), {'Fatture 2026', 'Preventivi'});

    // la casella aggiunge e toglie
    await tocca(t, col('Scegli Note riunione.txt'));
    expect(scelti(mio), hasLength(3));
    await tocca(t, col('Scegli Note riunione.txt'));
    expect(scelti(mio), hasLength(2));

    // tasto destro: su uno scelto valgono tutti, su un altro solo quello
    await tocca(t, riga('Preventivi'), buttons: kSecondaryButton);
    expect(scelti(mio), hasLength(2));
    expect(find.text('Rinomina'), findsNothing);
    await tocca(t, find.byType(ModalBarrier).last);
    await tocca(t, riga('Note riunione.txt'), buttons: kSecondaryButton);
    expect(scelti(mio), ['Note riunione.txt']);
    expect(find.text('Rinomina'), findsOneWidget);
    expect(find.text('Apri Note riunione.txt'), findsNothing);
    await tocca(t, find.byType(ModalBarrier).last);

    // tutto e niente, dal menu
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Seleziona tutto'));
    expect(scelti(mio), quiFile);
    await tocca(t, nel(0, col('Altro')));
    expect(find.text('Seleziona tutto'), findsNothing);
    await tocca(t, find.text('Togli la selezione'));
    expect(scelti(mio), isEmpty);
    expect(scelti(suo), isEmpty);
  });

  prova('i file nascosti si copiano se si vedono da dove si copia', (t) async {
    bool nascosti() => chiamate('sessionSendFiles').single['includeHidden'];
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Mostra i file nascosti'));
    finto.chiamate.clear();
    await tocca(t, col('Scegli Fatture 2026'));
    await tocca(t, col('Invia, 1'));
    expect(nascosti(), isTrue);

    finto.chiamate.clear();
    await tocca(t, find.text('Ordini dicembre.xlsx'),
        buttons: kSecondaryButton);
    await tocca(t, find.text('Ricevi').last);
    expect(nascosti(), isFalse);
  });

  prova('si invia e si riceve', (t) async {
    List<Object?> dette() => [
          for (final a in chiamate('sessionSendFiles'))
            (a['path'], a['to'], a['isRemote'], a['isDir'], a['fileNum'])
        ];
    await tocca(t, col('Scegli Foto vetrina.zip'));
    await tocca(t, col('Scegli Fatture 2026'));
    await tocca(t, col('Invia, 2'));
    expect(dette(), [
      (inQui('Foto vetrina.zip'), '$la\\Foto vetrina.zip', false, false, 0),
      (inQui('Fatture 2026'), '$la\\Fatture 2026', false, true, 0)
    ]);
    expect(scelti(mio), isEmpty);

    // dall'altra parte, dal menu
    finto.chiamate.clear();
    await tocca(t, find.text('Ordini dicembre.xlsx'),
        buttons: kSecondaryButton);
    await tocca(t, find.text('Ricevi').last);
    expect(dette(), [
      (
        '$la\\Ordini dicembre.xlsx',
        inQui('Ordini dicembre.xlsx'),
        true,
        false,
        0
      )
    ]);
    expect(scelti(suo), isEmpty);

    // fra i dischi non si mette niente
    finto.chiamate.clear();
    await suo.openDirectory('/');
    await gira(t);
    await tocca(t, col('Scegli Foto vetrina.zip'));
    await tocca(t, col('Invia, 1'));
    expect(find.text('Prima apri la cartella dove metterli'), findsOneWidget);
    expect(dette(), isEmpty);
    expect(scelti(mio), ['Foto vetrina.zip']);
  });

  prova("i file trascinati vanno all'altro computer", (t) async {
    final da = Directory.systemTemp.createTempSync('file_test');
    addTearDown(() => da.deleteSync(recursive: true));
    File('${da.path}/uno.txt').writeAsStringSync('ciao');
    Directory('${da.path}/Foto').createSync();
    Future<void> lascia([int lato = 1]) async {
      final d = find.byType(DropTarget).at(lato + 1);
      expect(t.getRect(d), t.getRect(find.byType(Pannello).at(lato)));
      t.widget<DropTarget>(d).onDragDone!(DropDoneDetails(
          files: [XFile('${da.path}/uno.txt'), XFile('${da.path}/Foto')],
          localPosition: Offset.zero,
          globalPosition: Offset.zero));
      await gira(t);
    }

    // appena entrano nella finestra si vede dove lasciarli
    final tutta = t.widget<DropTarget>(find.byType(DropTarget).first);
    final dove = DropEventDetails(
        localPosition: Offset.zero, globalPosition: Offset.zero);
    final segno = find.text('Lasciali qui per inviarli a Ufficio-Reception');
    tutta.onDragEntered!(dove);
    await gira(t);
    expect(t.getRect(find.byType(Pannello).at(1)).contains(t.getCenter(segno)),
        isTrue);
    tutta.onDragExited!(dove);
    await gira(t);
    expect(segno, findsNothing);

    await lascia();
    expect([
      for (final a in chiamate('sessionSendFiles'))
        (a['path'], a['to'], a['isRemote'], a['isDir'])
    ], [
      ('${da.path}/uno.txt', '$la\\uno.txt', false, false),
      ('${da.path}/Foto', '$la\\Foto', false, true)
    ]);
    expect(coda.first.totalSize, 4);

    // con una domanda aperta, o in una scheda che non si vede, no
    finto.chiamate.clear();
    await tocca(t, col('Cambia cartella, Desktop'));
    await tocca(t, find.text('Scrivi il percorso'));
    await lascia();
    await tocca(t, find.text('Annulla').last);
    final mia = gestore;
    gestore = () => gFFI.dialogManager;
    await lascia();
    gestore = mia;
    expect(chiamate('sessionSendFiles'), isEmpty);
    // da questa parte non si porta niente, e si dice dove
    await lascia(0);
    expect(chiamate('sessionSendFiles'), isEmpty);
    expect(
        find.text("Per inviarli, lasciali dall'altra parte"), findsOneWidget);
    await lascia();
    expect(chiamate('sessionSendFiles'), hasLength(2));
  });

  prova("quando il file c'è già", (t) async {
    void conflitto(int job, String percorso,
            {bool uguale = false, bool invio = true}) =>
        manda(id, 'override_file_confirm', {
          'id': '$job',
          'file_num': '0',
          'read_path': percorso,
          'is_upload': '$invio',
          'is_identical': '$uguale'
        });
    List<Object?> risposte() => [
          for (final a in chiamate('sessionSetConfirmOverrideFile'))
            (a['actId'], a['needOverride'], a['remember'], a['isUpload'])
        ];
    Future<List<int>> invia(List<String> nomi) async {
      final prima = coda.map((j) => j.id).toSet();
      for (final n in nomi) {
        await tocca(t, nel(0, col('Scegli $n')));
      }
      await tocca(t, col('Invia, ${nomi.length}'));
      return coda.map((j) => j.id).toSet().difference(prima).toList();
    }

    // uno solo: salta, e «per tutti» non serve
    var job = await invia(['Listino primavera.pdf']);
    peso(job[0], 1000);
    conflitto(job[0], inQui('Listino primavera.pdf'), uguale: true);
    await gira(t);
    expect(find.text("C'è già Listino primavera.pdf"), findsOneWidget);
    expect(find.text('I due file sono uguali.'), findsOneWidget);
    expect(find.byType(Casella), findsNothing);
    await tocca(t, find.text('Salta'));
    expect(risposte(), [(job[0], false, false, true)]);
    expect(find.text('Saltato'), findsOneWidget);
    // non è arrivato: la coda non lo conta
    manda(id, 'job_error',
        {'id': '${job[0]}', 'file_num': '0', 'err': 'skipped'});
    await gira(t);
    expect(
        find.descendant(of: find.byType(Coda), matching: find.text('Saltato')),
        findsOneWidget);
    expect(find.byType(Barretta), findsNothing);

    // due: sostituisci, e vale anche per l'altro senza richiederlo
    finto.chiamate.clear();
    job = await invia(['Fatture 2026', 'Foto vetrina.zip']);
    conflitto(job[0], inQui('Fatture 2026/gennaio/uno.pdf'));
    await gira(t);
    expect(find.text('Se lo sostituisci, quello di prima si perde.'),
        findsOneWidget);
    expect(
        find.text(mia('Fatture 2026/gennaio/uno.pdf').replaceFirst('C:', '')),
        findsOneWidget);
    await tocca(t, find.text('Fai così per tutti'));
    await tocca(t, find.text('Sostituisci'));
    conflitto(job[1], inQui('Foto vetrina.zip'));
    await gira(t);
    expect(find.byType(Finestrella), findsNothing);
    expect(
        risposte(), [(job[0], true, true, true), (job[1], true, true, true)]);

    // anche ricevendo; fermare ferma tutti
    finto.chiamate.clear();
    await tocca(t, col('Scegli Scansioni'));
    await tocca(t, col('Scegli Logo insegna.svg'));
    await tocca(t, col('Ricevi, 2'));
    job = coda.map((j) => j.id).toList().sublist(coda.length - 2);
    conflitto(job[0], inQui('Scansioni/uno.pdf'), invio: false);
    await gira(t);
    expect(find.text('Se lo sostituisci, quello di prima si perde.'),
        findsOneWidget);
    expect(find.text(mia('Scansioni/uno.pdf').replaceFirst('C:', '')),
        findsOneWidget);
    await tasto(t, LogicalKeyboardKey.escape);
    expect(find.text('Trasferimento fermato'), findsOneWidget);
    expect(risposte(), isEmpty);
    expect(chiamate('sessionCancelJob').map((a) => a['actId']).toSet(),
        job.toSet());
    expect([
      for (final j in coda)
        if (job.contains(j.id)) j.err
    ], [
      'cancel',
      'cancel'
    ]);

    // un percorso che non sta lì dentro: la domanda si fa lo stesso
    job = await invia(['Listino primavera.pdf']);
    conflitto(job[0], 'uno.pdf');
    await gira(t);
    expect(find.text("C'è già uno.pdf"), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.escape);
  });

  prova('la coda dice a che punto è', (t) async {
    void avanza(int job, int fatti, int velocita, [int file = 0]) =>
        manda(id, 'job_progress', {
          'id': '$job',
          'file_num': '$file',
          'speed': '$velocita',
          'finished_size': '$fatti'
        });
    expect(find.byType(Barretta), findsNothing);
    await tocca(t, col('Scegli Fatture 2026'));
    await tocca(t, col('Scegli Foto vetrina.zip'));
    await tocca(t, col('Invia, 2'));
    final [a, b] = coda.map((j) => j.id).toList();
    expect(find.text('Invio a Ufficio-Reception'), findsOneWidget);
    expect(find.text('1 di 2'), findsOneWidget);
    peso(a, 1000, 4);
    peso(b, 3000);
    avanza(a, 500, 2 * 1024 * 1024, 1);
    await gira(t);
    expect(find.text('12%, 2\u{a0}MB/s'), findsOneWidget);
    await tocca(t, col('Tutti i trasferimenti').first);
    expect(find.text('In corso, 2 di 4 file, 500\u{a0}B di 1000\u{a0}B'),
        findsOneWidget);
    expect(find.text('In attesa'), findsOneWidget);
    manda(id, 'job_done', {'id': '$a', 'file_num': '3'});
    await gira(t);
    expect(find.text('2 di 2'), findsOneWidget);
    expect(find.text('25%, 0\u{a0}B/s'), findsOneWidget);

    // uno non riesce: il motivo si legge
    manda(id, 'job_error', {
      'id': '$b',
      'file_num': '0',
      'err': 'No space left on device (os error 28)'
    });
    await gira(t);
    expect(find.text('Non riusciti: 1'), findsOneWidget);
    expect(find.text("Sul disco non c'è più spazio"), findsOneWidget);
    expect(find.text('Finito, 4 di 4 file, 1000\u{a0}B'), findsOneWidget);
    finto.chiamate.clear();
    await tocca(t, col("Togli Foto vetrina.zip dall'elenco"));
    expect(coda, hasLength(1));
    expect(chiamate('sessionCancelJob').single['actId'], b);
    await tocca(t, find.text("Togli dall'elenco"));
    expect(coda, isEmpty);
    expect(find.byType(Barretta), findsNothing);

    // annullare ferma tutti
    finto.chiamate.clear();
    await tocca(t, col('Scegli Preventivi'));
    await tocca(t, col('Scegli Note riunione.txt'));
    await tocca(t, col('Invia, 2'));
    final job = coda.map((j) => j.id).toList();
    await tocca(t, find.text('Annulla'));
    expect(chiamate('sessionCancelJob').map((a) => a['actId']), job);
    expect(coda, isEmpty);
  });

  prova('chiudere tutto con un trasferimento in corso: prima lo dice',
      (t) async {
    const avviso =
        "C'è un trasferimento in corso: si interrompe, potrai riprenderlo.";
    Future<void> chiede(Matcher come) async {
      scollegaTutti();
      await gira(t);
      expect(find.text('Scollegare tutti?'), findsOneWidget);
      expect(find.text(avviso), come);
      await tasto(t, LogicalKeyboardKey.escape);
    }

    desktopType = DesktopType.fileTransfer;
    addTearDown(() => desktopType = null);
    await chiede(findsNothing);
    await tocca(t, col('Scegli Foto vetrina.zip'));
    await tocca(t, col('Invia, 1'));
    await chiede(findsOneWidget);
    manda(id, 'job_done', {'id': '${coda.single.id}', 'file_num': '0'});
    await gira(t);
    await chiede(findsNothing);
  });

  prova("quello interrotto l'altra volta si riprende", (t) async {
    void ultimo(String da, String a, bool riceve) =>
        manda(id, 'load_last_job', {
          'value': jsonEncode({
            'remote': riceve ? da : a,
            'to': riceve ? a : da,
            'show_hidden': false,
            'file_num': 0,
            'is_remote': riceve
          })
        });
    ultimo(inQui('Foto vetrina.zip'), '$la\\Foto vetrina.zip', false);
    ultimo('$la\\Turni reception.pdf', inQui('Turni reception.pdf'), true);
    await gira(t);
    expect(find.text("Interrotto l'altra volta"), findsOneWidget);
    await tocca(t, col('Tutti i trasferimenti').first);
    expect(find.text('Turni reception.pdf'), findsNWidgets(2));
    await tocca(t, find.text('Riprendi').first);
    final [a, b] = coda.map((j) => j.id).toList();
    expect([
      for (final c in chiamate('sessionResumeJob')) (c['actId'], c['isRemote'])
    ], [
      (a, false)
    ]);
    expect(find.text('Invio a Ufficio-Reception'), findsOneWidget);
    await tocca(t, find.text('Riprendi').first);
    expect(chiamate('sessionResumeJob').last['actId'], b);
    expect(find.text('Scambio con Ufficio-Reception'), findsOneWidget);
  });

  prova('si elimina dopo una sola domanda', (t) async {
    List<Object?> tolti() => [
          for (final (nome, a) in finto.chiamate)
            if (nome == 'sessionRemoveFile')
              (a['path'], a['isRemote'])
            else if (nome == 'sessionRemoveAllEmptyDirs')
              ('cartella ${a['path']}', a['isRemote'])
        ];
    risponde('sessionRemoveFile');
    risponde('sessionRemoveAllEmptyDirs');
    dentro({
      inQui('Fatture 2026'): ['uno.pdf', 'due.pdf'],
      inQui('Preventivi'): [],
      '$la\\Scansioni': ['uno.pdf']
    });

    // un file, dall'altro computer; annullare e poi sì
    await tocca(t, col('Scegli Logo insegna.svg'));
    await tocca(t, nel(1, col('Elimina')));
    expect(find.text('Eliminare Logo insegna.svg da Ufficio-Reception?'),
        findsOneWidget);
    expect(find.text('Non passa dal cestino: non si può recuperare.'),
        findsOneWidget);
    await tasto(t, LogicalKeyboardKey.enter); // il fuoco è su Annulla
    expect(find.byType(Finestrella), findsNothing);
    expect(tolti(), isEmpty);
    expect(scelti(suo), ['Logo insegna.svg']);
    await tocca(t, nel(1, col('Elimina')));
    // il computer lo rilegge senza
    final legge = finto.fissi['sessionReadRemoteDir'];
    finto.fissi['sessionReadRemoteDir'] = (Map a) {
      manda(id, 'file_dir', {
        'is_local': 'false',
        'value': jsonEncode({'id': 0, 'path': a['path'], 'entries': []})
      });
      return Future<void>.value();
    };
    await tocca(t, find.text('Elimina').last);
    await gira(t);
    expect(tolti(), [('$la\\Logo insegna.svg', true)]);
    expect(find.text('Eliminato'), findsOneWidget);
    expect(coda, isEmpty);
    expect(scelti(suo), isEmpty);
    finto.fissi['sessionReadRemoteDir'] = legge;

    // più cose insieme: dice quanti file ci sono dentro, poi prima i file e
    // dopo le cartelle. Se qualcosa resta lì, non dice che è andata bene
    finto.chiamate.clear();
    for (final n in ['Fatture 2026', 'Preventivi', 'Note riunione.txt']) {
      await tocca(t, nel(0, col('Scegli $n')));
    }
    await tocca(t, nel(0, col('Elimina')));
    expect(find.text('Eliminare i 3 elementi scelti?'), findsOneWidget);
    expect(
        find.text('Dentro ci sono 2 file: si eliminano anche quelli. '
            'Non passano dal cestino: non si possono recuperare.'),
        findsOneWidget);
    await tocca(t, find.text('Elimina').last);
    await gira(t);
    expect(tolti(), [
      (inQui('Fatture 2026/uno.pdf'), false),
      (inQui('Fatture 2026/due.pdf'), false),
      (inQui('Note riunione.txt'), false),
      ('cartella ${inQui('Fatture 2026')}', false),
      ('cartella ${inQui('Preventivi')}', false)
    ]);
    expect(find.text('Non riusciti: 1'), findsOneWidget);
    await tocca(t, col('Tutti i trasferimenti').first);
    expect(find.text('Qualcosa non si è potuto eliminare'), findsOneWidget);
    await tocca(t, find.text("Togli dall'elenco"));

    // una cartella vuota con dei file: di «dentro» non c'è niente da dire
    for (final (altri, frase) in [
      (<String>[], "Dentro non c'è niente. Non passa dal cestino"),
      (['Note riunione.txt'], 'Non passano dal cestino')
    ]) {
      for (final n in ['Preventivi', ...altri]) {
        await tocca(t, nel(0, col('Scegli $n')));
      }
      await tocca(t, nel(0, col('Elimina')));
      expect(
          find.descendant(
              of: find.byType(Finestrella),
              matching: find.textContaining(RegExp('^$frase'))),
          findsOneWidget);
      await tocca(t, find.text('Annulla').last);
      for (final n in ['Preventivi', ...altri]) {
        await tocca(t, nel(0, col('Scegli $n')));
      }
    }

    // un collegamento a una cartella: solo lui, quello che c'è dentro no
    finto.chiamate.clear();
    voce(mio, 'Preventivi').entryType = 2;
    await tocca(t, col('Scegli Preventivi'));
    await tocca(t, nel(0, col('Elimina')));
    expect(chiamate('sessionReadDirToRemoveRecursive'), isEmpty);
    await tocca(t, find.text('Elimina').last);
    expect(tolti(), [(inQui('Preventivi'), false)]);
    await tocca(t, find.text("Togli dall'elenco"));

    // non si può: il motivo sta nella coda
    risponde('sessionRemoveFile', (a) => 'Permission denied (os error 13)');
    await tocca(t, col('Scegli Turni reception.pdf'));
    await tocca(t, nel(1, col('Elimina')));
    await tocca(t, find.text('Elimina').last);
    await gira(t);
    expect(find.text('Non hai il permesso'), findsOneWidget);
    expect(find.text('Eliminato'), findsNothing);
  });

  prova('una cartella che non si legge non si elimina', (t) async {
    finto.fissi['sessionReadDirToRemoveRecursive'] = (Map a) {
      manda(id, 'job_error', {
        'id': '${a['actId']}',
        'file_num': '0',
        'err': 'Permission denied (os error 13)'
      });
      return Future<void>.value();
    };
    await tocca(t, col('Scegli Scansioni'));
    await tocca(t, nel(1, col('Elimina')));
    expect(find.text('Scansioni non si apre. Non hai il permesso'),
        findsOneWidget);
    await tocca(t, find.text('Elimina').last);
    expect(find.byType(Finestrella), findsOneWidget);
    expect(chiamate('sessionRemoveAllEmptyDirs'), isEmpty);
  });

  prova("un'eliminazione lunga si vede e si ferma", (t) async {
    dentro({
      '$la\\Scansioni': [for (var i = 0; i < 9; i++) 'scan $i.pdf']
    });
    finto.fissi['sessionRemoveFile'] = (Map a) => Future<void>.delayed(
        const Duration(milliseconds: 300),
        () => manda(id, 'job_done',
            {'id': '${a['actId']}', 'file_num': '${a['fileNum']}'}));
    risponde('sessionRemoveAllEmptyDirs');
    await tocca(t, col('Scegli Scansioni'));
    await tocca(t, nel(1, col('Elimina')));
    await tocca(t, find.text('Elimina').last);
    await t.pump(const Duration(milliseconds: 700));
    await gira(t);
    expect(find.text('Elimino'), findsOneWidget);
    expect(find.textContaining(' di 9'), findsOneWidget);
    await tocca(t, find.text('Annulla'));
    await t.pump(const Duration(seconds: 1));
    final fatti = chiamate('sessionRemoveFile').length;
    expect(fatti, lessThan(9));
    await t.pump(const Duration(seconds: 3));
    expect(chiamate('sessionRemoveFile'), hasLength(fatti));
    expect(chiamate('sessionRemoveAllEmptyDirs'), isEmpty);
    expect(coda, isEmpty);
  });

  prova('nuova cartella e nome nuovo', (t) async {
    final campo = find.descendant(
        of: find.byType(Finestrella), matching: find.byType(EditableText));
    Future<void> scrivi(String testo) async {
      await t.enterText(campo, testo);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await gira(t);
    }

    risponde('sessionCreateDir');
    risponde('sessionRenameFile');
    await tocca(t, nel(1, col('Altro')));
    await tocca(t, find.text('Nuova cartella'));
    await scrivi('listini'); // su Windows è lo stesso nome di Listini
    expect(find.text("Qui c'è già qualcosa con questo nome"), findsOneWidget);
    await scrivi('a:b');
    expect(find.textContaining('Nel nome non puoi usare'), findsOneWidget);
    await scrivi('Consegne.');
    expect(find.text('Questo nome non si può usare'), findsOneWidget);
    expect(chiamate('sessionCreateDir'), isEmpty);
    await scrivi('Consegne');
    expect(campo, findsNothing);
    final a = chiamate('sessionCreateDir').single;
    expect((a['path'], a['isRemote']), ('$la\\Consegne', true));

    // rinomina: si parte dal nome, senza toccare il tipo
    await tocca(t, col('Scegli Note riunione.txt'));
    await tocca(t, nel(0, col('Rinomina')));
    final c = t.widget<EditableText>(campo).controller;
    expect(c.selection.textInside(c.text), 'Note riunione');
    risponde('sessionRenameFile', (a) => 'Permission denied (os error 13)');
    await scrivi('Note.txt');
    expect(find.text('Non hai il permesso'), findsOneWidget);
    risponde('sessionRenameFile');
    finto.chiamate.clear();
    await scrivi('Note.txt');
    expect(campo, findsNothing);
    final b = chiamate('sessionRenameFile').single;
    expect((b['path'], b['newName'], b['isRemote']),
        (inQui('Note riunione.txt'), 'Note.txt', false));
  });

  prova('con una versione vecchia non si rinomina', versione: '1.2.3',
      (t) async {
    await tocca(t, col('Scegli Logo insegna.svg'));
    expect(col('Rinomina'), findsNothing);
    expect(nel(1, col('Elimina')), findsOneWidget);
  });

  prova("l'ordine e i nascosti restano", (t) async {
    List<String> nomi() =>
        mio.directory.value.entries.map((e) => e.name).toList();
    expect(nomi(), quiFile);
    await tocca(t, nel(0, find.text('Dimensione')));
    expect(nomi().sublist(2), [
      'Foto vetrina.zip',
      'Listino primavera.pdf',
      'Contratto Rossi.docx',
      'Note riunione.txt'
    ]);
    await tocca(t, nel(0, find.text('Dimensione')));
    expect(nomi().sublist(2).first, 'Note riunione.txt');
    // rileggendo la cartella non torna come prima
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Aggiorna'));
    expect(find.text('Elenco aggiornato'), findsOneWidget);
    expect(nomi().sublist(2).first, 'Note riunione.txt');
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Modificato').last);
    expect(nomi(), [
      'Preventivi',
      'Fatture 2026',
      'Listino primavera.pdf',
      'Foto vetrina.zip',
      'Contratto Rossi.docx',
      'Note riunione.txt'
    ]);

    finto.chiamate.clear();
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Mostra i file nascosti'));
    expect(chiamate('sessionReadLocalDirSync').last['showHidden'], true);
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Vai alla cartella personale'));
    expect(chiamate('sessionReadLocalDirSync').last, containsPair('path', qui));
  });

  prova('cercare, e quando non c\'è niente', (t) async {
    // con il fuoco sull'elenco, come sempre quando ci passa sopra il mouse
    await tocca(t, nel(0, find.text('Contratto Rossi.docx')));
    await tocca(t, nel(0, col('Cerca in questa cartella')));
    bool scrive() => t
        .widget<EditableText>(find.byType(EditableText))
        .focusNode
        .hasPrimaryFocus;
    expect(scrive(), isTrue);
    await t.enterText(find.byType(EditableText), 'LI');
    await gira(t);
    expect(scrive(), isTrue);
    expect(nel(0, find.text('Listino primavera.pdf')), findsOneWidget);
    expect(find.text('Preventivi'), findsNothing);
    // prende solo quelli che si vedono
    await tocca(t, nel(0, col('Altro')));
    await tocca(t, find.text('Seleziona tutto'));
    expect(scelti(mio), ['Listino primavera.pdf']);
    await t.enterText(find.byType(EditableText), 'zz');
    await gira(t);
    expect(scelti(mio), isEmpty);
    expect(find.text('Nessun file si chiama così'), findsOneWidget);
    // Invio non ha dove andare: si continua a scrivere
    await tasto(t, LogicalKeyboardKey.enter);
    expect(scrive(), isTrue);
    // Esc svuota, poi chiude
    await tasto(t, LogicalKeyboardKey.escape);
    await tasto(t, LogicalKeyboardKey.escape);
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('Preventivi'), findsOneWidget);

    // con Invio si passa al primo trovato, e ancora Invio lo apre; in un'altra
    // cartella si riparte da tutti
    await tocca(t, nel(0, col('Cerca in questa cartella')));
    await t.enterText(find.byType(EditableText), 'preven');
    await gira(t);
    await tasto(t, LogicalKeyboardKey.enter);
    expect(scelti(mio), ['Preventivi']);
    await tasto(t, LogicalKeyboardKey.enter);
    await gira(t);
    expect(find.byType(EditableText), findsNothing);
    expect(find.textContaining('nome lunghissimo'), findsOneWidget);
  });

  prova('una cartella che non si apre lo dice', (t) async {
    final legge = finto.fissi['sessionReadRemoteDir'];
    finto.fissi['sessionReadRemoteDir'] = (Map a) {
      manda(id, 'job_error', {
        'id': '0',
        'file_num': '0',
        'err': 'Access is denied. (os error 5)'
      });
      return Future<void>.value();
    };
    await tocca(t, col('Apri Scansioni'));
    expect(find.text('Scansioni non si apre'), findsOneWidget);
    expect(find.text('Non hai il permesso'), findsOneWidget);
    await tocca(t, find.text('Torna a Desktop'));
    expect(nel(1, find.text('Scansioni')), findsOneWidget);
    // anche Indietro torna a quella, non a quella ancora prima
    await tocca(t, col('Apri Scansioni'));
    await tocca(t, nel(1, col('Indietro')));
    expect(suo.directory.value.path, la);
    expect(nel(1, find.text('Scansioni')), findsOneWidget);
    await tocca(t, col('Apri Scansioni'));
    finto.fissi['sessionReadRemoteDir'] = legge;
    await tocca(t, find.text('Riprova'));
    expect(suo.directory.value.path, '$la\\Scansioni');
    expect(find.text("Qui non c'è niente"), findsOneWidget);
  });

  prova('una cartella lenta ad aprirsi si aspetta', (t) async {
    double quanto() => t
        .widget<AnimatedOpacity>(nel(1, find.byType(AnimatedOpacity)).first)
        .opacity;
    final legge = finto.fissi['sessionReadRemoteDir'];
    finto.fissi['sessionReadRemoteDir'] = (Map a) => Future<void>.value();
    await tocca(t, col('Apri Scansioni'));
    // si vede ancora quella di prima, sbiadita se dura
    expect(quanto(), 1);
    await gira(t, 4);
    expect(quanto(), .4);
    expect(nel(1, find.text('Listini')), findsOneWidget);
    finto.fissi['sessionReadRemoteDir'] = legge;
    await legge({'path': '$la\\Scansioni'});
    await gira(t);
    expect(quanto(), 1);
    expect(nel(1, find.text('Qui non c\'è niente')), findsOneWidget);
  });

  prova('se cade il collegamento le cartelle restano quelle', (t) async {
    await tocca(t, col('Apri Fatture 2026'));
    await tocca(t, col('Apri Scansioni'));
    manda(id, 'msgbox', {
      'type': 'error',
      'title': 'Connection Error',
      'text': 'Reset by the peer',
      'link': '',
      'hasRetry': 'true'
    });
    await gira(t);
    expect(find.byType(Finestrella), findsOneWidget);
    // dopo un secondo ci riprova da solo
    await gira(t, 20);
    expect(chiamate('sessionReconnect'), hasLength(1));
    await collegato(t, id);
    await t.pump(const Duration(seconds: 2));
    await gira(t);
    expect(find.byType(Finestrella), findsNothing);
    expect(mio.directory.value.path, inQui('Fatture 2026'));
    expect(suo.directory.value.path, '$la\\Scansioni');

    // e dei file che ci sono già si chiede uno alla volta, come prima
    await tocca(t, nel(0, col('Indietro')));
    await tocca(t, col('Scegli Foto vetrina.zip'));
    await tocca(t, col('Scegli Note riunione.txt'));
    await tocca(t, col('Invia, 2'));
    for (final j in coda.toList()) {
      manda(id, 'override_file_confirm', {
        'id': '${j.id}',
        'file_num': '0',
        'read_path': j.jobName,
        'is_upload': 'true',
        'is_identical': 'false'
      });
      await gira(t);
    }
    expect(find.byType(Finestrella), findsOneWidget);
    expect(find.text("C'è già Foto vetrina.zip"), findsOneWidget);
    await tocca(t, find.text('Ferma tutto'));
  });

  prova('se cade con una domanda aperta non vale come risposta', (t) async {
    final nomi = quiFile.sublist(2);
    for (final n in nomi) {
      await tocca(t, nel(0, col('Scegli $n')));
    }
    // uno lasciato fermo l'altra volta: al ritorno riparte anche lui
    manda(id, 'load_last_job', {
      'value': jsonEncode({
        'remote': '$la\\Turni.pdf',
        'to': inQui('Turni.pdf'),
        'show_hidden': false,
        'file_num': 0,
        'is_remote': true
      })
    });
    await gira(t);
    final fermo = coda.single;
    await tocca(t, col('Invia, 4'));
    final lavori = coda.where((j) => j != fermo).toList();
    void chiede() {
      for (final j in lavori) {
        manda(id, 'override_file_confirm', {
          'id': '${j.id}',
          'file_num': '0',
          'read_path': j.jobName,
          'is_upload': 'true',
          'is_identical': 'false'
        });
      }
    }

    Future<void> cade() async {
      manda(id, 'msgbox', {
        'type': 'error',
        'title': 'Connection Error',
        'text': 'Reset by the peer',
        'link': '',
        'hasRetry': 'true'
      });
      await gira(t);
      // sopra l'errore non resta niente a cui rispondere, né sopra l'attesa
      expect(find.byType(Finestrella), findsOneWidget);
      expect(find.textContaining("C'è già"), findsNothing);
      // la seconda volta ci riprova dopo due secondi
      await gira(t, 40);
      expect(find.byType(Finestrella), findsOneWidget);
      expect(find.textContaining("C'è già"), findsNothing);

      // al ritorno il nucleo riprende da solo i lavori, con gli stessi numeri
      await collegato(t, id);
      for (final j in coda) {
        manda(id, 'load_last_job', {
          'value': jsonEncode({
            'id': j.id,
            'remote': '$la\\${j.fileName}',
            'to': j.jobName,
            'show_hidden': false,
            'file_num': 0,
            'is_remote': j.isRemoteToLocal,
            'auto_start': true
          })
        });
      }
      await gira(t);
      expect(coda, hasLength(5));
      expect(fermo.state, JobState.inProgress);
      chiede();
      await gira(t);
      expect(find.byType(Finestrella), findsOneWidget);
    }

    chiede();
    await gira(t);
    expect(find.text("C'è già Contratto Rossi.docx"), findsOneWidget);
    await cade();
    // nemmeno con «per tutti» già scelto
    await tocca(t, find.text('Fai così per tutti'));
    await cade();
    expect(chiamate('sessionSetConfirmOverrideFile'), isEmpty);
    await tocca(t, find.text('Fai così per tutti'));
    await tocca(t, find.text('Sostituisci'));
    expect(find.byType(Finestrella), findsNothing);
    expect([
      for (final a in chiamate('sessionSetConfirmOverrideFile'))
        (a['actId'], a['needOverride'])
    ], [
      for (final j in lavori) (j.id, true)
    ]);
  });

  prova('un computer che riceve soltanto', (t) async {
    const motivo = 'Quel computer riceve file, ma non ne lascia prendere, '
        'eliminare o rinominare.';
    await tocca(t, col('Scegli Logo insegna.svg'));
    await tocca(t, col('Ricevi, 1'));
    manda(id, 'job_error', {
      'id': '${coda.single.id}',
      'file_num': '0',
      'err': 'one-way-file-transfer-tip'
    });
    await gira(t);
    expect(find.text('Non riusciti: 1'), findsOneWidget);
    await tocca(t, col('Tutti i trasferimenti').first);
    expect(find.text(motivo), findsOneWidget);
    risponde('sessionRenameFile', (_) => 'one-way-file-transfer-tip');
    await tocca(t, col('Scegli Logo insegna.svg'));
    await tocca(t, col('Rinomina'));
    await t.enterText(find.byType(EditableText), 'Logo.svg');
    await tocca(t, find.text('Salva'));
    expect(
        find.descendant(
            of: find.byType(Finestrella), matching: find.text(motivo)),
        findsOneWidget);
  });

  prova('con migliaia di file si costruiscono solo le righe in vista',
      (t) async {
    cartelle[mia('/tanti')] = [
      for (var i = 0; i < 5000; i++) ('file ${i + 10000}.txt', 4, i, 0)
    ];
    addTearDown(() => cartelle.remove(mia('/tanti')));
    await mio.openDirectory(mia('/tanti'));
    await gira(t);
    expect(find.textContaining('.txt').evaluate().length, lessThan(40));
    final tempo = Stopwatch()..start();
    for (final per in ['Dimensione', 'Modificato', 'Nome']) {
      await tocca(t, nel(0, find.text(per)));
    }
    expect(tempo.elapsedMilliseconds, lessThan(4000));
    // le frecce portano in vista la riga
    await tocca(t, nel(0, find.textContaining('.txt').first));
    await tasto(t, LogicalKeyboardKey.end);
    expect(scelti(mio), ['file 14999.txt']);
    expect(find.text('file 14999.txt'), findsOneWidget);
    await tasto(t, LogicalKeyboardKey.home);
    expect(find.text('file 10000.txt'), findsOneWidget);
    // un'altra cartella si guarda dall'inizio
    await tasto(t, LogicalKeyboardKey.end);
    await mio.openDirectory(qui);
    await gira(t);
    expect(find.text('Fatture 2026'), findsOneWidget);
  });

  prova('da un telefono Android', sistema: 'Android', (t) async {
    const radice = '/@rustdesk/tree/abc/Documenti';
    cartelle['$radice/Foto'] = [('a:b.jpg', 4, 10, 1)];
    addTearDown(() => cartelle.remove('$radice/Foto'));
    await suo.openDirectory('$radice/Foto');
    await gira(t);
    expect(suo.options.value.isWindows, isFalse);
    // del percorso si vede solo quello che capisce chi lo legge
    await tocca(t, col('Cambia cartella, Foto'));
    expect(col('Documenti/Foto'), findsOneWidget);
    await tocca(t, find.text('Documenti').last);
    expect(suo.directory.value.path, radice);
    // sopra non si va
    await tocca(t, col('Cambia cartella, Documenti').last);
    expect(find.text('Dischi'), findsNothing);
  });

  prova('stringendo la finestra non si perde niente', (t) async {
    Future<void> larga(double l) async {
      t.view.physicalSize = Size(l, 700) * 2;
      await gira(t);
    }

    await tocca(t, nel(1, col('Cerca in questa cartella')));
    await t.enterText(find.byType(EditableText), 'o');
    await gira(t);
    await tocca(t, col('Scegli Scansioni'));
    await tocca(t, col('Scegli Foto vetrina.zip'));
    await larga(480);
    // parte da questo computer, dell'altro si vede quanti ne sono scelti
    expect(find.text('Foto vetrina.zip'), findsOneWidget);
    expect(find.text('Scansioni'), findsNothing);
    await tocca(t, find.text('Ufficio-Reception (1)'));
    expect(find.text('Scansioni'), findsOneWidget);
    expect(find.text('Listini'), findsNothing);
    expect(find.text('Foto vetrina.zip'), findsNothing);
    await larga(1000);
    expect(
        t.widget<EditableText>(find.byType(EditableText)).controller.text, 'o');
    expect(scelti(suo), ['Scansioni']);
    expect(scelti(mio), ['Foto vetrina.zip']);
  });

  // a ogni larghezza c'è tutto, anche con parole più lunghe e da destra
  for (final (come, parole, daDestra) in [
    ('', false, false),
    (' con parole lunghe', true, false),
    (' da destra a sinistra', false, true)
  ]) {
    for (final (l, a) in [
      (1200.0, 760.0),
      (1000.0, 700.0),
      (760.0, 600.0),
      (759.0, 600.0),
      (600.0, 560.0),
      (440.0, 520.0)
    ]) {
      prova('larga ${l.round()}$come',
          misura: Size(l, a), parole: parole, daDestra: daDestra, (t) async {
        // su Windows non c'è il bordo di un punto per lato
        final due = l >= (suWindows ? perDue : perDue + 2);
        expect(find.byType(Pannello), due ? findsNWidgets(2) : findsOneWidget);
        void controlla(String cosa) {
          expect(persi(t, Size(l, a)), isEmpty, reason: cosa);
          // le parole lunghe si possono accorciare, ma non nei pulsanti
          if (!parole) expect(tagliate(t), isEmpty, reason: cosa);
        }

        controlla('niente di scelto');
        mio.selectedItems.add(voce(mio, 'Note riunione.txt'));
        suo.selectedItems.add(voce(suo, 'Logo insegna.svg'));
        await gira(t);
        controlla('scelti');
        mio.sendFiles(mio.selectedItems, suo.directoryData());
        await gira(t);
        final id1 = coda.single.id;
        peso(id1, 150 * 1024 * 1024);
        manda(id, 'job_progress', {
          'id': '$id1',
          'file_num': '0',
          'speed': '${88 * 1024 * 1024}',
          'finished_size': '${149 * 1024 * 1024}'
        });
        await gira(t);
        controlla('coda');
        await tocca(t, col(Finto.traduci('All transfers')).first);
        controlla('coda aperta');
        manda(id, 'job_error', {'id': '$id1', 'file_num': '0', 'err': 'no'});
        await gira(t);
        controlla('errore');
        if (!due) {
          // anche dell'altro lato si vede quanti ne sono scelti
          await tocca(t, find.text('Ufficio-Reception (1)'));
          expect(find.text('Listini'), findsOneWidget);
          controlla('altro lato');
        }
      });
    }
  }

  prova('con i trasferimenti aperti si vede almeno un file intero',
      misura: const Size(440, 608), (t) async {
    for (final n in quiFile.sublist(2)) {
      await t.ensureVisible(col('Scegli $n'));
      await tocca(t, col('Scegli $n'));
    }
    await tocca(t, col('Invia, 4'));
    await tocca(t, col('Tutti i trasferimenti').first);
    await tocca(t, col('Cerca in questa cartella'));
    expect(coda, hasLength(4));
    expect(
        t
            .getSize(find
                .descendant(
                    of: find.byType(Pannello), matching: find.byType(ListView))
                .first)
            .height,
        greaterThan(42));
    // uno scatto di rotella su Windows sono 100 punti: niente resta saltato
    expect(
        t
            .getSize(find.descendant(
                of: find.byType(Coda), matching: find.byType(ListView)))
            .height,
        greaterThanOrEqualTo(100));
  });

  prova('nomi e percorsi lunghissimi', misura: const Size(440, 520), (t) async {
    final lunga = mia('/${'cartella con un nome lungo/' * 20}ultima cartella');
    cartelle[lunga] = [
      ('${'nome lunghissimo ' * 12}.txt', 4, 1 << 50, 9000),
      ('${'x' * 200}', 0, 0, 1)
    ];
    addTearDown(() => cartelle.remove(lunga));
    await mio.openDirectory(lunga);
    await gira(t);
    expect(find.text('ultima cartella'), findsOneWidget);
    expect(find.text('1024\u{a0}TB'), findsOneWidget);
    await tocca(t, col('Cambia cartella, ultima cartella'));
    // l'elenco è lungo ma sta nella finestra, e in cima c'è tutto il percorso
    expect(col(lunga), findsOneWidget);
    final p = t.getRect(col(lunga));
    expect(p.left >= 0 && p.right <= 440, isTrue);
    await tasto(t, LogicalKeyboardKey.escape);
    await tocca(t, find.textContaining('nome lunghissimo'));
    await tocca(t, col('Elimina'));
    expect(find.textContaining('Eliminare nome lunghissimo'), findsOneWidget);
    await tocca(t, find.text('Annulla'));
    expect(find.byType(Finestrella), findsNothing);
  });

  prova('da destra i percorsi restano leggibili', daDestra: true, (t) async {
    await tocca(t, col('Cambia cartella, Desktop'));
    expect(find.text('\u2068C:\\\u2069'), findsOneWidget);
    // questo computer sta a destra, dove si comincia a leggere
    expect(t.getCenter(find.byType(Pannello).at(0)).dx, greaterThan(500));
  });

  if (suWindows) {
    prova('su Windows ci sono i dischi anche di qui', (t) async {
      await tocca(t, col('Cambia cartella, Documenti'));
      String icona(String voce) => t
          .widget<Icona>(find
              .descendant(
                  of: find.ancestor(
                      of: find.text(voce), matching: find.byType(Tocco)),
                  matching: find.byType(Icona))
              .first)
          .nome;
      expect([
        for (final v in ['Questo PC', 'D:', 'Users']) icona(v)
      ], [
        'pc',
        'disco',
        'cartella'
      ]);
      await tocca(t, find.text('D:'));
      expect(mio.directory.value.path, r'D:\');
      await tocca(t, nel(0, col('Cambia cartella, ${r'D:\'}')));
      await tocca(t, find.text('Questo PC'));
      expect(mio.directory.value.path, '/');
      await tocca(t, nel(0, col('Altro')));
      expect(
          t
              .widget<Tocco>(find.ancestor(
                  of: find.text('Nuova cartella'),
                  matching: find.byType(Tocco)))
              .vai,
          isNull);
    });

    prova('su Windows la finestra può essere piccolissima',
        misura: const Size(290, 380), (t) async {
      await tocca(t, find.text('Fatture 2026'));
      await t.ensureVisible(col('Invia, 1'));
      await gira(t);
      await tocca(t, col('Invia, 1'));
      expect(chiamate('sessionSendFiles'), hasLength(1));
      await t.ensureVisible(find.text('Annulla'));
      await gira(t);
      await tocca(t, find.text('Annulla'));
      expect(coda, isEmpty);
    });
  }

  test('il totale della coda è quello vero', () {
    JobProgress l(JobState stato,
            {int byte = 0,
            int fatti = 0,
            double velocita = 0,
            bool riceve = false,
            String err = '',
            JobType tipo = JobType.transfer}) =>
        JobProgress()
          ..type = tipo
          ..state = stato
          ..totalSize = byte
          ..finishedSize = fatti
          ..speed = velocita
          ..recvJobRes = fatti > 0
          ..isRemoteToLocal = riceve
          ..err = err;
    var t = Totale([
      l(JobState.done, byte: 1000),
      l(JobState.inProgress, byte: 2000, fatti: 500, velocita: 10),
      l(JobState.inProgress, byte: 1000),
      l(JobState.error, byte: 9000),
      l(JobState.paused, byte: 9000),
      l(JobState.done, byte: 9000, err: 'cancel'),
      l(JobState.done, byte: 9000, err: 'skipped')
    ]);
    expect(t.conta, (2, 3));
    expect(t.parte, 1500 / 4000);
    expect((t.velocita, t.invio, t.ricevo), (10, true, false));
    expect((t.sbagliati, t.interrotti), (1, 1));
    // uno ancora in moto: mai il cento per cento
    t = Totale([l(JobState.inProgress, byte: 10, fatti: 10, riceve: true)]);
    expect((t.parte, t.ricevo), (.99, true));
    // file vuoti: si contano
    t = Totale([l(JobState.done), l(JobState.inProgress)]);
    expect(t.parte, .5);
    t = Totale([l(JobState.done), l(JobState.error)]);
    expect((t.conta, t.parte), ((1, 2), .5));
    // solo interrotti: niente barra
    t = Totale([l(JobState.paused)]);
    expect((t.conta, t.parte), ((0, 0), null));
  });

  testWidgets('date e dimensioni', (t) async {
    late MaterialLocalizations it, en;
    finto.fissi['mainGetLocalOption'] = 'it';
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      it = linguaDi(context);
      en = MaterialLocalizations.of(context);
      return const SizedBox();
    })));
    final ora = DateTime(2026, 1, 1, 0, 30);
    expect(giornoDi(DateTime(2026, 1, 1), it, ora), 'oggi');
    expect(giornoDi(DateTime(2025, 12, 31, 23, 59), it, ora), 'ieri');
    expect(giornoDi(DateTime(2025, 12, 18), it, ora), '18 dic 2025');
    expect(
        giornoDi(DateTime(2026, 12, 18), it, DateTime(2026, 12, 30)), '18 dic');
    expect([
      for (final b in [0, 1023, 1024, 2516582, 155189248, 1 << 30])
        quantoPesa(b, it).replaceAll('\u{a0}', ' ')
    ], [
      '0 B',
      '1023 B',
      '1 KB',
      '2,4 MB',
      '148 MB',
      '1 GB'
    ]);
    expect(quantoPesa(2516582, en), '2.4\u{a0}MB');
    // i nomi scelti nell'app e quelli che dà il sistema
    for (final (nome, atteso) in [
      ('it', '18 dic'),
      ('de_DE.UTF-8', '18. Dez.'),
      ('en_GB', '18 Dec'),
      ('en-US', 'Dec 18'),
      ('pt-br', '18 de dez.'),
      ('zh-Hans-CN', '12月18日'),
      ('kz', '18 жел.'),
      // i nostri testi serbi sono in latino
      ('sr_RS', '18. dec'),
      ('nn_NO', '18. des.')
    ]) {
      late MaterialLocalizations l;
      final lingua = linguaFlutter(nome);
      expect(GlobalMaterialLocalizations.delegate.isSupported(lingua), isTrue);
      GlobalMaterialLocalizations.delegate.load(lingua).then((x) => l = x);
      expect(l.formatShortMonthDay(DateTime(2026, 12, 18)), atteso,
          reason: nome);
    }
  });

  testWidgets('si chiede una cosa per volta, e chiusa la scheda più niente',
      (t) async {
    final giro = _Giro(), aperte = <Completer<void>>[];
    Future<void> chiede(int _) => (aperte..add(Completer())).last.future;
    const attimo = Duration(milliseconds: 150);
    await giro.onReady();
    giro.pushEvent(_Domanda(chiede));
    await t.pump(attimo);
    // si ricollega mentre una è aperta
    await giro.onReady();
    giro.pushEvent(_Domanda(chiede));
    await t.pump(attimo);
    expect(aperte, hasLength(1));
    aperte.first.complete();
    await t.pump(attimo);
    expect(aperte, hasLength(2));
    // e se resta un orologio acceso la prova non passa
    await giro.close();
    aperte.last.complete();
    await t.pump(attimo);
  });
}

class _Giro extends BaseEventLoop<int, int> {}

class _Domanda extends BaseEvent<int, int> {
  _Domanda(this.chiede) : super(0, 0);
  final Future<void> Function(int) chiede;
  @override
  EventCallback<int> findCallback(int type) => chiede;
}
