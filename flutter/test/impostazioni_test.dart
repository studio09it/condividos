import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/keyboard_shortcuts/shortcut_actions.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/impostazioni.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show versioneNuova;
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/shortcut_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casa_test.dart' show azzera, gira, persi, tagliate;
import 'finto.dart';

// CondividOS: impostazioni, «Generali», «Quando mi collego» e «Informazioni»:
// ogni voce scrive la sua opzione, e a ogni larghezza si legge tutto.

const nuovi = 'mainSetUserDefaultOption', app = 'mainSetLocalOption';

/// Gli interruttori di «Quando mi collego»: dove si scrive, e cosa.
const interruttori = {
  "Mostra il puntatore dell'altro computer": (nuovi, kOptionShowRemoteCursor),
  "Ingrandisci il puntatore con l'immagine": (nuovi, kOptionZoomCursor),
  'Inverti la rotellina': (nuovi, kKeyReverseMouseWheel),
  'Scambia i tasti del mouse': (nuovi, kOptionSwapLeftRightMouse),
  'Parti con la barra nascosta': (nuovi, kOptionCollapseToolbar),
  "Un pulsante per ogni schermo dell'altro computer": (
    nuovi,
    kKeyShowMonitorsToolbar
  ),
  "Una finestra per ogni schermo dell'altro computer": (
    nuovi,
    kKeyShowDisplaysAsIndividualWindows
  ),
  'Usa tutti i miei schermi': (nuovi, kKeyUseAllMyDisplaysForTheRemoteSession),
  "Segui il puntatore da uno schermo all'altro": (
    nuovi,
    kOptionFollowRemoteCursor
  ),
  'Segui la finestra attiva': (nuovi, kOptionFollowRemoteWindow),
  'Mostra i dati del collegamento': (nuovi, kOptionShowQualityMonitor),
  'Guarda soltanto': (nuovi, kOptionViewOnly),
  "Senti l'audio dell'altro computer": (nuovi, kOptionDisableAudio),
  'Copia e incolla tra i computer': (nuovi, kOptionDisableClipboard),
  'Copia e incolla anche i file': (nuovi, kOptionEnableFileCopyPaste),
  "Oscura lo schermo dell'altro computer": (nuovi, kOptionPrivacyMode),
  "Blocca l'altro computer alla fine": (nuovi, kOptionLockAfterSessionEnd),
};

/// Quelli che stavano in «Generale».
const diGenerale = {
  'Apri ogni collegamento in una scheda': (app, kOptionOpenNewConnInTabs),
  'Chiedi conferma prima di chiudere più schede': (
    app,
    kOptionEnableConfirmClosingTabs
  ),
  'Permetti la barra anche in basso': (app, kOptionAllowMultiEdgeToolbarDock),
  'Pulsante per cambiare schermo al volo': (
    app,
    kOptionAllowMonitorSwitchMainToolbar
  ),
  'Cambio schermo anche a barra nascosta': (
    app,
    kOptionAllowMonitorSwitchMinToolbar
  ),
  'Appunti uguali in ogni collegamento': (
    app,
    kOptionAllowSyncClipboardBetweenSessions
  ),
  'Fammi scrivere una nota alla fine': (
    app,
    kOptionAllowAskForNoteAtEndOfConnection
  ),
  'Tieni acceso il mio schermo': (app, kOptionKeepAwakeDuringOutgoingSessions),
  'Registra sempre in video': (app, kOptionAllowAutoRecordOutgoing),
};

/// Si salvano con il loro contrario.
const alContrario = {kOptionDisableAudio, kOptionDisableClipboard};

/// Quelli con una prova loro.
const aParte = {
  'Anche oltre il 100%',
  "Scorciatoie dell'app",
  "Manda le scorciatoie all'altro computer"
};

final predefinite =
    File('test/fixtures/default_keyboard_shortcuts.json').readAsStringSync();
final cartella = Directory.systemTemp.path;

/// Come il computer di chi usa l'app, con aperte anche le righe che di solito
/// non ci sono.
void computerVero() {
  finto.fissi.addAll({
    'isCustomClient': true,
    'mainVideoSaveDirectory': cartella,
    'mainGetBuildDate': Future<String>.value('2026-12-29 10:30'),
    'mainGetFingerprint': Future<String>.value('7f42 b2cd 09f1 41e8'),
    'mainGetPrinterNames': '["HP LaserJet Reception","PDF"]',
    'mainGetDefaultKeyboardShortcuts': predefinite,
  });
  finto.opzioni.addAll({
    kCommConfKeyLang: 'it',
    kOptionViewStyle: kRemoteViewStyleAdaptive,
    kOptionImageQuality: kRemoteImageQualityCustom,
    kOptionScrollStyle: kRemoteScrollStyleEdge,
    kOptionAllowMonitorSwitchMainToolbar: 'Y',
    kShortcutLocalConfigKey: '{"enabled":true,"bindings":$predefinite}',
  });
}

