import 'dart:convert';

import 'package:dash_chat_2/dash_chat_2.dart' show ChatMessage, ChatUser;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart' hide isLinux, isWindows;
import 'package:flutter_hbb/common.dart' as app show isLinux, isWindows;
import 'package:flutter_hbb/common/widgets/overlay.dart';
import 'package:flutter_hbb/desktop/casa/chat.dart';
import 'package:flutter_hbb/desktop/casa/computer.dart' show Schermo;
import 'package:flutter_hbb/desktop/casa/intorno_sessione.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'collegata.dart';
import 'finto.dart';

// CondividOS: quello che sta intorno all'immagine dell'altro computer: chat,
// chiamata a voce, foto dello schermo, dati del collegamento, tasti Android.

const id = '905771320';

/// Il sistema su cui girano le prove, o quello che si finge.
final questo = TargetPlatformVariant.only(app.isWindows
    ? TargetPlatform.windows
    : app.isLinux
        ? TargetPlatform.linux
        : TargetPlatform.macOS);

ChatModel get chat => ffiDi(id).chatModel;

List<Map<String, dynamic>> chiamate(String nome) => [
      for (final (n, a) in finto.chiamate)
        if (n == nome) a
    ];

Finder pulsante(String dire) => find.byWidgetPredicate((w) =>
    (w is PulsanteIcona && w.dire == dire) ||
    (w is Pulsante && w.testo == dire));

Future<void> premi(WidgetTester t, Finder cosa) async {
  await t.tap(cosa, kind: PointerDeviceKind.mouse);
  await gira(t);
}

/// Il riquadro con lo sfondo che contiene [cosa].
Rect riquadro(WidgetTester t, Finder cosa) => t.getRect(find
    .ancestor(
        of: cosa,
        matching: find.byWidgetPredicate((w) =>
            (w is Container && w.decoration != null) || w is DecoratedBox))
    .first);

Rect pannello(WidgetTester t) => riquadro(t, find.byType(Chat));

/// Dove si vede l'altro computer, senza schede e bordi della finestra.
Rect pagina(WidgetTester t) => t.getRect(find.byType(BlockableOverlay));

/// Trascina col mouse a piccoli passi, come succede davvero.
Future<void> trascina(WidgetTester t, Finder cosa, Offset di) async {
  final m =
      await t.startGesture(t.getCenter(cosa), kind: PointerDeviceKind.mouse);
  for (var i = 0; i < 40; i++) {
    await m.moveBy(di / 40);
    await t.pump();
  }
  await m.up();
  await gira(t, 12);
}

Future<void> apri(WidgetTester t,
    {Size misura = const Size(1000, 700),
    Finestra quale = Finestra.sessione,
    String sistema = 'Windows',
    bool chiaro = false,
    bool daDestra = false,
    Map<String, bool> permessi = const {},
    Map<String, dynamic> fissi = const {}}) async {
  t.platformDispatcher.localesTestValue = const [Locale('it')];
  addTearDown(t.platformDispatcher.clearLocalesTestValue);
  draggablePositions.load();
  await apriCollegata(t, quale, misura, chiaro: chiaro, daDestra: daDestra);
  finto.fissi.addAll(fissi);
  await collegato(t, id, sistema: sistema, permessi: permessi);
  await immagine(t, id);
  finto.chiamate.clear();
}

Future<void> arriva(WidgetTester t, String testo) async {
  manda(id, 'chat_client_mode', {'text': testo});
  await gira(t);
}

/// Come il pulsante Chat della barra dei comandi.
Future<void> apriChat(WidgetTester t) async {
  chat.changeCurrentKey(MessageKey(id, ChatModel.clientModeID));
  chat.toggleChatOverlay();
  await gira(t);
}

/// Il mouse che resta dov'è: [t.tap] lo farebbe sparire.
Future<TestGesture> mouse(WidgetTester t, Offset dove) async {
  final m = await t.createGesture(kind: PointerDeviceKind.mouse);
  await m.addPointer(location: dove);
  addTearDown(m.removePointer);
  await gira(t);
  return m;
}

/// La finestra del sistema per scegliere dove salvare.
class _Scegli extends FilePicker {
  String? dove = '/Users/giulia/foto.png';

  @override
  Future<String?> saveFile(
          {String? dialogTitle,
          String? fileName,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          bool lockParentWindow = false}) async =>
      dove;
}