/// Alta abbastanza da avere tutto in vista.
const larga = Size(1000, 3200);

Future<void> apri(WidgetTester t, SettingsTabKey pagina,
    {Size misura = larga, bool chiaro = false, bool daDestra = false}) async {
  await apriFinestra(t, misura, chiaro: chiaro, daDestra: daDestra);
  DesktopTabPage.onAddSetting(initialPage: pagina);
  await gira(t);
  // la cartella si guarda sul disco vero
  await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
  await gira(t);
}

/// Cosa si è scritto, dalla prima all'ultima: funzione, opzione, valore.
List<(String, String, String)> scritte() => [
      for (final (f, a) in finto.chiamate)
        if (f.startsWith('mainSet') && a['value'] is String)
          (f, a['key'] as String, a['value'] as String)
    ];

Finder comando<T extends Widget>(String dire) => find
    .byWidgetPredicate((w) => w is T && (w as dynamic).dire as String == dire);

Set<String> interruttoriInVista(WidgetTester t) => {
      for (final x in t.widgetList<Interruttore>(find.byType(Interruttore)))
        x.dire
    };

Future<void> tocca(WidgetTester t, Finder dove) async {
  await t.ensureVisible(dove);
  await gira(t);
  await t.tap(dove, kind: PointerDeviceKind.mouse);
  await gira(t);
}

Future<void> toccaTesto(WidgetTester t, String testo) =>
    tocca(t, find.text(testo).last);

Future<void> scegli(WidgetTester t, String tendina, String voce) async {
  await tocca(
      t, find.byWidgetPredicate((w) => w is Tendina && w.dire == tendina));
  await toccaTesto(t, voce);
}

Future<void> numero(WidgetTester t, String titolo, String testo) async {
  await t.enterText(
      find.descendant(
          of: comando<Cifra>(titolo), matching: find.byType(EditableText)),
      testo);
  await t.testTextInput.receiveAction(TextInputAction.done);
  await gira(t);
}

/// Gli indirizzi e le cartelle aperti fuori dall'app, e i testi copiati.
final aperti = <String>[], copiati = <String>[];

class _Cartelle extends FilePicker {
  String? scelta;

  @override
  Future<String?> getDirectoryPath(
          {String? dialogTitle,
          bool lockParentWindow = false,
          String? initialDirectory}) async =>
      scelta;
}

void prova(String nome, Future<void> Function(WidgetTester) fai,
        {TestVariant<Object?> variant = const DefaultTestVariant()}) =>
    testWidgets(nome, (t) async {
      azzera();
      computerVero();
      aperti.clear();
      copiati.clear();
      versioneNuova.value = '';
      // c'è solo su Windows, e qui la si mette quando serve
      DesktopSettingPage.tabKeys.remove(SettingsTabKey.printer);
      final canali = t.binding.defaultBinaryMessenger;
      canali.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'), (c) async {
        if (c.method == 'launch') aperti.add(c.arguments['url']);
        return true;
      });
      canali.setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') copiati.add(c.arguments['text']);
        return null;
      });
      await fai(t);
      gFFI.dialogManager.dismissAll();
      await gira(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 12));
    }, variant: variant);

/// Con le stampe in arrivo, come su Windows.
Future<void> conLeStampe(Future<void> Function() fai) async {
  DesktopSettingPage.tabKeys.add(SettingsTabKey.printer);
  try {
    await fai();
  } finally {
    DesktopSettingPage.tabKeys.remove(SettingsTabKey.printer);
  }
}

/// Come se chi ha preparato l'app avesse tolto quelle pagine.
Future<void> senza(
    Set<SettingsTabKey> pagine, Future<void> Function() fai) async {
  final prima = [...DesktopSettingPage.tabKeys];
  DesktopSettingPage.tabKeys.removeWhere(pagine.contains);
  try {
    await fai();
  } finally {
    DesktopSettingPage.tabKeys
      ..clear()
      ..addAll(prima);
  }
}