void main() {
  setUpAll(preparaFinto);
  setUp(() {
    finto.opzioni.clear();
    finto.chiamate.clear();
  });

  testWidgets(
      'un messaggio apre la chat; i miei da una parte, i suoi dall\'altra',
      (t) async {
    await apri(t);
    expect(find.byType(PannelloChat), findsNothing);
    await arriva(t, 'Ciao, il listino è aperto');
    expect(chat.chatAperta.value, isTrue);
    expect(chat.inputNode.hasFocus, isTrue);
    expect(pannello(t).width, 300);

    await t.enterText(find.byType(TextField), 'Sì');
    await premi(t, pulsante('Invia'));
    expect(chiamate('sessionSendChat').single['text'], 'Sì');
    expect(chat.textController.text, isEmpty);
    // vuoto non parte
    await premi(t, pulsante('Invia'));
    expect(chiamate('sessionSendChat'), hasLength(1));

    final p = pannello(t),
        suo = riquadro(t, find.text('Ciao, il listino è aperto')),
        mio = riquadro(t, find.text('Sì'));
    expect(suo.left, p.left + 8);
    expect(mio.right, p.right - 8);
    expect(mio.top, greaterThan(suo.bottom));
    for (final r in [suo, mio]) {
      expect(r.width, lessThanOrEqualTo((p.width - 16) * .82 + .1));
    }
    expect(
        (t
                .widget<Container>(find
                    .ancestor(
                        of: find.text('Sì'), matching: find.byType(Container))
                    .first)
                .decoration as BoxDecoration)
            .color,
        Colori.v);

    await premi(t, pulsante('Chiudi la chat'));
    expect(find.byType(PannelloChat), findsNothing);
    // chiusa, i messaggi restano
    await arriva(t, 'Fatto');
    expect(find.text('Sì'), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('Invio manda, Maiusc e Invio va a capo, Esc chiude', (t) async {
    await apri(t);
    await apriChat(t);
    Future<void> tasto(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await gira(t, 2);
    }

    List mandati() => [for (final a in chiamate('sessionSendChat')) a['text']];
    await t.enterText(find.byType(TextField), 'uno');
    await tasto(LogicalKeyboardKey.enter);
    expect(mandati(), ['uno']);
    await t.enterText(find.byType(TextField), 'due');
    // la prova non sa fingere quello del tastierino di Windows
    await tasto(app.isWindows
        ? LogicalKeyboardKey.enter
        : LogicalKeyboardKey.numpadEnter);
    expect(mandati(), ['uno', 'due']);

    for (final maiusc in [
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight
    ]) {
      await t.enterText(find.byType(TextField), 'tre');
      await t.sendKeyDownEvent(maiusc);
      await tasto(LogicalKeyboardKey.enter);
      await t.sendKeyUpEvent(maiusc);
      expect(mandati(), hasLength(2));
    }

    // la parola che si sta componendo: né Invio né Esc sono per la chat
    chat.textController.value = const TextEditingValue(
        text: 'かな',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2));
    await tasto(LogicalKeyboardKey.enter);
    await tasto(LogicalKeyboardKey.escape);
    expect(mandati(), hasLength(2));
    expect(chat.chatAperta.value, isTrue);

    chat.textController.clear();
    await tasto(LogicalKeyboardKey.escape);
    expect(chat.chatAperta.value, isFalse);
    expect(find.byType(PannelloChat), findsNothing);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('scrivendo in chat i tasti non vanno all\'altro computer',
      (t) async {
    await apri(t, fissi: {'mainGetInputSource': 'Input source 2'});
    stateGlobal.getInputSource(force: true);
    addTearDown(() {
      finto.fissi['mainGetInputSource'] = 'Input source 1';
      stateGlobal.getInputSource(force: true);
    });
    stateGlobal.isFocused.value = true;
    final m = await mouse(t, const Offset(300, 400));
    Future<int> partiti(LogicalKeyboardKey k) async {
      finto.chiamate.clear();
      await t.sendKeyEvent(k);
      await gira(t, 2);
      // su Linux sono i tasti grezzi
      return chiamate('sessionHandleFlutterKeyEvent').length +
          chiamate('sessionHandleFlutterRawKeyEvent').length;
    }

    expect(await partiti(LogicalKeyboardKey.keyA), 2, reason: 'giù e su');

    await arriva(t, 'Ciao');
    expect(chat.isWindowFocus.value, isTrue);
    expect(await partiti(LogicalKeyboardKey.keyB), 0);
    // e nemmeno il mouse, finché non si clicca fuori
    await m.moveTo(const Offset(320, 420));
    await gira(t);
    expect(await partiti(LogicalKeyboardKey.keyC), 0);

    await m.down(const Offset(320, 420));
    await m.up();
    await gira(t);
    await m.moveTo(const Offset(330, 430));
    await gira(t);
    expect(chat.isWindowFocus.value, isFalse);
    expect(chat.chatAperta.value, isTrue, reason: 'la chat resta aperta');
    expect(await partiti(LogicalKeyboardKey.keyD), 2);

    // un clic qualsiasi sulla chat, anche sulla testata, e si torna a scrivere
    await m.moveTo(t.getCenter(find.text('Chat').last));
    await m.down(t.getCenter(find.text('Chat').last));
    await m.up();
    await gira(t);
    expect(chat.inputNode.hasFocus, isTrue);
    expect(await partiti(LogicalKeyboardKey.keyE), 0);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('chi rilegge i messaggi di prima non perde il segno', (t) async {
    await apri(t);
    for (var i = 1; i <= 12; i++) {
      await arriva(t, 'Messaggio $i');
    }
    final p = pannello(t);
    double alto(String testo) => t.getTopLeft(find.text(testo)).dy;
    bool siVede(String testo) =>
        alto(testo) > p.top + 40 && alto(testo) < p.bottom - 60;
    expect(siVede('Messaggio 12'), isTrue, reason: 'si parte dal fondo');
    expect(siVede('Messaggio 1'), isFalse);

    // in fondo si seguono i nuovi
    await arriva(t, 'Messaggio 13');
    expect(siVede('Messaggio 13'), isTrue);

    final rotella = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(t.getCenter(find.text('Messaggio 12')));
    await t.sendEventToBinding(rotella.scroll(const Offset(0, -150)));
    await gira(t);
    final prima = alto('Messaggio 9');
    await arriva(t, 'Messaggio 14\nsu due righe');
    expect(alto('Messaggio 9'), closeTo(prima, .5));
    // ma quello che si scrive si vede
    await t.enterText(find.byType(TextField), 'Eccomi');
    await premi(t, pulsante('Invia'));
    expect(siVede('Eccomi'), isTrue);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('il campo cresce fino a quattro righe', (t) async {
    await apri(t);
    await apriChat(t);
    double campo() => riquadro(t, find.byType(TextField)).height;
    expect(campo(), 42);
    await t.enterText(find.byType(TextField), 'a\nb\nc\nd');
    await gira(t);
    expect(campo(), 102);
    await t.enterText(find.byType(TextField), 'a\nb\nc\nd\ne\nf');
    await gira(t);
    expect(campo(), 102);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('un link si apre; se il sistema non può si copia', (t) async {
    final canali = t.binding.defaultBinaryMessenger;
    const apre = MethodChannel('plugins.flutter.io/url_launcher');
    final aperti = [], copiati = [];
    canali.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiati.add(c.arguments['text']);
      return null;
    });
    canali.setMockMethodCallHandler(apre, (c) async {
      if (c.method == 'launch') aperti.add(c.arguments['url']);
      return true;
    });
    addTearDown(() {
      canali.setMockMethodCallHandler(SystemChannels.platform, null);
      canali.setMockMethodCallHandler(apre, null);
    });
    await apri(t);
    await arriva(
        t, 'È qui: https://condividos.com/listino, oppure www.condividos.com.');
    await premi(t, find.text('https://condividos.com/listino'));
    await premi(t, find.text('www.condividos.com'));
    expect(aperti,
        ['https://condividos.com/listino', 'https://www.condividos.com']);
    expect(copiati, isEmpty);

    // come nelle finestre dei collegamenti su Windows
    canali.setMockMethodCallHandler(
        apre, (_) => throw MissingPluginException());
    await premi(t, find.text('www.condividos.com'));
    expect(copiati, ['www.condividos.com']);
    expect(find.text('Link copiato'), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('la chiamata a voce, dalla richiesta alla fine', (t) async {
    await apri(t, fissi: {
      'mainGetSoundInputs':
          Future<List<String>>.value(['Microfono integrato', 'Cuffie']),
      'getVoiceCallInputDevice': Future<String>.value('Microfono integrato')
    });
    await apriChat(t);
    await premi(t, pulsante('Chiama a voce'));
    expect(chiamate('sessionRequestVoiceCall'), hasLength(1));

    manda(id, 'on_voice_call_waiting');
    await gira(t);
    expect(find.text('Aspetto che risponda'), findsOneWidget);
    expect(pulsante('Chiama a voce'), findsNothing);
    await premi(t, pulsante('Annulla'));
    expect(chiamate('sessionCloseVoiceCall'), hasLength(1));

    manda(id, 'on_voice_call_started');
    await gira(t, 12);
    expect(find.text('In chiamata'), findsOneWidget);
    expect(find.text('Microfono integrato'), findsOneWidget);
    await premi(t, find.byType(Tendina<String>));
    await premi(t, find.text('Cuffie').last);
    final scelta = chiamate('setVoiceCallInputDevice').single;
    expect((scelta['isCm'], scelta['device']), (false, 'Cuffie'));
    await premi(t, pulsante('Riaggancia'));
    expect(chiamate('sessionCloseVoiceCall'), hasLength(2));

    manda(id, 'on_voice_call_closed', {'reason': ''});
    await gira(t);
    expect(find.text('In chiamata'), findsNothing);
    expect(pulsante('Chiama a voce'), findsOneWidget);

    // chiusa la chat, una chiamata chiesta dalla barra la riapre
    chat.hideChatWindowOverlay();
    await gira(t);
    manda(id, 'on_voice_call_waiting');
    await gira(t);
    expect(find.text('Aspetto che risponda'), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('si chiama anche senza il permesso dell\'audio', (t) async {
    await apri(t, permessi: {'audio': false});
    await apriChat(t);
    await premi(t, pulsante('Chiama a voce'));
    expect(chiamate('sessionRequestVoiceCall'), hasLength(1));
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('la chat aperta resta quando la pagina si rifà', (t) async {
    await apri(t);
    await arriva(t, 'Ciao');
    await t.enterText(find.byType(TextField), 'a metà');
    // al ricollegamento l'immagine sparisce e poi torna
    ffiDi(id).ffiModel.waitForFirstImage.value = true;
    await gira(t);
    ffiDi(id).ffiModel.waitForFirstImage.value = false;
    await gira(t);
    expect(find.byType(PannelloChat), findsOneWidget);
    expect(find.text('Ciao'), findsOneWidget);
    expect(chat.textController.text, 'a metà');
    expect(chat.inputNode.hasFocus, isTrue);
    await premi(t, pulsante('Chiudi la chat'));
    expect(find.byType(PannelloChat), findsNothing);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('un messaggio in un\'altra scheda non ruba la tastiera',
      (t) async {
    const altra = '440916285';
    await apri(t);
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'mixin.one/flutter_multi_window_channel',
        const StandardMethodCodec()
            .encodeMethodCall(MethodCall('new_remote_desktop', {
          'fromWindowId': 0,
          'arguments': jsonEncode({'id': altra})
        })),
        (_) {});
    await gira(t);
    await collegato(t, altra);
    await immagine(t, altra);
    final schede = Get.find<DesktopTabController>();
    expect(schede.state.value.selectedTabInfo.key, altra);

    final prima = FocusManager.instance.primaryFocus;
    await arriva(t, 'Ciao');
    expect(FocusManager.instance.primaryFocus, prima);
    expect(ffiDi(altra).chatModel.chatAperta.value, isFalse);

    // guardando la sua scheda si può rispondere subito
    schede.jumpToByKey(id);
    await gira(t);
    expect(find.text('Ciao'), findsOneWidget);
    expect(chat.inputNode.hasFocus, isTrue);
    // e andando via non si scrive in una chat che non si vede, né si preme il
    // pulsante a cui si era arrivati con Tab
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    schede.jumpToByKey(altra);
    await gira(t);
    expect(
        FocusManager.instance.primaryFocus!.context!
            .findAncestorWidgetOfExactType<PannelloChat>(),
        isNull);

    // chiudere le schede con la chat aperta e una foto in attesa
    manda(id, 'screenshot', {'msg': ''});
    schede.jumpToByKey(id);
    await gira(t);
    expect(pulsante('Salva'), findsOneWidget);
    schede.closeBy(altra);
    await gira(t);
    expect(chat.inputNode.hasFocus, isTrue);
    schede.closeBy(id);
    await gira(t);
    expect(schede.state.value.tabs, isEmpty);
    expect(FfiModel.fotoPronta.value, isNull);
    expect(t.takeException(), isNull);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('si seleziona e si copia un messaggio', (t) async {
    await apri(t);
    await arriva(t, 'Il listino è sulla scrivania');
    final testo = t.getRect(find.text('Il listino è sulla scrivania'));
    final m =
        await t.startGesture(testo.centerLeft, kind: PointerDeviceKind.mouse);
    await t.pump();
    await m.moveTo(testo.center);
    await t.pump();
    await m.moveTo(testo.centerRight + const Offset(20, 0));
    await t.pump();
    await m.up();
    await gira(t);
    String? copiato;
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiato = c.arguments['text'];
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final comando = app.isWindows || app.isLinux
        ? LogicalKeyboardKey.controlLeft
        : LogicalKeyboardKey.metaLeft;
    await t.sendKeyDownEvent(comando);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await t.sendKeyUpEvent(comando);
    await gira(t);
    expect(copiato, 'Il listino è sulla scrivania');
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('con Tab si arriva a tutto, e si resta nella chat', (t) async {
    await apri(t);
    await arriva(t, 'Guarda https://condividos.com');
    final visti = <String>{};
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await gira(t, 2);
      final c = FocusManager.instance.primaryFocus!.context!;
      expect(c.findAncestorWidgetOfExactType<PannelloChat>(), isNotNull);
      visti.add(c.findAncestorWidgetOfExactType<PulsanteIcona>()?.dire ??
          (c.findAncestorWidgetOfExactType<TextField>() != null
              ? 'campo'
              : 'link'));
    }
    expect(
        visti, {'Chiama a voce', 'Chiudi la chat', 'link', 'campo', 'Invia'});
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('il pannello sta sempre dentro la finestra', (t) async {
    await apri(t, misura: const Size(440, 520));
    for (var i = 0; i < 6; i++) {
      await arriva(t, 'Un messaggio abbastanza lungo da andare a capo, il $i');
    }
    manda(id, 'on_voice_call_started');
    manda(id, 'screenshot', {'msg': ''});
    await gira(t, 12);
    void dentro() {
      final p = pannello(t), f = pagina(t);
      expect(p.left, greaterThanOrEqualTo(f.left + 14));
      expect(p.right, lessThanOrEqualTo(f.right - 14));
      expect(p.bottom, lessThanOrEqualTo(f.bottom - 14));
      expect(p.top, greaterThanOrEqualTo(f.top + 62));
      expect(riquadro(t, find.byType(TextField)).bottom, lessThan(p.bottom));
    }

    dentro();
    expect(t.takeException(), isNull);

    // trascinato oltre i bordi si ferma ai margini, e lì resta
    await premi(t, pulsante('Butta la foto'));
    await trascina(
        t, find.text('Chat').hitTestable(), const Offset(-900, -900));
    dentro();
    expect(pannello(t).left, pagina(t).left + 14);
    expect(finto.opzioni['postoChat'], '-1.0,-1.0');
    t.view.physicalSize = const Size(1600, 1000) * 2;
    await gira(t);
    dentro();
    expect(pannello(t).left, pagina(t).left + 14);

    chat.hideChatWindowOverlay();
    await gira(t);
    await apriChat(t);
    expect(pannello(t).left, pagina(t).left + 14,
        reason: 'il posto si ricorda');
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('in una finestra bassissima al campo si arriva scorrendo',
      (t) async {
    await apri(t, misura: const Size(360, 300));
    await arriva(t, 'Ciao');
    manda(id, 'on_voice_call_started');
    await gira(t, 12);
    expect(t.takeException(), isNull);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: questo);

  // anche con le parole lunghe; 520 è l'altezza minima
  for (final (sistema, misura, parole) in const [
    ('Windows', Size(440, 520), false),
    ('Windows', Size(590, 600), true),
    ('Windows', Size(1000, 520), true),
    ('Android', Size(440, 520), false),
    ('Android', Size(700, 560), false),
  ]) {
    testWidgets(
        'avviso, foto, chiamata e un testo lungo ci stanno: $sistema '
        '${misura.width.round()}x${misura.height.round()}', (t) async {
      Finto.parole = parole;
      addTearDown(() => Finto.parole = false);
      await apri(t, misura: misura, sistema: sistema, fissi: {
        'mainGetSoundInputs': Future<List<String>>.value(['Cuffie']),
        'getVoiceCallInputDevice': Future<String>.value('Cuffie')
      });
      if (sistema == 'Android') {
        ffiDi(id).dialogManager.showMobileActionsOverlay(ffi: ffiDi(id));
      }
      for (var i = 0; i < 6; i++) {
        await arriva(
            t, 'Un messaggio abbastanza lungo da andare a capo, il $i');
      }
      manda(id, 'on_voice_call_started');
      ffiDi(id).collegarsi.protetta('on-uac');
      await t.enterText(find.byType(TextField), 'a\nb\nc\nd');
      void ciSta(Rect sopra) {
        expect(t.takeException(), isNull);
        final p = pannello(t);
        expect(riquadro(t, find.byType(TextField)).bottom, lessThan(p.bottom));
        expect(p.bottom, lessThanOrEqualTo(pagina(t).bottom - 14));
        expect(sopra.bottom, lessThanOrEqualTo(p.top));
      }

      await gira(t, 14);
      ciSta(t.getRect(find.byType(Striscia)));
      // con la foto l'avviso aspetta, e torna quando la si chiude
      manda(id, 'screenshot', {'msg': ''});
      await gira(t, 14);
      expect(find.byType(Striscia), findsNothing);
      final foto = riquadro(t, find.byType(Schermo));
      ciSta(foto);
      expect(foto.top, greaterThanOrEqualTo(pagina(t).top + 62));
      FfiModel.fotoPronta.value = null;
      await gira(t, 14);
      ciSta(t.getRect(find.byType(Striscia)));
      await chiudiCollegata(t);
    }, variant: questo);
  }

  testWidgets('i dati del collegamento arrivano, si leggono e si tolgono',
      (t) async {
    var acceso = true;
    await apri(t, fissi: {
      'sessionGetToggleOption': (Map a) =>
          Future<bool?>.value(a['arg'] == 'show-quality-monitor' && acceso),
      'sessionToggleOption': (Map a) {
        if (a['value'] == 'show-quality-monitor') acceso = !acceso;
        return Future<void>.value();
      }
    });
    ffiDi(id).qualityMonitorModel.checkShowQualityMonitor(ffiDi(id).sessionId);
    await gira(t);
    expect(find.text('-'), findsNWidgets(6),
        reason: 'niente è ancora arrivato');

    Future<void> stato(Map<String, dynamic> dati) async {
      manda(id, 'update_quality_status', dati);
      await gira(t, 2);
    }

    await stato({
      'speed': '4300.52kB/s',
      'fps': '{"0":30}',
      'delay': '18',
      'target_bitrate': '2500',
      'codec_format': 'VP9',
      'chroma': '4:2:0'
    });
    for (final (nome, valore) in [
      ('Velocità', '4,2\u00a0MB/s'),
      ('Immagini al secondo', '30'),
      ('Ritardo', '18\u00a0ms'),
      ('Bitrate', '2500\u00a0kb/s'),
      ('Codec', 'VP9'),
      ('Colore', '4:2:0')
    ]) {
      expect(t.getCenter(find.text(nome)).dy,
          closeTo(t.getCenter(find.text(valore)).dy, 1),
          reason: nome);
    }
    final prima = riquadro(t, find.text('Codec'));
    expect(prima.width, 220);
    expect(prima.bottomLeft, pagina(t).bottomLeft + const Offset(14, -14));

    // i valori cambiano, il riquadro resta quello
    await stato({'speed': '512.34kB/s', 'fps': '{"0":0}', 'delay': '7'});
    expect(find.text('512\u00a0kB/s'), findsOneWidget);
    expect(find.text('0\u00a0ms'), findsOneWidget,
        reason: 'senza immagini il ritardo di prima non vale');
    expect(riquadro(t, find.text('Codec')), prima);

    // il riquadro si guarda soltanto: sotto si usa l'altro computer
    Iterable<Object?> clic() => chiamate('sessionSendMouse')
        .map((a) => jsonDecode(a['msg'])['type'])
        .where((tipo) => tipo == 'down' || tipo == 'up');
    final m = await mouse(t, t.getCenter(find.text('Codec')));
    await m.down(t.getCenter(find.text('Codec')));
    await m.up();
    await gira(t, 2);
    expect(clic(), ['down', 'up']);

    // la × invece è sua
    finto.chiamate.clear();
    await premi(t, pulsante('Togli i dati del collegamento'));
    expect(clic(), isEmpty);
    expect(acceso, isFalse);
    expect(find.text('Codec'), findsNothing);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('se accanto non ci stanno, i dati vanno in alto', (t) async {
    await apri(t, misura: const Size(500, 640), fissi: {
      'sessionGetToggleOption': (Map a) =>
          Future<bool?>.value(a['arg'] == 'show-quality-monitor')
    });
    ffiDi(id).qualityMonitorModel.checkShowQualityMonitor(ffiDi(id).sessionId);
    await gira(t);
    final sotto = riquadro(t, find.text('Codec'));
    expect(sotto.bottom, pagina(t).bottom - 14);
    await apriChat(t);
    final sopra = riquadro(t, find.text('Codec'));
    expect(sopra.top, pagina(t).top + 62);
    expect(sopra.overlaps(pannello(t)), isFalse);
    // un avviso largo come la finestra resta sopra a tutto
    manda(id, 'msgbox', {
      'type': 'on-uac',
      'title': 'Prompt',
      'text': '',
      'link': '',
      'hasRetry': 'false'
    });
    await gira(t);
    final avviso = t.getRect(find.byType(Striscia));
    expect(riquadro(t, find.text('Codec')).top, greaterThan(avviso.bottom));
    expect(pannello(t).top, greaterThan(avviso.bottom));
    await premi(t, pulsante("Chiudi l'avviso"));
    expect(riquadro(t, find.text('Codec')).top, sopra.top);
    chat.hideChatWindowOverlay();
    manda(id, 'screenshot', {'msg': ''});
    await gira(t);
    expect(
        riquadro(t, find.text('Codec'))
            .overlaps(riquadro(t, find.text('Foto pronta'))),
        isFalse);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('la foto dello schermo si salva, si copia o si butta', (t) async {
    final scegli = _Scegli();
    FilePicker.platform = scegli;
    var errore = '';
    await apri(t, fissi: {
      'sessionHandleScreenshot': (Map a) => Future<String>.value(errore)
    });
    List azioni() =>
        [for (final a in chiamate('sessionHandleScreenshot')) a['action']];
    Future<void> scatta() async {
      manda(id, 'screenshot', {'msg': ''});
      await gira(t);
      expect(find.text('Foto pronta'), findsOneWidget);
    }

    await scatta();
    await premi(t, pulsante('Salva'));
    expect(azioni(), ['0:/Users/giulia/foto.png']);
    expect(find.text('Foto pronta'), findsNothing);
    expect(find.text('Foto salvata'), findsOneWidget);

    await scatta();
    await premi(t, pulsante('Copia'));
    expect(azioni().last, '1');
    expect(find.text('Foto pronta'), findsNothing);
    expect(find.text('Foto copiata'), findsOneWidget);

    await scatta();
    await premi(t, pulsante('Butta la foto'));
    expect(azioni().last, '2');
    expect(find.text('Foto pronta'), findsNothing);

    // se non si sceglie dove, la foto è ancora lì
    await scatta();
    scegli.dove = null;
    await premi(t, pulsante('Salva'));
    expect(azioni(), hasLength(3));
    expect(find.text('Foto pronta'), findsOneWidget);

    // e anche se il disco non la prende: si può riprovare
    scegli.dove = '/Volumes/Piena/foto.png';
    errore = 'No space left on device';
    await premi(t, pulsante('Salva'));
    expect(find.text('Foto pronta'), findsOneWidget);
    expect(find.text('La foto non è stata salvata: No space left on device'),
        findsOneWidget);

    // con la chat aperta sta sopra di lei
    await arriva(t, 'Ciao');
    expect(riquadro(t, find.text('Foto pronta')).bottom,
        closeTo(pannello(t).top - 10, .5));

    // chiuso il collegamento non resta niente
    expect(FfiModel.fotoPronta.value, isNotNull);
    await chiudiCollegata(t);
    expect(FfiModel.fotoPronta.value, isNull);
  }, variant: questo);

  testWidgets('se la foto non riesce, lo dice', (t) async {
    await apri(t);
    manda(id, 'screenshot',
        {'msg': 'Failed to take screenshot, please try again later.'});
    await gira(t);
    expect(find.text('Foto pronta'), findsNothing);
    expect(
        find.text('La foto non è riuscita: riprova fra poco.'), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('i tasti di un telefono Android', (t) async {
    await apri(t, sistema: 'Android');
    expect(find.byType(TastiAndroid), findsOneWidget);
    finto.chiamate.clear();
    for (final (nome, bottone) in [
      ('Indietro', 'back'),
      ('Home', 'wheel'),
      ('App aperte', 'wheel')
    ]) {
      finto.chiamate.clear();
      await premi(t, pulsante(nome));
      expect(chiamate('sessionSendMouse'), isNotEmpty, reason: nome);
      expect('${chiamate('sessionSendMouse')}', contains(bottone),
          reason: nome);
    }
    expect(riquadro(t, pulsante('Home')).center.dx, pagina(t).center.dx);
    final centro = t.getCenter(pulsante('Home'));
    await trascina(t, pulsante('Home'), const Offset(-120, -80));
    expect(t.getCenter(pulsante('Home')).dx, closeTo(centro.dx - 120, 3));
    expect(t.getCenter(pulsante('Home')).dy, closeTo(centro.dy - 80, 3));
    expect(finto.opzioni['postoTastiAndroid'], isNotNull);
    await premi(t, pulsante('Nascondi i tasti'));
    expect(find.byType(TastiAndroid), findsNothing);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('in una finestra a forma di telefono i tasti Android si vedono',
      (t) async {
    await apri(t, misura: const Size(440, 820), sistema: 'Android');
    Rect tasti() => riquadro(t, pulsante('Home'));
    manda(id, 'screenshot', {'msg': ''});
    await gira(t);
    expect(tasti().overlaps(riquadro(t, find.text('Foto pronta'))), isFalse);
    await arriva(t, 'Ciao');
    expect(tasti().overlaps(pannello(t)), isFalse);
    expect(pannello(t).bottom, tasti().top - 10);
    // senza i tasti la chat torna in fondo
    await premi(t, pulsante('Nascondi i tasti'));
    expect(pannello(t).bottom, pagina(t).bottom - 14);
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('da destra a sinistra tutto si specchia', (t) async {
    await apri(t, daDestra: true, fissi: {
      'sessionGetToggleOption': (Map a) =>
          Future<bool?>.value(a['arg'] == 'show-quality-monitor')
    });
    ffiDi(id).qualityMonitorModel.checkShowQualityMonitor(ffiDi(id).sessionId);
    await arriva(t, 'Ciao');
    await t.enterText(find.byType(TextField), 'Eccomi');
    await premi(t, pulsante('Invia'));
    final p = pannello(t);
    expect(p.left, pagina(t).left + 14);
    expect(riquadro(t, find.text('Codec')).right, pagina(t).right - 14);
    expect(riquadro(t, find.text('Ciao')).right, p.right - 8);
    expect(riquadro(t, find.text('Eccomi')).left, p.left + 8);
    // trascinando verso destra va a destra
    await trascina(
        t, find.text('Chat').hitTestable().last, const Offset(100, 0));
    expect(pannello(t).left, closeTo(p.left + 100, 3));
    await chiudiCollegata(t);
  }, variant: questo);

  testWidgets('con la telecamera è tutto uguale', (t) async {
    await apri(t, quale: Finestra.telecamera, fissi: {
      'sessionGetToggleOption': (Map a) =>
          Future<bool?>.value(a['arg'] == 'show-quality-monitor')
    });
    ffiDi(id).qualityMonitorModel.checkShowQualityMonitor(ffiDi(id).sessionId);
    await arriva(t, 'Ciao');
    expect(find.text('Codec'), findsOneWidget);
    expect(find.text('Ciao'), findsOneWidget);
    await chiudiCollegata(t);
  }, variant: questo);

  for (final l in [440.0, 600.0]) {
    testWidgets('parole lunghe, finestra larga $l: niente esce', (t) async {
      Finto.parole = true;
      addTearDown(() => Finto.parole = false);
      await apri(t, misura: Size(l, 520), sistema: 'Android', fissi: {
        'sessionGetToggleOption': (Map a) =>
            Future<bool?>.value(a['arg'] == 'show-quality-monitor'),
        'mainGetSoundInputs': Future<List<String>>.value(
            ['Microfono con un nome lunghissimo (Array di microfoni Intel)'])
      });
      ffiDi(id)
          .qualityMonitorModel
          .checkShowQualityMonitor(ffiDi(id).sessionId);
      await arriva(t, 'Ciao' * 60);
      manda(id, 'on_voice_call_waiting');
      await gira(t);
      expect(t.takeException(), isNull);
      manda(id, 'on_voice_call_started');
      manda(id, 'screenshot', {'msg': ''});
      await gira(t, 12);
      expect(t.takeException(), isNull);
      await chiudiCollegata(t);
    }, variant: questo);
  }

  testWidgets('chi riceve: la chat da sola riempie il suo riquadro', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(380, 400);
    addTearDown(t.view.reset);
    final sua = gFFI.chatModel,
        cliente = Client(7, true, false, false, 'Laura', id, true, true, true);
    sua.isConnManager = true;
    gFFI.serverModel.clients.add(cliente);
    addTearDown(() {
      sua.isConnManager = false;
      gFFI.serverModel.clients.clear();
    });
    sua.changeCurrentKey(MessageKey(id, 7));
    await t.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.lightTheme,
        home: Scaffold(body: Chat(sua))));
    // senza messaggi il campo è già in fondo
    expect(riquadro(t, find.byType(TextField)).bottom, 400);
    sua.insertMessage(
        MessageKey(id, 7),
        ChatMessage(
            text: 'Ciao da Laura',
            user: ChatUser(id: id, firstName: 'Laura'),
            createdAt: DateTime.now()));
    sua.changeCurrentKey(MessageKey(id, 7));
    await gira(t);
    expect(t.getTopLeft(find.text('Ciao da Laura')).dy, lessThan(20));
    // di un altro giorno si legge anche quale
    expect(find.textContaining('ieri'), findsNothing);
    final ieri = DateTime.now();
    sua.insertMessage(
        MessageKey(id, 7),
        ChatMessage(
            text: 'Di prima',
            user: ChatUser(id: id, firstName: 'Laura'),
            createdAt: DateTime(ieri.year, ieri.month, ieri.day - 1, 9, 5)));
    sua.changeCurrentKey(MessageKey(id, 7));
    await gira(t);
    expect(find.text('ieri, 9:05'), findsOneWidget);

    finto.chiamate.clear();
    await t.enterText(find.byType(TextField), 'Buongiorno');
    await premi(t, pulsante('Invia'));
    expect(find.text('Buongiorno'), findsOneWidget);
    expect(chiamate('cmSendChat').single['msg'], 'Buongiorno');

    // se n'è andata: si rilegge, non si scrive
    cliente.disconnected = true;
    gFFI.serverModel.notifyListeners();
    await gira(t);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Ciao da Laura'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 12));
  }, variant: questo);
}