void main() {
  setUpAll(preparaFinto);

  prova('ogni interruttore scrive la sua opzione', (t) async {
    await apri(t, SettingsTabKey.display);
    final tutti = {...interruttori, ...diGenerale};
    expect(interruttoriInVista(t), {...tutti.keys, ...aParte});
    for (final MapEntry(key: titolo, value: (dove, chiave)) in tutti.entries) {
      for (var i = 0; i < 2; i++) {
        final prima = t.widget<Interruttore>(comando<Interruttore>(titolo));
        finto.chiamate.clear();
        await tocca(t, comando<Interruttore>(titolo));
        final adesso = !prima.acceso;
        expect(scritte().first,
            (dove, chiave, adesso != alContrario.contains(chiave) ? 'Y' : 'N'),
            reason: titolo);
        expect(t.widget<Interruttore>(comando<Interruttore>(titolo)).acceso,
            adesso,
            reason: titolo);
      }
    }
  });

  prova('il cambio schermo a barra nascosta dipende dall\'altro', (t) async {
    finto.opzioni[kOptionAllowMonitorSwitchMinToolbar] = 'Y';
    await apri(t, SettingsTabKey.display);
    const uno = 'Pulsante per cambiare schermo al volo',
        due = 'Cambio schermo anche a barra nascosta';
    expect(t.widget<Interruttore>(comando<Interruttore>(due)).acceso, true);
    await tocca(t, comando<Interruttore>(uno));
    expect(find.text(due), findsNothing);
    expect(finto.opzioni[kOptionAllowMonitorSwitchMinToolbar], 'N');
  });

  prova('scelte, tendine e numeri', (t) async {
    await apri(t, SettingsTabKey.display);
    Future<void> scritto(String chiave, String valore) async {
      expect(scritte().last, (nuovi, chiave, valore));
      finto.chiamate.clear();
    }

    for (final (testo, valore) in [
      ('Reale', kRemoteViewStyleOriginal),
      ('Adatta alla finestra', kRemoteViewStyleAdaptive)
    ]) {
      await toccaTesto(t, testo);
      await scritto(kOptionViewStyle, valore);
    }
    await numero(t, 'Larghezza del bordo', '60');
    await scritto(kOptionEdgeScrollEdgeThickness, '60');
    await numero(t, 'Larghezza del bordo', '900');
    await scritto(kOptionEdgeScrollEdgeThickness, '150');
    await numero(t, 'Larghezza del bordo', '');
    expect(scritte(), isEmpty);
    for (final (testo, valore) in [
      ('Barre di scorrimento', kRemoteScrollStyleBar),
      ('Scorre ai bordi', kRemoteScrollStyleEdge),
      ('Scorre da solo', kRemoteScrollStyleAuto)
    ]) {
      await scegli(t, 'Se lo schermo è più grande', testo);
      await scritto(kOptionScrollStyle, valore);
      expect(find.text('Larghezza del bordo'),
          valore == kRemoteScrollStyleEdge ? findsOneWidget : findsNothing);
    }
    await numero(t, 'Velocità del trackpad', '5000');
    await scritto(kKeyTrackpadSpeed, '$kMaxTrackpadSpeed');
    await numero(t, 'Velocità del trackpad', '1');
    await scritto(kKeyTrackpadSpeed, '$kMinTrackpadSpeed');
    for (final (testo, valore) in [
      ('Nitida', kRemoteImageQualityBest),
      ('Equilibrata', kRemoteImageQualityBalanced),
      ('Veloce', kRemoteImageQualityLow),
      ('Scelgo io', kRemoteImageQualityCustom)
    ]) {
      await toccaTesto(t, testo);
      await scritto(kOptionImageQuality, valore);
      expect(find.text('Immagini al secondo'),
          valore == kRemoteImageQualityCustom ? findsOneWidget : findsNothing);
    }
  });

  prova('la qualità scelta da me', (t) async {
    await apri(t, SettingsTabKey.display);
    Cursore cursore(String dire) => t.widget<Cursore>(comando<Cursore>(dire));
    Future<void> scorri(String dire) => tocca(
        t,
        find.descendant(
            of: comando<Cursore>(dire), matching: find.byType(Slider)));
    expect(cursore('Qualità scelta da me').valore, kDefaultQuality);
    expect(cursore('Immagini al secondo').valore, kDefaultFps);
    await scorri('Qualità scelta da me');
    expect(scritte().last, (nuovi, 'custom_image_quality', '55.0'));
    expect(find.text('55%'), findsOneWidget);
    await scorri('Immagini al secondo');
    final (_, chiave, valore) = scritte().last;
    expect(chiave, 'custom-fps');
    expect(double.parse(valore), closeTo(62.5, 5));
    // oltre il 100% si arriva solo se lo si chiede, e spegnendolo si torna lì
    await tocca(t, comando<Interruttore>('Anche oltre il 100%'));
    expect(cursore('Qualità scelta da me').a, kMaxMoreQuality);
    await scorri('Qualità scelta da me');
    expect(double.parse(scritte().last.$3), greaterThan(kMaxQuality));
    await tocca(t, comando<Interruttore>('Anche oltre il 100%'));
    expect(scritte().last, (nuovi, 'custom_image_quality', '100.0'));
    expect(cursore('Qualità scelta da me').a, kMaxQuality);
  });

  prova('la cartella delle registrazioni', (t) async {
    final cartelle = _Cartelle();
    FilePicker.platform = cartelle;
    await apri(t, SettingsTabKey.display);
    expect(find.text('\u2066$cartella\u2069'), findsOneWidget);
    await toccaTesto(t, 'Apri');
    expect(aperti.single, '${Uri.file(cartella)}');
    await toccaTesto(t, 'Cambia'); // e poi «Annulla»
    expect(scritte(), isEmpty);
    cartelle.scelta = '/Users/Shared/Video';
    await toccaTesto(t, 'Cambia');
    expect(scritte().last,
        (app, kOptionVideoSaveDirectory, '/Users/Shared/Video'));
  });

  prova('la nota si salva nell\'account: senza, prima si entra', (t) async {
    azzera(dentro: false);
    computerVero();
    await apri(t, SettingsTabKey.display);
    await tocca(t, comando<Interruttore>('Fammi scrivere una nota alla fine'));
    expect(find.byType(CustomAlertDialog), findsOneWidget);
    expect(scritte(), isEmpty);
    gFFI.dialogManager.dismissAll();
    await gira(t);
    expect(finto.opzioni[kOptionAllowAskForNoteAtEndOfConnection], isNull);
  });

  prova('le stampe che arrivano', (t) async {
    await apri(t, SettingsTabKey.display);
    expect(find.text('Stampe che arrivano'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await conLeStampe(() async {
      await apri(t, SettingsTabKey.display);
      expect(find.text('Stampante predefinita'), findsOneWidget);
      // la prima volta si parte dalla prima, non si torna alla predefinita
      await scegli(t, 'Stampe che arrivano', 'Scelgo la stampante');
      expect(finto.opzioni[kKeyPrinterIncomingJobAction],
          kValuePrinterIncomingJobSelected);
      expect(finto.opzioni[kKeyPrinterSelected], 'HP LaserJet Reception');
      await scegli(t, 'Stampante', 'PDF');
      expect(scritte().last, (app, kKeyPrinterSelected, 'PDF'));
      await tocca(t, comando<Interruttore>('Stampa senza chiedere'));
      expect(scritte().last, (app, kKeyPrinterAllowAutoPrint, 'Y'));
      await scegli(t, 'Stampe che arrivano', 'Rifiuta');
      expect(scritte().last,
          (app, kKeyPrinterIncomingJobAction, kValuePrinterIncomingJobDismiss));
      expect(find.text('Stampa senza chiedere'), findsNothing);
    });
  });

  prova('tema e lingua', (t) async {
    desktopType = DesktopType.main;
    await apri(t, SettingsTabKey.general);
    for (final (testo, valore) in [
      ('Chiaro', 'light'),
      ('Scuro', 'dark'),
      ('Come il sistema', defaultOptionTheme)
    ]) {
      await toccaTesto(t, testo);
      expect(scritte().last, (app, kCommConfKeyTheme, valore));
    }
    await scegli(t, 'Lingua', 'English');
    expect(scritte().last, (app, kCommConfKeyLang, 'en'));
    expect(
        finto.chiamate
            .lastWhere((c) => c.$1 == 'mainChangeLanguage')
            .$2['lang'],
        'en');
    await scegli(t, 'Lingua', 'Come il sistema');
    expect(scritte().last, (app, kCommConfKeyLang, defaultOptionLang));
  });

  prova('l\'account: fuori, gratis, Pro', (t) async {
    await apri(t, SettingsTabKey.account);
    expect(
        find.textContaining(
            'piano Free, 15 minuti al giorno\nMinuti rimasti: 4'),
        findsOneWidget);
    gFFI.userModel.secondiUsati.value = 15 * 60;
    await gira(t);
    expect(find.textContaining('Minuti finiti per oggi'), findsOneWidget);
    await toccaTesto(t, 'Passa a Pro');
    expect(aperti.single, 'https://condividos.com/area.html');

    gFFI.userModel.piano.value = 'pro';
    await gira(t);
    expect(find.textContaining('piano Pro'), findsOneWidget);
    expect(find.text('Passa a Pro'), findsNothing);

    // uscire chiede prima
    await toccaTesto(t, 'Esci');
    expect(find.text("Uscire dall'account?"), findsOneWidget);
    await toccaTesto(t, 'Annulla');
    expect(gFFI.userModel.isLogin, true);
    await toccaTesto(t, 'Esci');
    await tocca(
        t,
        find.descendant(
            of: find.byType(Finestrella), matching: find.text('Esci')));
    await gira(t);
    expect(gFFI.userModel.isLogin, false);
    expect(find.text("Sei uscito dall'account"), findsOneWidget);
    expect(find.text("Non hai ancora fatto l'accesso"), findsOneWidget);
    await toccaTesto(t, 'Accedi');
    expect(find.byType(CustomAlertDialog), findsOneWidget);
  });

  prova('tolta una pagina di fabbrica, spariscono le sue voci', (t) async {
    await senza({SettingsTabKey.general}, () async {
      await apri(t, SettingsTabKey.display);
      expect(interruttoriInVista(t),
          {...interruttori.keys, 'Anche oltre il 100%'});
      expect(find.text('Cartella delle registrazioni'), findsNothing);
      paginaChiesta.value = SettingsTabKey.account;
      await gira(t);
      expect(find.text('Tema'), findsNothing);
      expect(find.text('Esci'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
    finto.fissi['isDisableAccount'] = true;
    await senza({SettingsTabKey.account}, () async {
      await apri(t, SettingsTabKey.general);
      expect(find.text('Tema'), findsOneWidget);
      expect(find.text('Esci'), findsNothing);
      paginaChiesta.value = SettingsTabKey.display;
      await gira(t);
      expect(find.text('Fammi scrivere una nota alla fine'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  });

  prova('quello che è deciso di fabbrica si vede e basta', (t) async {
    finto.fissi['mainIsOptionFixed'] = true;
    await conLeStampe(() async {
      await apri(t, SettingsTabKey.display);
      for (final x in t.widgetList<Interruttore>(find.byType(Interruttore))) {
        expect(x.vai, isNull, reason: x.dire);
      }
      for (final x in t.widgetList<Cifra>(find.byType(Cifra))) {
        expect(x.scrivi, isNull, reason: x.dire);
      }
      for (final x in t.widgetList<Cursore>(find.byType(Cursore))) {
        expect(x.vai, isNull, reason: x.dire);
      }
      await toccaTesto(t, 'Reale');
      await toccaTesto(t, 'Cambia');
      await toccaTesto(t, 'Scorre ai bordi');
      expect(find.text('Barre di scorrimento'), findsNothing);
      await toccaTesto(t, 'Scegli le scorciatoie');
      expect(find.text('Rimetti le originali'), findsNothing);
      for (final x in t.widgetList<PulsanteIcona>(find.descendant(
          of: find.byType(Finestrella),
          matching: find.byType(PulsanteIcona)))) {
        expect(x.vai, isNull, reason: x.dire);
      }
      gFFI.dialogManager.dismissAll();
      paginaChiesta.value = SettingsTabKey.general;
      await gira(t);
      await toccaTesto(t, 'Chiaro');
      await toccaTesto(t, 'Italiano');
      expect(find.text('English'), findsNothing);
      expect(scritte(), isEmpty);
    });
  });

  test('si cerca senza accenti, in ogni lingua', () {
    for (final (nome, cerca) in const [
      ('Qualità', 'qualita'),
      ('Štampač', 'stampac'),
      ('Удалённый', 'удаленный'),
      ('Компʼютер', "комп'ютер"),
      ('Chất lượng', 'chat luong'),
      ('İletişim', 'iletisim'),
      ('Οθόνη', 'οθονη'),
      ('الإعدادات', 'الاعدادات')
    ]) {
      expect(senzaAccenti(nome), senzaAccenti(cerca));
    }
    expect(senzaAccenti('Štampač'), 'stampac');
  });

  prova('si cerca anche con i nomi di prima', (t) async {
    await apri(t, SettingsTabKey.general);
    for (final MapEntry(key: cerca, value: trova) in {
      'touchpad': 'Velocità del trackpad',
      'cursore': "Mostra il puntatore dell'altro computer",
      'fps': 'Immagini al secondo',
      'bitrate': 'Qualità scelta da me',
      'modalita privacy': "Oscura lo schermo dell'altro computer",
      'language': 'Lingua',
      'minuti': '@laura',
      'login': '@laura',
      'logout': '@laura',
      'registrazione': 'Cartella delle registrazioni',
      'monitor': 'Usa tutti i miei schermi',
      'impronta': 'Impronta',
      'versione': 'Versione 1.5.7',
      'aggiornamenti': 'Versione 1.5.7',
      'licenza': 'Versione 1.5.7',
      'sito': 'Versione 1.5.7'
    }.entries) {
      cercaImpostazione.text = cerca;
      await gira(t);
      expect(find.textContaining(trova), findsWidgets, reason: cerca);
    }
  });

  prova('Informazioni', (t) async {
    // il sistema è in inglese: la data è quella della lingua scelta per l'app
    finto.opzioni[kCommConfKeyLang] = 'it';
    await apri(t, SettingsTabKey.about);
    expect(find.text('482\u00a0913\u00a0207'), findsOneWidget);
    expect(
        find.textContaining('Versione 1.5.7, del 29/12/2026'), findsOneWidget);
    final anno = DateTime.now().year;
    // la licenza vuole che si veda da dove viene e dov'è il codice
    for (final x in [
      'Copyright © $anno STUDIO 09 S.R.L.',
      'Based on RustDesk © Purslane Tech Pte. Ltd.',
      'github.com/studio09it/condividos'
    ]) {
      expect(find.text(x), findsOneWidget);
    }
    expect(find.textContaining('AGPL-3.0'), findsOneWidget);
    final copia = find.text('Copia');
    await tocca(t, copia.first);
    expect(find.text('ID copiato'), findsOneWidget);
    await tocca(t, copia.last);
    expect(find.text('Impronta copiata'), findsOneWidget);
    expect(copiati, ['482913207', '7f42 b2cd 09f1 41e8']);
    for (final x in [
      'github.com/studio09it/condividos',
      'Informativa sulla privacy',
      'Sito web'
    ]) {
      await toccaTesto(t, x);
    }
    versioneNuova.value = '1.6';
    await gira(t);
    expect(find.text('È uscita la versione 1.6.'), findsOneWidget);
    expect(find.textContaining('una volta al giorno'), findsNothing);
    await toccaTesto(t, 'Scarica');
    expect(aperti, [
      'https://github.com/studio09it/condividos',
      'https://condividos.com/privacy.html',
      'https://condividos.com',
      'https://condividos.com/#scarica'
    ]);
  });

  group('scorciatoie', () {
    final sistemi = TargetPlatformVariant(
        const {TargetPlatform.macOS, TargetPlatform.windows});
    bool mac() => defaultTargetPlatform == TargetPlatform.macOS;

    Map<String, String> tasti() => {
          for (final b in ShortcutModel.readBindings())
            b['action'] as String: '${b['mods']} ${b['key']}'
        };
    Future<void> premi(WidgetTester t, List<LogicalKeyboardKey> tasti) async {
      for (final k in tasti) {
        await t.sendKeyDownEvent(k);
      }
      for (final k in tasti.reversed) {
        await t.sendKeyUpEvent(k);
      }
      await gira(t);
    }

    Finder pulsante(String dire) => find.byWidgetPredicate(
        (w) => w is PulsanteIcona && w.dire.startsWith(dire));
    List<LogicalKeyboardKey> insieme(LogicalKeyboardKey k) => [
          mac() ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.shiftLeft,
          k
        ];

    Future<void> elenco(WidgetTester t) async {
      await apri(t, SettingsTabKey.display);
      await toccaTesto(t, 'Scegli le scorciatoie');
    }

    prova('accese, passate e spente', (t) async {
      await apri(t, SettingsTabKey.display);
      bool acceso(String x) =>
          t.widget<Interruttore>(comando<Interruttore>(x)).acceso;
      const passa = "Manda le scorciatoie all'altro computer";
      expect(acceso("Scorciatoie dell'app"), true);
      await tocca(t, comando<Interruttore>(passa));
      expect(acceso(passa), true);
      expect(ShortcutModel.isPassThrough(), true);
      await tocca(t, comando<Interruttore>("Scorciatoie dell'app"));
      expect(ShortcutModel.isEnabled(), false);
      expect(find.text(passa), findsNothing);
      expect(find.text('Scegli le scorciatoie'), findsNothing);
      // spegnerle non cancella quelle scelte
      expect(ShortcutModel.readBindings(), isNotEmpty);
    });

    prova('ogni comando una volta sola, con i suoi tasti', (t) async {
      await elenco(t);
      final comandi = allActionEntries(
          filterKeyboardShortcutActionGroupsForPlatform(
              ShortcutModel.currentPlatformCapabilities()));
      expect(comandi, isNotEmpty);
      final matite = [
        for (final x in t.widgetList<PulsanteIcona>(find.descendant(
            of: find.byType(Finestrella),
            matching: find.byWidgetPredicate(
                (w) => w is PulsanteIcona && w.icona == 'matita'))))
          x.dire
      ];
      expect(matite, hasLength(comandi.length));
      expect(matite.toSet(), hasLength(comandi.length));
      expect(find.text(mac() ? '⇧ ⌥ ⌘ P' : 'Ctrl + Alt + Maiusc + P'),
          findsOneWidget);
      await t.enterText(
          find.descendant(
              of: find.byType(Finestrella),
              matching: find.byType(EditableText)),
          'incolla');
      await gira(t);
      expect(find.text('Copia e incolla'), findsOneWidget);
      expect(find.text('Schermo intero'), findsNothing);
    }, variant: sistemi);

    prova('se ne sceglie una nuova', (t) async {
      await elenco(t);
      await tocca(t, pulsante('Scegli i tasti per Registra'));
      expect(find.text('Premi i nuovi tasti'), findsOneWidget);
      // da sola una lettera non basta
      await premi(t, [LogicalKeyboardKey.keyR]);
      expect(
          find.text(mac()
              ? 'Serve anche uno di questi tasti: ⌃ ⇧ ⌥ ⌘'
              : 'Serve anche uno di questi tasti: Ctrl, Alt, Maiusc'),
          findsOneWidget);
      expect(tasti(), isNot(contains(kShortcutActionToggleRecording)));
      await premi(t, insieme(LogicalKeyboardKey.keyR));
      expect(
          tasti()[kShortcutActionToggleRecording], '[primary, alt, shift] r');
      expect(find.text(mac() ? '⇧ ⌥ ⌘ R' : 'Ctrl + Alt + Maiusc + R'),
          findsOneWidget);
      expect(finto.chiamate.any((c) => c.$1 == 'mainReloadKeyboardShortcuts'),
          true);
      // si resta dove si era, anche con la tastiera
      expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<PulsanteIcona>()
              ?.dire,
          'Cambia Registra');
    }, variant: sistemi);

    prova('se i tasti sono già di un altro lo dice', (t) async {
      await elenco(t);
      await tocca(t, pulsante('Cambia Schermo intero'));
      await premi(t, insieme(LogicalKeyboardKey.keyP));
      expect(find.textContaining('usa già questi tasti'), findsOneWidget);
      expect(find.textContaining('Foto dello schermo'), findsWidgets);
      expect(tasti()[kShortcutActionToggleFullscreen], contains('enter'));
      await toccaTesto(t, 'Annulla');
      expect(tasti()[kShortcutActionScreenshot], contains(' p'));

      await tocca(t, pulsante('Cambia Schermo intero'));
      await premi(t, insieme(LogicalKeyboardKey.keyP));
      await toccaTesto(t, 'Sostituisci');
      expect(
          tasti()[kShortcutActionToggleFullscreen], '[primary, alt, shift] p');
      expect(tasti(), isNot(contains(kShortcutActionScreenshot)));
    });

    prova('Esc smette di aspettare i tasti, poi chiude', (t) async {
      await elenco(t);
      final prima = tasti();
      await tocca(t, pulsante('Cambia Schermo intero'));
      await premi(t, [LogicalKeyboardKey.escape]);
      expect(find.text('Premi i nuovi tasti'), findsNothing);
      expect(find.byType(Finestrella), findsOneWidget);
      await premi(t, [LogicalKeyboardKey.escape]);
      expect(find.byType(Finestrella), findsNothing);
      expect(tasti(), prima);
    });

    prova('togliere e rimettere si annullano', (t) async {
      await elenco(t);
      final prima = tasti();
      await tocca(t, pulsante('Togli la scorciatoia di Schermo intero'));
      expect(tasti(), isNot(contains(kShortcutActionToggleFullscreen)));
      expect(find.text('Scorciatoia tolta'), findsOneWidget);
      await toccaTesto(t, 'Annulla');
      expect(tasti(), prima);
      await tocca(t, pulsante('Togli la scorciatoia di Schermo intero'));
      await toccaTesto(t, 'Rimetti le originali');
      expect(tasti(), prima);
      await toccaTesto(t, 'Annulla');
      expect(tasti(), isNot(contains(kShortcutActionToggleFullscreen)));
    });
  });

  for (final (come, daDestra, parole) in [
    ('', false, false),
    (', parole più lunghe', false, true),
    (', da destra a sinistra', true, false)
  ]) {
    for (final pagina in [
      SettingsTabKey.general,
      SettingsTabKey.display,
      SettingsTabKey.about
    ]) {
      prova('a ogni larghezza si vede tutto: ${pagina.name}$come', (t) async {
        Finto.parole = parole;
        versioneNuova.value = '1.6';
        await conLeStampe(() async {
          finto.opzioni.addAll({
            kKeyPrinterIncomingJobAction: kValuePrinterIncomingJobSelected,
            kKeyPrinterSelected: 'HP LaserJet Reception'
          });
          await apri(t, pagina,
              misura: const Size(440, 4000), daDestra: daDestra);
          for (var w = 440.0; w <= 1300; w += 20) {
            final finestra = Size(w, 4000);
            t.view.physicalSize = finestra * 2;
            await t.pump();
            expect(t.takeException(), isNull, reason: 'larga $w');
            expect(persi(t, finestra), isEmpty, reason: 'larga $w');
            if (!parole) expect(tagliate(t), isEmpty, reason: 'larga $w');
          }
          // e mentre la si stringe
          for (var w = 1300.0; w >= 440; w -= 43) {
            t.view.physicalSize = Size(w, 4000) * 2;
            await t.pump();
            expect(t.takeException(), isNull, reason: 'stretta a $w');
          }
        });
      });
    }
    prova('a ogni larghezza si vede tutto: scorciatoie$come', (t) async {
      Finto.parole = parole;
      await apri(t, SettingsTabKey.display, daDestra: daDestra);
      await toccaTesto(t, Finto.traduci('Configure shortcuts...'));
      await tocca(
          t,
          find
              .descendant(
                  of: find.byType(Finestrella),
                  matching: find.byWidgetPredicate(
                      (w) => w is PulsanteIcona && w.icona == 'matita'))
              .first);
      for (final finestra in const [
        Size(440, 520),
        Size(600, 520),
        Size(1200, 900)
      ]) {
        t.view.physicalSize = finestra * 2;
        await gira(t);
        expect(t.takeException(), isNull, reason: '$finestra');
        expect(
            tagliate(t).where((s) => find
                .descendant(
                    of: find.byType(Finestrella), matching: find.text(s))
                .evaluate()
                .isNotEmpty),
            isEmpty,
            reason: '$finestra');
        // tutto in vista: si scorre solo l'elenco
        expect(
            t
                .stateList<ScrollableState>(find.descendant(
                    of: find.byType(Finestrella),
                    matching: find.byType(Scrollable)))
                .where((s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.maxScrollExtent > 0),
            hasLength(1),
            reason: '$finestra');
      }
    });
  }

  prova('ogni testo ha il suo italiano', (t) async {
    final it = File('../src/lang/it.rs').readAsStringSync();
    versioneNuova.value = '1.6';
    await conLeStampe(() async {
      await apri(t, SettingsTabKey.general);
      paginaChiesta.value = SettingsTabKey.about;
      await gira(t);
      paginaChiesta.value = SettingsTabKey.display;
      await gira(t);
      await toccaTesto(t, 'Scegli le scorciatoie');
    });
    final senzaTesto = {
      for (final (f, a) in finto.chiamate)
        if (f == 'translate')
          (a['name'] as String).replaceFirst(RegExp(r'\{.*?\}'), '{}')
    }
        .where((k) =>
            !it.contains('("${k.replaceAll('"', r'\"')}",') &&
            // i nomi dei codec, e quello che è già in italiano
            !RegExp(r'^((VP|AV|H)\d+)?$').hasMatch(k) &&
            !it.contains(', "$k"),'))
        .toSet();
    expect(senzaTesto, isEmpty);
  });
}
