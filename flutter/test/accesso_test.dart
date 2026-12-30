import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/computer.dart' show idIntero;
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle_impostazioni.dart';
import 'package:flutter_hbb/desktop/casa/impostazioni.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show DesktopHomePage;
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show SettingsTabKey;
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_test/flutter_test.dart'
    hide isLinux, isMacOS, isWindows;
import 'package:get/get.dart';

import 'casa_test.dart'
    show azzera, collegati, gira, pc, persi, rubrica, tagliate;
import 'finto.dart';

// CondividOS: impostazioni, «Chi si collega a me» e «Avanzate»: ogni voce scrive
// la sua opzione, quello che è bloccato non si cambia, ogni finestrella dice
// cosa non va. Con FINGI=windows o linux si provano anche le voci solo loro.

const accesso = SettingsTabKey.safety, avanzate = SettingsTabKey.network;

/// L'ultima cosa copiata.
String? copiato;

void prova(String nome, Future<void> Function(WidgetTester) fai) =>
    testWidgets(nome, (t) async {
      azzera();
      finto.fissi.addAll({
        'mainCheckSuperUserPermission': Future<bool>.value(true),
        'mainIsUsingPublicServer': Future<bool>.value(false),
        'mainSupportRemoveWallpaper': Future<bool>.value(true),
        'mainSupportedPrivacyModeImpls':
            '[["uno","Modo uno"],["due","Modo due"]]',
        'mainDefaultPrivacyModeImpl': 'uno',
        'mainSupportedHwdecodings': '{"h264":true,"h265":false}',
        'mainHasHwcodec': true,
        'mainGetUseTextureRender': (_) =>
            finto.opzioni[kOptionTextureRender] != 'N',
        'mainGetSoundInputs': Future<List<String>>.value(['Cuffie', 'Cassa']),
        'mainHandleWaylandScreencastRestoreToken': (_) =>
            Future<String>.value(''),
        'mainGetCommonSync': (Map a) =>
            (a['key'] as String).startsWith('resolve')
                ? '{"url":""}'
                : '${(a['key'] as String).startsWith('is-')}'
      });
      t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') copiato = c.arguments['text'];
        return null;
      });
      await fai(t);
      expect(t.takeException(), isNull);
      gFFI.dialogManager.dismissAll();
      await gira(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 12));
    },
        variant: TargetPlatformVariant.only(isWindows
            ? TargetPlatform.windows
            : isLinux
                ? TargetPlatform.linux
                : TargetPlatform.macOS));

/// Le impostazioni aperte a una pagina, alte abbastanza da vedersi tutte.
Future<void> apri(WidgetTester t, SettingsTabKey pagina,
    {Size misura = const Size(1000, 3000),
    bool chiaro = false,
    bool daDestra = false,
    bool sblocca = true}) async {
  await apriFinestra(t, misura, chiaro: chiaro, daDestra: daDestra);
  DesktopTabPage.onAddSetting(initialPage: pagina);
  await gira(t);
  if (sblocca) await premi(t, find.text('Sblocca'));
  finto.chiamate.clear();
}

Future<void> premi(WidgetTester t, Finder cosa) async {
  await t.ensureVisible(cosa);
  await t.pump();
  // una riga ferma non riceve il clic: lo prende il riquadro
  await t.tap(cosa, kind: PointerDeviceKind.mouse, warnIfMissed: false);
  await gira(t);
}

Future<void> premiTesto(WidgetTester t, String testo) =>
    premi(t, find.text(testo).last);

Finder interruttore(String titolo) =>
    find.byWidgetPredicate((w) => w is Interruttore && w.dire == titolo);

bool acceso(WidgetTester t, String titolo) =>
    t.widget<Interruttore>(interruttore(titolo)).acceso;

/// La parte di una scelta, o una voce di una tendina già aperta.
Finder parte(String titolo, String testo) => find.descendant(
    of: find.byWidgetPredicate((w) => w is Segmenti && w.dire == titolo),
    matching: find.text(testo));

/// Le opzioni scritte dall'ultima volta: come, quale, valore.
List<(String, String, String)> scritte() {
  final l = [
    for (final (f, a) in finto.chiamate)
      if (f.startsWith('mainSet') && a['value'] is String)
        (f, a['key'] as String, a['value'] as String)
  ];
  finto.chiamate.clear();
  return l;
}

bool chiamata(String nome) => finto.chiamate.any((c) => c.$1 == nome);

/// Con cosa è stata chiamata l'ultima volta.
Map<String, dynamic> dati(String nome) =>
    {...finto.chiamate.lastWhere((c) => c.$1 == nome).$2}..remove('hint');

/// Un testo anche dentro uno più lungo.
Finder scritto(String testo) => find.textContaining(testo);

/// La password fissa: c'è, e l'ha scelta chi usa questo computer.
void fissa(bool si) =>
    finto.fissi['mainGetCommon'] = (Map a) => Future<String>.value('$si');

/// I campi della finestrella aperta.
Finder campi() => find.descendant(
    of: find.byType(CampoTesto), matching: find.byType(EditableText));

Future<void> scrivi(WidgetTester t, int campo, String testo) async {
  await t.enterText(campi().at(campo), testo);
  await gira(t);
}

/// La riga di una voce che si preme tutta, o un suo comando.
Future<void> premiIn(WidgetTester t, String titolo, String comando) =>
    premi(t, find.bySemanticsLabel('$comando, $titolo'));

void aperta(String titolo) =>
    expect(find.widgetWithText(Finestrella, titolo), findsOneWidget);

/// Resta aperta e dice cosa non va.
void sbagliata(String perche) {
  expect(find.byType(Finestrella), findsOneWidget);
  expect(find.widgetWithText(Sbaglio, perche), findsOneWidget);
}

/// Si è chiusa e lo ha detto.
void fatta(String messaggio) {
  expect(find.byType(Finestrella), findsNothing);
  expect(find.text(messaggio), findsOneWidget);
}

const _qui = 'mainSetOption',
    _app = 'mainSetLocalOption',
    _nuovi = 'mainSetUserDefaultOption';

/// Le voci accese o spente: titolo, dove si scrive, opzione, com'è da sola,
/// cosa si scrive accendendola e spegnendola.
typedef Voce = (String, String, String, bool, String, String);

final interruttori = <SettingsTabKey, List<Voce>>{
  accesso: [
    for (final (titolo, chiave) in [
      ('Usare mouse e tastiera', kOptionEnableKeyboard),
      ('Copiare e incollare', kOptionEnableClipboard),
      ('Scambiare file', kOptionEnableFileTransfer),
      ("Sentire l'audio", kOptionEnableAudio),
      ('Vedere la mia telecamera', kOptionEnableCamera),
      ('Oscurare il mio schermo', kOptionEnablePrivacyMode),
      ('Registrare in video', kOptionEnableRecordSession),
      ('Riavviare il computer', kOptionEnableRemoteRestart),
      ('Aprire un terminale', kOptionEnableTerminal),
      ('Creare tunnel', kOptionEnableTunnel),
      if (isWindows) ...[
        ('Bloccare mouse e tastiera di chi è qui', kOptionEnableBlockInput),
        ('Stampare sulla sua stampante', kOptionEnableRemotePrinter)
      ]
    ])
      (titolo, _qui, chiave, true, '', 'N'),
    for (final (titolo, chiave) in [
      (
        'Cambiare queste impostazioni',
        kOptionAllowRemoteConfigModification,
      ),
      ('Monouso di soli numeri', kOptionAllowNumericOneTimePassword),
      if (isMacOS)
        (
          'Nascondi lo schermo a chi passa',
          'allow-hide-screen-during-incoming-sessions'
        ),
      ('Togli lo sfondo della scrivania', kOptionAllowRemoveWallpaper),
      ('Registra in video chi si collega', kOptionAllowAutoRecordIncoming),
      ('Scollega chi non fa nulla', kOptionAllowAutoDisconnect),
      ("Si entra solo con l'app aperta", 'allow-only-conn-window-open')
    ])
      (titolo, _qui, chiave, false, 'Y', ''),
    (
      'Tieni acceso lo schermo',
      _qui,
      kOptionKeepAwakeDuringIncomingSessions,
      true,
      'Y',
      'N'
    )
  ],
  avanzate: [
    ('Usa WebSocket', _qui, kOptionAllowWebSocket, false, 'Y', ''),
    (
      'Accetta certificati non validi',
      _qui,
      kOptionAllowInsecureTLSFallback,
      false,
      'Y',
      ''
    ),
    ('Non usare UDP', _qui, kOptionDisableUdp, false, 'Y', 'N'),
    ('Prova via TCP', _app, kOptionEnableTcpPunch, true, '', 'N'),
    ('Prova via UDP', _app, kOptionEnableUdpPunch, true, 'Y', 'N'),
    ('Prova via IPv6', _app, kOptionEnableIpv6Punch, true, 'Y', 'N'),
    ('Prova via WebRTC', _app, kOptionEnableWebrtc, true, 'Y', 'N'),
    (
      'Un solo collegamento per ogni tunnel',
      _app,
      kOptionEnablePortForwardMux,
      true,
      '',
      'N'
    ),
    (
      'Fatti trovare nella rete locale',
      _qui,
      kOptionEnableLanDiscovery,
      true,
      '',
      'N'
    ),
    (
      "Accetta collegamenti con l'indirizzo IP",
      _qui,
      kOptionDirectServer,
      false,
      'Y',
      ''
    ),
    (
      'Tieni aperti i terminali quando ti scolleghi',
      _nuovi,
      kOptionTerminalPersistent,
      false,
      'Y',
      ''
    ),
    (
      'I programmi possono copiare negli appunti',
      _app,
      kOptionAllowTerminalClipboardWrite,
      false,
      'Y',
      'N'
    ),
    ('Comprimi con la scheda video', _qui, kOptionEnableHwcodec, true, '', 'N'),
    ('Adatta la qualità alla linea', _qui, kOptionEnableAbr, true, '', 'N'),
    ('Colore reale (4:4:4)', _nuovi, kOptionI444, false, 'Y', ''),
    (
      'Usa il rendering delle texture',
      _app,
      kOptionTextureRender,
      true,
      'Y',
      'N'
    ),
    if (isWindows) ...[
      ('Rendering Direct3D', _app, kOptionD3DRender, false, 'Y', ''),
      ('Cattura con DirectX', _qui, kOptionDirectxCapture, true, '', 'N')
    ],
    if (isLinux) ...[
      (
        'Disegna senza scheda video',
        _qui,
        kOptionAllowAlwaysSoftwareRender,
        false,
        'Y',
        ''
      ),
      (
        'Cattura lo schermo dalla scheda video',
        _qui,
        kOptionAllowDrmCapture,
        false,
        'Y',
        ''
      )
    ]
  ]
};

/// Le scelte fra più voci: titolo, dove si scrive, opzione, cosa si legge e
/// cosa si scrive.
final scelte =
    <SettingsTabKey, List<(String, String, String, List<(String, String)>)>>{
  accesso: [
    (
      'Lunghezza della monouso',
      _qui,
      'temporary-password-length',
      [('8', '8'), ('10', '10'), ('6', '6')]
    ),
    (
      'Quale password vale',
      _qui,
      kOptionVerificationMethod,
      [
        ('Monouso', kUseTemporaryPassword),
        ('Fissa', kUsePermanentPassword),
        ('Tutte e due', kUseBothPasswords)
      ]
    ),
    (
      'Come si entra',
      _qui,
      kOptionApproveMode,
      [('Accetto io', 'click'), ('Password', 'password'), ('Uno dei due', '')]
    ),
    (
      'Audio da mandare',
      _qui,
      'audio-input',
      [('Cuffie', 'Cuffie'), ('Cassa', 'Cassa')]
    ),
    (
      'Restano fidati per',
      _qui,
      kOptionTrustedDeviceExpiration,
      [
        ('1 giorno', '1'),
        ('7 giorni', '7'),
        ('30 giorni', '30'),
        ('Sempre', '0'),
        ('90 giorni', '90')
      ]
    )
  ],
  avanzate: [
    (
      'Codec',
      _nuovi,
      kOptionCodecPreference,
      [
        ('VP8', 'vp8'),
        ('VP9', 'vp9'),
        ('AV1', 'av1'),
        ('H264', 'h264'),
        ('Automatico', 'auto')
      ]
    ),
    (
      'Metodo per oscurare lo schermo',
      _qui,
      'privacy-mode-impl-key',
      [('Modo due', 'due'), ('Modo uno', 'uno')]
    )
  ]
};

Future<void> scegli(WidgetTester t, String titolo, String voce) async {
  if (parte(titolo, voce).evaluate().isNotEmpty) {
    return premi(t, parte(titolo, voce));
  }
  await premi(
      t, find.byWidgetPredicate((w) => w is Tendina && w.dire == titolo));
  await premiTesto(t, voce);
}

/// Queste non sono opzioni: ognuna ha la sua prova.
final altri = {
  'Gli altri possono collegarsi',
  'Verifica in due passaggi',
  'Codici e avvisi su Telegram',
  'Dai dispositivi fidati si entra senza codice',
  'Sblocca le impostazioni con un PIN',
  'Condividi la sessione Desktop remoto'
};

void main() {
  setUpAll(preparaFinto);

  for (final pagina in [accesso, avanzate]) {
    final voci = interruttori[pagina]!;
    prova('ogni voce scrive la sua opzione: ${pagina.name}', (t) async {
      await apri(t, pagina);
      for (final (titolo, dove, chiave, da, si, no) in voci) {
        expect(acceso(t, titolo), da, reason: titolo);
        await premi(t, interruttore(titolo));
        expect(scritte(), [(dove, chiave, da ? no : si)], reason: titolo);
        expect(acceso(t, titolo), !da, reason: titolo);
        await premi(t, interruttore(titolo));
        expect(scritte(), [(dove, chiave, da ? si : no)], reason: titolo);
        expect(acceso(t, titolo), da, reason: titolo);
      }
      // e non ne resta fuori nessuna
      expect(
          t
              .widgetList<Interruttore>(find.byType(Interruttore))
              .map((i) => i.dire)
              .toSet()
              .difference({for (final v in voci) v.$1, ...altri}),
          isEmpty);
    });

    prova('ogni scelta scrive la sua opzione: ${pagina.name}', (t) async {
      fissa(true);
      finto.fissi['mainHasValid2FaSync'] = true;
      await apri(t, pagina);
      for (final (titolo, dove, chiave, opzioni) in scelte[pagina]!) {
        for (final (voce, valore) in opzioni) {
          await scegli(t, titolo, voce);
          expect(scritte(), [(dove, chiave, valore)], reason: '$titolo: $voce');
        }
      }
    });

    prova('quello che è già deciso si vede fermo: ${pagina.name}', (t) async {
      finto.fissi['mainIsOptionFixed'] = true;
      await apri(t, pagina);
      for (final v in voci) {
        expect(t.widget<Interruttore>(interruttore(v.$1)).vai, isNull,
            reason: v.$1);
      }
      for (final dynamic s in t.widgetList(find.byWidgetPredicate((w) =>
          w is Segmenti && !w.dire.startsWith('Metodo') ||
          w is Tendina ||
          w is Carte))) {
        if (s.dire != 'Audio da mandare') {
          expect(s.vai, isNull, reason: s.dire);
        }
      }
      for (final c in t.widgetList<Cifra>(find.byType(Cifra))) {
        expect(c.scrivi, isNull, reason: c.dire);
      }
    });
  }

  // --- chi si collega a me

  prova('il servizio si spegne e si riaccende', (t) async {
    await apri(t, accesso);
    final voce = interruttore('Gli altri possono collegarsi');
    await premi(t, voce);
    expect(scritte(), [(_qui, kOptionStopService, 'Y')]);
    // finché non ha finito non si ripreme
    expect(t.widget<Interruttore>(voce).vai, isNull);
    Get.find<RxBool>(tag: 'stop-service').value = true;
    await t.pump(const Duration(seconds: 1));
    await gira(t);
    expect(t.widget<Interruttore>(voce).acceso, isFalse);
    await premi(t, voce);
    expect(scritte(), [(_qui, kOptionStopService, '')]);
    Get.find<RxBool>(tag: 'stop-service').value = false;
  });

  prova('chi ha preparato l\'app può togliere il comando del servizio',
      (t) async {
    finto.opzioni[kOptionHideStopService] = 'Y';
    await apri(t, accesso);
    expect(interruttore('Gli altri possono collegarsi'), findsNothing);
    // spento, resta il modo di riaccenderlo
    Get.find<RxBool>(tag: 'stop-service').value = true;
    await gira(t);
    expect(interruttore('Gli altri possono collegarsi'), findsOneWidget);
    Get.find<RxBool>(tag: 'stop-service').value = false;
  });

  prova('le voci della password seguono la scelta', (t) async {
    await apri(t, accesso);
    void siVede(String testo, bool si) =>
        expect(find.text(testo), si ? findsOneWidget : findsNothing);
    siVede('Lunghezza della monouso', true);
    siVede('Password fissa', true);
    await scegli(t, 'Quale password vale', 'Monouso');
    siVede('Lunghezza della monouso', true);
    siVede('Password fissa', false);
    await scegli(t, 'Come si entra', 'Accetto io');
    siVede('Quale password vale', false);
    siVede('Lunghezza della monouso', false);
    siVede('Chi si collega aspetta il tuo sì, ogni volta.', true);
  });

  prova('la fissa si sceglie prima di farla valere', (t) async {
    fissa(false);
    finto.fissi['mainSetPermanentPasswordWithResult'] =
        Future<bool>.value(true);
    await apri(t, accesso);
    await scegli(t, 'Quale password vale', 'Fissa');
    aperta('Password fissa');
    await premiTesto(t, 'Annulla');
    expect(scritte(), isEmpty);
    await scegli(t, 'Quale password vale', 'Fissa');
    await scrivi(t, 0, 'corta');
    await premiTesto(t, 'Salva');
    expect(find.byType(Sbaglio), findsOneWidget);
    expect(scritte(), isEmpty);
    await scrivi(t, 0, 'Lampione42');
    await scrivi(t, 1, 'Lampione42');
    fissa(true);
    await premiTesto(t, 'Salva');
    fatta('Password salvata');
    expect(
        scritte(), [(_qui, kOptionVerificationMethod, kUsePermanentPassword)]);
    expect(find.text('C\'è già. Per sicurezza non si può rileggere.'),
        findsOneWidget);
    expect(find.text('Lunghezza della monouso'), findsNothing);
  });

  prova('tolta la fissa vale la monouso, se non ne resta una messa prima',
      (t) async {
    var propria = true, preimpostata = false;
    finto.fissi['mainGetCommon'] = (Map a) => Future<String>.value(
        '${a['key'] == 'permanent-password-set' ? propria || preimpostata : propria}');
    finto.fissi['mainSetPermanentPasswordWithResult'] = (_) {
      propria = false;
      return Future<bool>.value(true);
    };
    Future<void> togli() async {
      await premiIn(t, 'Password fissa', 'Cambia');
      await premiTesto(t, 'Toglila');
    }

    await apri(t, accesso);
    await togli();
    expect(
        scritte(), [(_qui, kOptionVerificationMethod, kUseTemporaryPassword)]);
    propria = preimpostata = true;
    await scegli(t, 'Quale password vale', 'Fissa');
    scritte();
    await togli();
    expect(scritte(), isEmpty);
    expect(find.text('Password fissa'), findsOneWidget);
  });

  prova('se la fissa non si può cambiare non la si chiede', (t) async {
    finto.opzioni[kOptionDisableChangePermanentPassword] = 'Y';
    await apri(t, accesso);
    expect(find.text('Password fissa'), findsNothing);
    await scegli(t, 'Quale password vale', 'Fissa');
    expect(find.byType(Finestrella), findsNothing);
    expect(
        scritte(), [(_qui, kOptionVerificationMethod, kUsePermanentPassword)]);
  });

  prova('i profili decidono tutti i permessi', (t) async {
    await apri(t, accesso);
    final permessi = [
      'Usare mouse e tastiera',
      'Scambiare file',
      'Aprire un terminale',
      'Cambiare queste impostazioni'
    ];
    for (final (nome, valore, tutti) in const [
      ('Tutto', 'full', true),
      ('Solo guardare', 'view', false)
    ]) {
      await premiTesto(t, nome);
      expect(scritte(), [(_qui, kOptionAccessMode, valore)]);
      for (final p in permessi) {
        final i = t.widget<Interruttore>(interruttore(p));
        expect(i.acceso, tutti, reason: '$nome: $p');
        expect(i.vai, isNull, reason: '$nome: $p');
      }
    }
    await premiTesto(t, 'Scelgo io');
    expect(scritte(), [(_qui, kOptionAccessMode, '')]);
    // tornano quelli scelti prima
    expect(acceso(t, permessi.first), isTrue);
    expect(acceso(t, permessi.last), isFalse);
    await premi(t, interruttore(permessi.first));
    expect(scritte(), [(_qui, kOptionEnableKeyboard, 'N')]);
  });

  prova('in un riquadro due voci possono chiamarsi uguale', (t) async {
    // in qualche lingua succede
    await t.pumpWidget(MaterialApp(
        theme: MyTheme.darkTheme,
        home: RiquadroImp(SezioneImp('', [Imp('Uguale'), Imp('Uguale')]))));
    expect(t.takeException(), isNull);
    expect(find.text('Uguale'), findsNWidgets(2));
  });

  prova('i minuti: quelli di partenza, quelli scritti, una volta sola',
      (t) async {
    await apri(t, accesso);
    expect(find.byType(Cifra), findsNothing);
    await premi(t, interruttore('Scollega chi non fa nulla'));
    scritte();
    final numero = find.descendant(
        of: find.byType(Cifra), matching: find.byType(EditableText));
    expect(t.widget<EditableText>(numero).controller.text, '10');
    Future<void> metti(String v) async {
      await t.enterText(numero, v);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await gira(t);
    }

    await metti('25');
    expect(scritte(), [(_qui, kOptionAutoDisconnectTimeout, '25')]);
    await metti('99999');
    expect(scritte(), [(_qui, kOptionAutoDisconnectTimeout, '65535')]);
    await metti('0');
    expect(scritte(), [(_qui, kOptionAutoDisconnectTimeout, '')]);
    expect(t.widget<EditableText>(numero).controller.text, '10');
  });

  prova('lo sfondo si può provare', (t) async {
    await apri(t, accesso);
    expect(find.text('Prova'), findsNothing);
    await premi(t, interruttore('Togli lo sfondo della scrivania'));
    await premiTesto(t, 'Prova');
    expect(dati('mainTestWallpaper'), {'second': 5});
    expect(find.text('Sfondo tolto per 5 secondi'), findsOneWidget);
    finto.chiamate.clear();
    await premiTesto(t, 'Prova'); // non si accavallano
    expect(chiamata('mainTestWallpaper'), isFalse);
  });

  prova('la verifica in due passaggi', (t) async {
    finto.fissi['mainGenerate2Fa'] = Future<String>.value(
        'otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&digits=6');
    finto.fissi['mainVerify2Fa'] =
        (Map a) => Future<bool>.value(a['code'] == '123456');
    await apri(t, accesso);
    expect(find.text('Codici e avvisi su Telegram'), findsNothing);
    await premi(t, interruttore('Verifica in due passaggi'));
    aperta('Verifica in due passaggi');
    expect(find.text('JBSW Y3DP EHPK 3PXP'), findsOneWidget);
    await premiTesto(t, 'Copia la chiave');
    expect(copiato, 'JBSWY3DPEHPK3PXP');
    await premiTesto(t, 'Attiva');
    sbagliata('Manca il codice');
    await scrivi(t, 0, '11 12 22');
    await premiTesto(t, 'Attiva');
    sbagliata('Codice sbagliato: scrivi le 6 cifre che vedi ora nell\'app. '
        'Se non basta, controlla l\'ora di questo computer.');
    expect(dati('mainVerify2Fa'), {'code': '111222'});
    await scrivi(t, 0, '123456');
    finto.fissi['mainHasValid2FaSync'] = true;
    await premiTesto(t, 'Attiva');
    fatta('Verifica in due passaggi attiva');
    expect(find.text('Codici e avvisi su Telegram'), findsOneWidget);

    scritte();
    await premi(t, interruttore('Verifica in due passaggi'));
    aperta('Togliere la verifica?');
    await premiTesto(t, 'Annulla');
    expect(scritte(), isEmpty);
    await premi(t, interruttore('Verifica in due passaggi'));
    await premiTesto(t, 'Togli');
    fatta('Verifica in due passaggi tolta');
    expect(scritte(), [(_qui, '2fa', '')]);
  });

  prova('i codici su Telegram', (t) async {
    finto.fissi['mainHasValid2FaSync'] = true;
    finto.fissi['mainVerifyBot'] = (Map a) =>
        Future<String>.value(switch (a['token']) {
          '1:muto' => 'To activate the bot, simply send a message to its chat.',
          '1:falso' => '{"ok":false,"error_code":401}',
          '1:rete' => 'error sending request',
          _ => ''
        });
    await apri(t, accesso);
    await premi(t, interruttore('Codici e avvisi su Telegram'));
    aperta('Collega Telegram');
    for (final (scritto, perche) in const [
      (' ', 'Manca il token'),
      (
        '1:muto',
        'Il bot non ha ancora ricevuto messaggi: mandagli /\u2060ciao e riprova'
      ),
      ('1:falso', 'Il token non è giusto: ricopialo da @BotFather'),
      ('1:rete', 'Non ha funzionato: riprova')
    ]) {
      await scrivi(t, 0, scritto);
      await premiTesto(t, 'Collega');
      sbagliata(perche);
    }
    await scrivi(t, 0, ' 1:vero ');
    finto.fissi['mainHasValidBotSync'] = true;
    await premiTesto(t, 'Collega');
    fatta('Telegram collegato');
    expect(dati('mainVerifyBot'), {'token': '1:vero'});
    scritte();
    await premi(t, interruttore('Codici e avvisi su Telegram'));
    aperta('Scollegare Telegram?');
    await premiTesto(t, 'Scollega');
    fatta('Telegram scollegato');
    expect(scritte(), [(_qui, 'bot', '')]);
  });

  prova('i dispositivi fidati', (t) async {
    var ci = [
      ('351906284', 'Notebook di Paolo', 1),
      ('620448107', 'iPhone di Laura', 0)
    ];
    finto.fissi.addAll({
      'mainHasValid2FaSync': true,
      'mainGetTrustedDevices': (_) => Future<String>.value(jsonEncode({
            'devices': [
              for (final (i, (id, nome, scade)) in ci.indexed)
                {
                  'record_id': [i + 1],
                  'time': 10 - i,
                  'expires_at':
                      scade * DateTime(2027, 1, 20).millisecondsSinceEpoch,
                  'id': id,
                  'name': nome,
                  'platform': 'iOS'
                }
            ]
          }))
    });
    finto.opzioni[kOptionEnableTrustedDevices] = 'N';
    await apri(t, accesso);
    expect(find.text('Gestisci'), findsNothing);
    expect(find.text('Restano fidati per'), findsNothing);
    final fidati = interruttore('Dai dispositivi fidati si entra senza codice');
    await premi(t, fidati);
    expect(scritte(), [(_qui, kOptionEnableTrustedDevices, '')]);

    await premiTesto(t, 'Gestisci');
    aperta('Dispositivi fidati');
    final paolo = idIntero('351906284'), laura = idIntero('620448107');
    expect(scritto('ID $paolo, fino al '), findsOneWidget);
    expect(find.text('ID $laura, senza scadenza'), findsOneWidget);
    // si rinnova solo quello che scade
    expect(find.bySemanticsLabel(RegExp('^Rinnova ')), findsOneWidget);
    await premi(t, find.bySemanticsLabel('Rinnova Notebook di Paolo, iOS'));
    expect(dati('mainRenewTrustedDevices'), {'json': '[[1]]'});
    await premi(t, find.bySemanticsLabel('Togli iPhone di Laura, iOS'));
    expect(dati('mainRemoveTrustedDevices'), {'json': '[[2]]'});
    expect(find.text('ID $laura, senza scadenza'), findsNothing);
    await premiTesto(t, 'Togli tutti');
    aperta('Togliere tutti i dispositivi fidati?');
    expect(chiamata('mainClearTrustedDevices'), isFalse);
    await premi(
        t,
        find.descendant(
            of: find.byType(Finestrella), matching: find.text('Togli tutti')));
    fatta('Dispositivi fidati tolti');
    expect(chiamata('mainClearTrustedDevices'), isTrue);

    ci = [];
    await premiTesto(t, 'Gestisci');
    expect(find.textContaining('Ancora nessuno'), findsOneWidget);
    expect(find.text('Togli tutti'), findsNothing);
  });

  prova('chi può collegarsi', (t) async {
    await apri(t, accesso);
    expect(find.text('Tutti'), findsOneWidget);
    await premiTesto(t, 'Chi può collegarsi');
    await scrivi(t, 0, '613 208 447\n351906284, uff*');
    await premiTesto(t, 'Salva');
    fatta('Elenco salvato');
    expect(scritte(), [(_qui, kOptionIdWhitelist, '613208447,351906284,uff*')]);
    expect(find.text('In elenco: 3'), findsOneWidget);
    await premiTesto(t, 'Chi può collegarsi');
    await scrivi(t, 0, '613208447');
    await premiTesto(t, 'Salva');
    expect(find.text(idIntero('613208447')), findsOneWidget);
    await premiTesto(t, 'Chi può collegarsi');
    await scrivi(t, 0, '');
    await premiTesto(t, 'Salva');
    expect(scritte().last, (_qui, kOptionIdWhitelist, ''));
    expect(find.text('Tutti'), findsOneWidget);
  });

  // --- avanzate

  prova('si torna indietro, e la ricerca riparte da vuota', (t) async {
    await apri(t, SettingsTabKey.general,
        misura: const Size(1000, 760), sblocca: false);
    await t.enterText(find.byType(EditableText).first, 'tema');
    await gira(t);
    await premiTesto(t, 'Impostazioni');
    expect(find.byType(Impostazioni), findsNothing);
    expect(t.takeException(), isNull);
    expect(cercaImpostazione.text, '');
  });

  // fra premere e lasciare una mano sposta il mouse di un punto o due
  Future<void> clic(WidgetTester t, Offset dove,
      {Offset di = Offset.zero, int tasto = kPrimaryButton}) async {
    final g = await t.startGesture(dove,
        kind: PointerDeviceKind.mouse, buttons: tasto);
    await t.pump(const Duration(milliseconds: 30));
    if (di != Offset.zero) await g.moveBy(di);
    await t.pump(const Duration(milliseconds: 30));
    await g.up();
    await t.pump(const Duration(milliseconds: 60));
  }

  Offset lettera(WidgetTester t, int i) {
    final r =
        t.state<EditableTextState>(find.byType(EditableText)).renderEditable;
    return r
        .localToGlobal(r.getLocalRectForCaret(TextPosition(offset: i)).center);
  }

  prova('sul testo il clic è quello di un campo qualsiasi', (t) async {
    await apriFinestra(t, const Size(1000, 700));
    final testo = t.widget<EditableText>(find.byType(EditableText)).controller;
    String preso() => testo.selection.textInside(testo.text);
    await t.enterText(find.byType(EditableText), 'Studio Grafica');
    await gira(t);
    await clic(t, lettera(t, 3), di: const Offset(1, 1));
    expect((testo.selection.start, preso()), (3, ''));
    await gira(t);
    await clic(t, lettera(t, 9));
    await clic(t, lettera(t, 9), di: const Offset(1, 1));
    expect(preso(), 'Grafica');
  });

  prova('il menu del tasto destro si chiude anche premendo lì accanto',
      (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async => switch (c.method) {
              'Clipboard.hasStrings' => {'value': true},
              'Clipboard.getData' => {'text': 'x'},
              _ => null
            });
    Future<void> guarda(Finder campo, List<Offset> accanto) async {
      final s = t.state<EditableTextState>(campo);
      bool menu() => s.selectionOverlay?.toolbarIsVisible ?? false;
      for (final dove in accanto) {
        await clic(t, t.getRect(campo).centerLeft + const Offset(30, 0),
            tasto: kSecondaryMouseButton);
        expect(menu(), isTrue, reason: '$dove');
        await clic(t, dove);
        expect(menu(), isFalse, reason: '$dove');
      }
      await gira(t);
    }

    await apriFinestra(t, const Size(1000, 700));
    cambiaNome(pc(0), inRubrica: false);
    await gira(t);
    final finestrella = t.getRect(find.byType(Finestrella));
    await guarda(campi().first, [
      t.getRect(find.byType(Scrivibile).last).topLeft + const Offset(12, 4),
      // il titolo, e fuori
      finestrella.topLeft + const Offset(40, 40)
    ]);
    // lì il campo non perde la tastiera
    expect(t.widget<EditableText>(campi().first).focusNode.hasFocus, isTrue);
    await premiTesto(t, 'Annulla');

    await t.enterText(find.byType(EditableText), '905771320');
    await gira(t);
    await guarda(find.byType(EditableText), [
      t.getRect(find.byType(Scrivibile)).topLeft + const Offset(12, 4),
      t.getCenter(find.text('Connetti').first)
    ]);
    expect(collegati(), ['905771320']);
  });

  for (final (pagina, parola, accesa, quale) in [
    (avanzate, 'indirizzo ip', kOptionDirectServer, kOptionDirectAccessPort),
    (
      accesso,
      'scollega chi',
      kOptionAllowAutoDisconnect,
      kOptionAutoDisconnectTimeout
    )
  ]) {
    prova('svuotando la ricerca il numero scritto lì si salva: $parola',
        (t) async {
      finto.opzioni[accesa] = 'Y';
      await apri(t, pagina, misura: const Size(1000, 760));
      Finder dentro(Type chi, Type cosa) =>
          find.descendant(of: find.byType(chi), matching: find.byType(cosa));
      await t.enterText(dentro(CampoCerca, EditableText), parola);
      await gira(t);
      await premi(t, find.byType(Cifra));
      await t.enterText(dentro(Cifra, EditableText), '345');
      await gira(t);
      await premi(t, dentro(CampoCerca, Tocco));
      expect(finto.opzioni[quale], '345');
      expect(
          t
              .widget<EditableText>(dentro(CampoCerca, EditableText))
              .focusNode
              .hasFocus,
          isTrue);
    });
  }

  prova('tornando indietro si riprende a scrivere nel campo', (t) async {
    await apriFinestra(t, const Size(1000, 760));
    final campo = find.byType(EditableText);
    await t.enterText(campo, '905');
    await gira(t);
    DesktopTabPage.onAddSetting(initialPage: SettingsTabKey.general);
    await gira(t);
    expect(find.byType(Impostazioni), findsOneWidget);
    await premiTesto(t, 'Impostazioni');
    expect(t.takeException(), isNull);
    expect(t.widget<EditableText>(campo).focusNode.hasFocus, isTrue);
    await t.enterText(campo, '9057');
    expect(t.widget<EditableText>(campo).controller.text, '9 057');
  });

  prova('con Tab si resta nella pagina che si vede', (t) async {
    await apri(t, SettingsTabKey.general,
        misura: const Size(1000, 760), sblocca: false);
    for (var i = 0; i < 40; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<DesktopHomePage>(),
          isNull);
    }
  });

  prova('una finestra bassa: il titolo, tutti i campi e cosa non va',
      (t) async {
    finto.fissi['mainGetOptions'] = (_) => Future<String>.value('{}');
    finto.fissi['mainTestIfValidServer'] =
        (_) => Future<String>.value('failed');
    await apri(t, avanzate, misura: const Size(440, 520));
    await premiTesto(t, 'Server');
    expect(campi().last.hitTestable(), findsOneWidget);
    // sul Mac lì sopra, fino a 33, ci sono i tre pulsanti della finestra; le
    // lettere cominciano 4 punti sotto l'inizio della riga
    final titolo = find.descendant(
        of: find.byType(Finestrella), matching: find.text('Server'));
    if (isMacOS) expect(t.getRect(titolo).top + 4, greaterThan(33));
    await scrivi(t, 0, 'niente.it');
    await premiTesto(t, 'Salva');
    // il fondo della scritta: prima restava sotto il bordo
    final r = t.getRect(find.byType(Sbaglio));
    expect(
        t.hitTestOnBinding(r.bottomLeft + const Offset(4, -4)).path,
        contains(predicate<HitTestEntry>((e) =>
            e.target ==
            t.renderObject(find.descendant(
                of: find.byType(Sbaglio), matching: find.byType(RichText))))));
    expect(campi().first.hitTestable(), findsOneWidget);
  });

  prova('con tante etichette si vede insieme il campo e cosa non va',
      (t) async {
    rubrica();
    gFFI.abModel.addressbooks['Mia']!.tags
        .addAll([for (var i = 0; i < 30; i++) 'Etichetta $i']);
    await apriFinestra(t, const Size(800, 600));
    nuovoComputer();
    await gira(t);
    Future<void> sbaglia(String come) async {
      await premiTesto(t, 'Aggiungi');
      expect(find.text('È già in questa rubrica').hitTestable(), findsOneWidget,
          reason: come);
      expect(campi().first.hitTestable(), findsOneWidget, reason: come);
    }

    // chi li aggiunge uno dopo l'altro può sbagliare due volte allo stesso modo
    for (final id in ['905771320', '311902458']) {
      await scrivi(t, 0, id);
      await sbaglia(id);
    }
    // anche scendendo a scegliere l'ultima etichetta
    for (final come in ['scelta', 'tolta']) {
      await premiTesto(t, 'Etichetta 29');
      expect(campi().first.hitTestable(), findsNothing);
      await sbaglia(come);
    }
  });

  prova('quando si legge cosa non va la tastiera resta dove era', (t) async {
    await apriFinestra(t, const Size(1000, 760));
    unawaited(modulo(
        titolo: 'Prova',
        campi: [Campo('Nome', facoltativo: true)],
        altro: (_, __) => [
              for (final nome in ['Una', 'Due'])
                Casella(nome, true, vai: (_) {})
            ],
        pulsante: 'Vai',
        fai: (_) async => (-1, 'Non va')));
    await gira(t);
    for (var i = 0; i < 2; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await gira(t);
    String? dove() => FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<Casella>()
        ?.testo;
    expect(dove(), 'Due');
    await premiTesto(t, 'Vai');
    sbagliata('Non va');
    expect(dove(), 'Due');
  });

  prova('i server', (t) async {
    finto.fissi['mainGetOptions'] = (_) => Future<String>.value(jsonEncode({
          'custom-rendezvous-server': finto.opzioni['custom-rendezvous-server']
        }));
    finto.fissi['mainTestIfValidServer'] = (Map a) =>
        Future<String>.value(a['server'] == 'niente.it' ? 'failed' : '');
    await apri(t, avanzate);
    await premiTesto(t, 'Server');
    expect(find.textContaining('incollala in Server ID'), findsOneWidget);
    await scrivi(t, 0, 'niente.it');
    await premiTesto(t, 'Salva');
    sbagliata(
        'Non trovo questo server: controlla com\'è scritto e la connessione');
    await scrivi(t, 0, 'desk.bianchi.it/');
    await scrivi(t, 1, 'niente.it');
    await premiTesto(t, 'Salva');
    expect(t.widget<EditableText>(campi().at(1)).focusNode.hasFocus, isTrue);
    await scrivi(t, 1, 'relay.bianchi.it');
    await scrivi(t, 2, 'api.bianchi.it');
    await premiTesto(t, 'Salva');
    sbagliata('Deve iniziare con http:// o https://');
    expect(scritte(), isEmpty);
    await scrivi(t, 2, 'https://api.bianchi.it');
    await scrivi(t, 3, 'chiavefinta');
    await premiTesto(t, 'Copia tutto');
    expect(find.text('Configurazione copiata'), findsOneWidget);
    final tutto = copiato!;
    await premiTesto(t, 'Salva');
    fatta('Server salvato');
    expect(scritte(), [
      (_qui, 'custom-rendezvous-server', 'desk.bianchi.it'),
      (_qui, 'relay-server', 'relay.bianchi.it'),
      (_qui, 'api-server', 'https://api.bianchi.it'),
      (_qui, 'key', 'chiavefinta')
    ]);
    expect(find.text('desk.bianchi.it'), findsOneWidget);

    // una configurazione incollata riempie tutto
    finto.opzioni.clear();
    await premiTesto(t, 'Server');
    await scrivi(t, 0, tutto);
    expect(
        find.text('Configurazione letta: controllala e salva'), findsOneWidget);
    expect([
      for (var i = 0; i < 4; i++)
        t.widget<EditableText>(campi().at(i)).controller.text
    ], [
      'desk.bianchi.it/',
      'relay.bianchi.it',
      'https://api.bianchi.it',
      'chiavefinta'
    ]);
    expect(scritte(), isEmpty);
  });

  prova('il proxy', (t) async {
    finto.fissi['mainGetSocks'] = Future<List<String>>.value(
        ['socks5://proxy.bianchi.it', 'laura', 'k7m2xq']);
    finto.fissi['mainTestIfValidServer'] = (Map a) =>
        Future<String>.value(a['server'] == 'niente.it' ? 'failed' : '');
    await apri(t, avanzate);
    await premi(t, find.text('Proxy'));
    // la password salvata non si legge
    expect(t.widget<EditableText>(campi().at(2)).obscureText, isTrue);
    await scrivi(t, 0, 'http://niente.it');
    await premiTesto(t, 'Salva');
    sbagliata(
        'Non trovo questo server: controlla com\'è scritto e la connessione');
    expect(chiamata('mainSetSocks'), isFalse);
    await scrivi(t, 0, 'http://proxy.bianchi.it:3128');
    await premiTesto(t, 'Salva');
    fatta('Proxy salvato');
    expect(dati('mainSetSocks'), {
      'proxy': 'http://proxy.bianchi.it:3128',
      'username': 'laura',
      'password': 'k7m2xq'
    });
  });

  prova('proxy ed elenchi già decisi si leggono e basta', (t) async {
    finto.fissi['mainIsOptionFixed'] = true;
    finto.opzioni[kOptionWhitelist] = '192.168.1.20,10.0.0.0/8';
    await apri(t, avanzate);
    for (final voce in ['Proxy', 'Indirizzi IP ammessi']) {
      await premi(t, find.text(voce));
      for (final c in t.widgetList<EditableText>(campi())) {
        expect(c.readOnly, isTrue, reason: voce);
      }
      // e la password del proxy non si scopre
      expect(find.bySemanticsLabel('Mostra'), findsNothing, reason: voce);
      expect(find.text('Salva'), findsNothing, reason: voce);
      await premiTesto(t, 'Chiudi');
      expect(find.byType(Finestrella), findsNothing);
    }
    expect(scritte(), isEmpty);
  });

  prova('quello che la rete non usa non si vede', (t) async {
    finto.fissi['mainIsUsingPublicServer'] = Future<bool>.value(true);
    finto.opzioni.addAll({
      kOptionHideServerSetting: 'Y',
      kOptionHideProxySetting: 'Y',
      kOptionDisableChangeId: 'Y',
      kOptionDisableUnlockPin: 'Y'
    });
    await apri(t, avanzate);
    for (final voce in [
      'Server',
      'Proxy',
      'Accetta certificati non validi',
      'Non usare UDP',
      'ID di questo computer',
      'Sblocca le impostazioni con un PIN'
    ]) {
      expect(find.text(voce), findsNothing, reason: voce);
    }
    expect(find.text('Usa WebSocket'), findsOneWidget);
    expect(find.text('Attesa prima di passare dal server'), findsOneWidget);
    await premi(t, interruttore('Prova via WebRTC'));
    expect(find.text('Attesa prima di passare dal server'), findsNothing);
  });

  prova('la porta e l\'attesa', (t) async {
    finto.opzioni.addAll({kCommConfKeyLang: 'it', kOptionDirectServer: 'Y'});
    await apri(t, avanzate);
    Finder numero(String dire) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Cifra && w.dire == dire),
        matching: find.byType(EditableText));
    Future<String> metti(String dire, String v) async {
      await t.ensureVisible(numero(dire));
      await t.enterText(numero(dire), v);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await gira(t);
      return t.widget<EditableText>(numero(dire)).controller.text;
    }

    const porta = 'Accetta collegamenti con l\'indirizzo IP';
    expect(t.widget<EditableText>(numero(porta)).controller.text, '21118');
    expect(await metti(porta, '30000'), '30000');
    expect(scritte(), [(_qui, kOptionDirectAccessPort, '30000')]);
    expect(await metti(porta, '70000'), '30000');
    expect(scritte(), isEmpty);
    expect(find.text('La porta arriva fino a 65535'), findsOneWidget);
    expect(await metti(porta, ''), '21118');
    expect(scritte(), [(_qui, kOptionDirectAccessPort, '')]);

    const attesa = 'Attesa prima di passare dal server';
    expect(t.widget<EditableText>(numero(attesa)).controller.text, '2,5');
    expect(await metti(attesa, '3,5'), '3,5');
    expect(scritte(), [(_app, kOptionRelayFallbackDelay, '3.5')]);
    expect(await metti(attesa, '4'), '4');
    expect(scritte(), [(_app, kOptionRelayFallbackDelay, '4')]);
    expect(await metti(attesa, '0'), '2,5');
    expect(scritte(), [(_app, kOptionRelayFallbackDelay, '')]);
  });

  prova('gli indirizzi IP ammessi', (t) async {
    await apri(t, avanzate);
    await premiTesto(t, 'Indirizzi IP ammessi');
    await scrivi(t, 0, '192.168.1.20\n10.0.0.999');
    await premiTesto(t, 'Salva');
    sbagliata('Indirizzo IP non valido: 10.0.0.999');
    expect(scritte(), isEmpty);
    await scrivi(t, 0, '192.168.1.20 10.0.0.0/8;fe80::1\n');
    await premiTesto(t, 'Salva');
    fatta('Elenco salvato');
    expect(scritte(),
        [(_qui, kOptionWhitelist, '192.168.1.20,10.0.0.0/8,fe80::1')]);
    expect(find.text('In elenco: 3'), findsOneWidget);
  });

  prova('l\'ID si cambia', (t) async {
    var risposte = <String>[];
    finto.fissi['mainGetAsyncStatus'] =
        (_) => Future<String>.value(risposte.removeAt(0));
    await apri(t, avanzate);
    // l'ID lo dà il server: qui non è mai collegato, quindi non si preme
    expect(find.text(idIntero('482913207')), findsOneWidget);
    expect(
        t.widget<Pulsante>(find.widgetWithText(Pulsante, 'Cambia').first).vai,
        isNull);
    cambiaId(() {});
    await gira(t);
    aperta('Cambia ID');
    await premi(t, find.widgetWithText(Pulsante, 'Cambia').last);
    sbagliata('Manca il nuovo ID');
    await scrivi(t, 0, '3paperi');
    await premi(t, find.widgetWithText(Pulsante, 'Cambia').last);
    sbagliata('Da 6 a 16 caratteri, il primo deve essere una lettera');
    expect(chiamata('mainChangeId'), isFalse);
    await scrivi(t, 0, 'ufficio-bianchi');
    for (final (risposta, perche) in const [
      ('Not available', 'È già preso: scegline un altro'),
      ('Too frequent', 'L\'hai già cambiato da poco: riprova più tardi'),
      ('server_not_support', 'Questo server non permette di cambiare ID'),
      ('deadline has elapsed', 'Non ha funzionato: riprova')
    ]) {
      risposte = [' ', ' ', risposta];
      await premi(t, find.widgetWithText(Pulsante, 'Cambia').last);
      sbagliata(perche);
    }
    risposte = [' ', ''];
    await premi(t, find.widgetWithText(Pulsante, 'Cambia').last);
    fatta('ID cambiato');
    expect(dati('mainChangeId'), {'newId': 'ufficio-bianchi'});
  });

  prova('il PIN si mette, si cambia e si toglie', (t) async {
    finto.fissi['mainGetUnlockPin'] = (_) => finto.opzioni['pin'] ?? '';
    finto.fissi['mainSetUnlockPin'] = (Map a) {
      if ((a['pin'] as String).length == 3)
        return 'Requires at least 4 characters.';
      finto.opzioni['pin'] = a['pin'];
      return '';
    };
    await apri(t, avanzate);
    final voce = interruttore('Sblocca le impostazioni con un PIN');
    await premi(t, voce);
    aperta('Imposta un PIN');
    await premiTesto(t, 'Salva');
    sbagliata('Manca il PIN');
    await scrivi(t, 0, '2718');
    await scrivi(t, 1, '2719');
    await premiTesto(t, 'Salva');
    sbagliata('I due PIN sono diversi: riscrivili');
    await scrivi(t, 0, '271');
    await scrivi(t, 1, '271');
    await premiTesto(t, 'Salva');
    expect(find.byType(Sbaglio), findsOneWidget);
    expect(finto.opzioni['pin'], isNull);
    await scrivi(t, 0, '2718');
    await scrivi(t, 1, '2718');
    await premiTesto(t, 'Salva');
    fatta('PIN salvato');
    expect(finto.opzioni['pin'], '2718');
    expect(t.widget<Interruttore>(voce).acceso, isTrue);
    await premi(t, voce);
    fatta('PIN tolto');
    expect(finto.opzioni['pin'], '');
    expect(t.widget<Interruttore>(voce).acceso, isFalse);
  });

  // --- blocco

  prova('da bloccate non si cambia niente, tranne le voci libere', (t) async {
    finto.fissi['mainHasValid2FaSync'] = true;
    finto.opzioni
        .addAll({kOptionDirectServer: 'Y', kOptionAllowAutoDisconnect: 'Y'});
    for (final pagina in [accesso, avanzate]) {
      await apri(t, pagina, sblocca: false);
      expect(scritto('Queste impostazioni sono bloccate.'), findsOneWidget);
      final libere = {
        // nella versione di prima stavano fuori dal lucchetto
        if (pagina == accesso) ...[
          'Gli altri possono collegarsi',
          if (isMacOS) 'Nascondi lo schermo a chi passa',
          'Togli lo sfondo della scrivania',
          'Registra in video chi si collega',
          'Audio da mandare'
        ],
        if (pagina == avanzate) ...[
          'Prova via TCP',
          'Prova via UDP',
          'Prova via IPv6',
          'Prova via WebRTC',
          'Un solo collegamento per ogni tunnel',
          'Attesa prima di passare dal server',
          'Tieni aperti i terminali quando ti scolleghi',
          'I programmi possono copiare negli appunti',
          'Codec',
          'Comprimi con la scheda video',
          'Adatta la qualità alla linea',
          'Colore reale (4:4:4)',
          'Usa il rendering delle texture',
          'Metodo per oscurare lo schermo',
          if (isWindows) ...['Rendering Direct3D', 'Cattura con DirectX'],
          if (isLinux) ...[
            'Disegna senza scheda video',
            'Cattura lo schermo dalla scheda video'
          ]
        ]
      };
      final attive = <String>{
        for (final dynamic w in t.allWidgets)
          if (w is Interruttore || w is Segmenti || w is Tendina || w is Carte
              ? w.vai != null
              : w is Cifra && w.scrivi != null)
            w.dire
      };
      expect(attive, libere);
      // sotto il lucchetto niente che si possa cambiare
      for (final r in t.widgetList<RiquadroImp>(find.byType(RiquadroImp))) {
        expect(r.lucchetto && r.sezione.righe.any((v) => v.libera), isFalse,
            reason: r.sezione.titolo);
      }
      // e nessun titolo due volte, neanche cercando
      List<String> titoli() => [
            for (final r in t.widgetList<RiquadroImp>(find.byType(RiquadroImp)))
              if (r.sezione.titolo.isNotEmpty) r.sezione.titolo
          ];
      expect(titoli().toSet().length, titoli().length, reason: '${titoli()}');
      cercaImpostazione.text = 'collega';
      await gira(t);
      expect(find.byType(RiquadroImp).evaluate().length,
          greaterThan(titoli().length));
      expect(titoli().toSet().length, titoli().length, reason: '${titoli()}');
      cercaImpostazione.clear();
      await gira(t);
      // Windows a un amministratore non chiede la password, solo un sì
      expect(scritto('Per cambiarle serve la password di amministratore.'),
          isWindows ? findsNothing : findsOneWidget);
      // un clic su una voce chiede di sbloccare, e non la cambia
      finto.fissi['mainCheckSuperUserPermission'] = Future<bool>.value(false);
      await premi(
          t,
          find
              .text(pagina == accesso
                  ? 'Usare mouse e tastiera'
                  : 'Usa WebSocket')
              .first);
      expect(chiamata('mainCheckSuperUserPermission'), isTrue);
      expect(scritte(), isEmpty);
      expect(scritto('Queste impostazioni sono bloccate.'), findsOneWidget);
      for (final riga in pagina == accesso
          ? ['Chi può collegarsi', 'Gestisci']
          : ['Server', 'Proxy', 'Indirizzi IP ammessi']) {
        await premi(t, find.text(riga).first);
        expect(find.byType(Finestrella), findsNothing, reason: riga);
      }
      if (pagina == accesso) {
        // quelle libere si cambiano senza sbloccare, anche cercandole
        finto.chiamate.clear();
        const libera = 'Registra in video chi si collega';
        await premi(t, interruttore(libera));
        cercaImpostazione.text = 'registra in video chi';
        await gira(t);
        expect(scritto('Queste impostazioni sono bloccate.'), findsNothing);
        await premi(t, interruttore(libera));
        expect(chiamata('mainCheckSuperUserPermission'), isFalse);
        expect(scritte(), [
          ('mainSetOption', kOptionAllowAutoRecordIncoming, 'Y'),
          ('mainSetOption', kOptionAllowAutoRecordIncoming, '')
        ]);
        cercaImpostazione.clear();
        await gira(t);
      }
      finto.fissi['mainCheckSuperUserPermission'] = Future<bool>.value(true);
      await premiTesto(t, 'Sblocca');
      expect(find.text('Impostazioni sbloccate'), findsOneWidget);
      expect(scritto('Queste impostazioni sono bloccate.'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    }
  });

  prova('con un PIN si sblocca con quello', (t) async {
    finto.fissi['mainGetUnlockPin'] = '2718';
    // prima bastava che fossero fissi gli IP ammessi per saltarlo
    finto.fissi['mainIsOptionFixed'] = (Map a) => a['key'] == kOptionWhitelist;
    await apri(t, accesso, sblocca: false);
    expect(scritto('Per cambiarle serve il tuo PIN.'), findsOneWidget);
    await premiTesto(t, 'Sblocca');
    aperta('Scrivi il PIN');
    final sblocca = find.descendant(
        of: find.byType(Finestrella), matching: find.text('Sblocca'));
    await premi(t, sblocca);
    sbagliata('Manca il PIN');
    await scrivi(t, 0, '1111');
    await premi(t, sblocca);
    sbagliata('Non è il PIN giusto. Riprova.');
    expect(scritto('Queste impostazioni sono bloccate.'), findsOneWidget);
    await scrivi(t, 0, '2718');
    await premi(t, sblocca);
    fatta('Impostazioni sbloccate');
    expect(scritto('Queste impostazioni sono bloccate.'), findsNothing);
    expect(chiamata('mainCheckSuperUserPermission'), isFalse);
  });

  prova('se il PIN non è permesso serve l\'amministratore', (t) async {
    finto.fissi['mainGetUnlockPin'] = '2718';
    finto.opzioni[kOptionDisableUnlockPin] = 'Y';
    await apri(t, accesso, sblocca: false);
    await premiTesto(t, 'Sblocca');
    expect(find.byType(Finestrella), findsNothing);
    expect(chiamata('mainCheckSuperUserPermission'), isTrue);
  });

  prova('chi controlla da lontano non le cambia', (t) async {
    await apri(t, accesso);
    stateGlobal.videoConnCount.value = 1;
    await t.pump(const Duration(seconds: 1));
    await gira(t);
    expect(scritto('Qualcuno è collegato a questo computer.'), findsOneWidget);
    for (final i in t.widgetList<Interruttore>(find.byType(Interruttore))) {
      expect(i.vai, isNull, reason: i.dire);
    }
    stateGlobal.videoConnCount.value = 0;
  });

  // --- misure

  void tutto() {
    finto.fissi.addAll({
      'mainHasValid2FaSync': true,
      'mainHasValidBotSync': true,
      'mainGetUnlockPin': '2718',
      'mainGetSocks': Future<List<String>>.value(['proxy.it', '', ''])
    });
    finto.opzioni.addAll({
      for (final v in [...interruttori[accesso]!, ...interruttori[avanzate]!])
        v.$3: 'Y'
    });
  }

  for (final (come, daDestra, parole, chiaro) in const [
    ('', false, false, false),
    (', da destra a sinistra', true, false, true),
    (', parole più lunghe', false, true, false)
  ]) {
    for (final pagina in [accesso, avanzate]) {
      prova('a ogni larghezza si vede tutto: ${pagina.name}$come', (t) async {
        tutto();
        Finto.parole = parole;
        await apri(t, pagina,
            misura: const Size(1000, 5000),
            chiaro: chiaro,
            daDestra: daDestra,
            sblocca: false);
        for (var w = 1000.0; w >= 440; w -= 20) {
          final finestra = Size(w, 5000);
          t.view.physicalSize = finestra * 2;
          await gira(t);
          expect(t.takeException(), isNull, reason: 'larga $w');
          // quello che è nell'altra scheda non sta da nessuna parte
          expect(persi(t, finestra).where((x) => !x.contains('NaN')), isEmpty,
              reason: 'larga $w');
          // il nome della scheda si accorcia quando la barra è stretta
          if (!parole) {
            expect(tagliate(t).where((x) => x != 'Impostazioni'), isEmpty,
                reason: 'larga $w');
          }
        }
      });
    }

    prova('le finestrelle stanno in una finestra piccola$come', (t) async {
      tutto();
      Finto.parole = parole;
      finto.fissi['mainGenerate2Fa'] = Future<String>.value(
          'otpauth://totp/x?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP');
      finto.fissi['mainGetTrustedDevices'] = Future<String>.value(jsonEncode({
        'devices': [
          for (var i = 1; i < 4; i++)
            {
              'record_id': [i],
              'time': i,
              'expires_at': 1800000000000,
              'id': '35190628$i',
              'name': 'Server-Contabilita-Sede-Centrale-Bologna',
              'platform': 'Linux'
            }
        ]
      }));
      finto.fissi['mainGetOptions'] = Future<String>.value('{}');
      const misura = Size(440, 520);
      await apri(t, accesso,
          misura: misura, chiaro: chiaro, daDestra: daDestra, sblocca: false);
      final tutte = <String, void Function()>{
        'server': () => finestraServer(() {}),
        'proxy': () => finestraProxy(() {}),
        'verifica': () => attivaVerifica(() {}),
        'togli la verifica': () => togliVerifica(() {}),
        'telegram': () => collegaTelegram(() {}),
        'scollega telegram': () => scollegaTelegram(() {}),
        'fidati': dispositiviFidati,
        'ip': () => ipAmmessi(() {}),
        'id': () => idAmmessi(() {}),
        'cambia id': () => cambiaId(() {}),
        'imposta il pin': () => impostaPin(() {}),
        'scrivi il pin': () => scriviPin('2718', () {}),
        'schermo': () => dimenticaSchermo(() {})
      };
      for (final MapEntry(key: nome, value: apri) in tutte.entries) {
        apri();
        await gira(t);
        expect(find.byType(Finestrella), findsOneWidget, reason: nome);
        expect(t.takeException(), isNull, reason: nome);
        // i pulsanti restano interi, a costo di andare a capo
        for (final p in find
            .descendant(
                of: find.byType(Finestrella), matching: find.byType(Pulsante))
            .evaluate()) {
          final r = (p.renderObject! as RenderBox).localToGlobal(Offset.zero) &
              p.size!;
          expect(r.left >= 0 && r.right <= misura.width, isTrue, reason: nome);
        }
        // Esc chiude, e non fa niente
        scritte();
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await gira(t);
        expect(find.byType(Finestrella), findsNothing, reason: nome);
        expect(scritte(), isEmpty, reason: nome);
      }
    });
  }

  if (isWindows) {
    prova('solo Windows: Desktop remoto, stampante, cartella', (t) async {
      final cartella = Directory.systemTemp.path;
      finto.fissi.addAll({
        'mainVideoSaveDirectory': cartella,
        'mainIsShareRdp': false,
        'mainGetCommonSync': (Map a) =>
            '${a['key'] == 'is-support-printer-driver'}'
      });
      await apri(t, avanzate);
      await premi(t, interruttore('Condividi la sessione Desktop remoto'));
      expect(dati('mainSetShareRdp'), {'enable': true});
      paginaChiesta.value = accesso;
      await gira(t);
      expect(find.textContaining(cartella), findsOneWidget);
      await premiIn(t, 'Stampante CondividOS', 'Installa');
      expect(dati('mainSetCommon'), {'key': 'install-printer', 'value': ''});
      // finché non ha finito non si ripreme
      expect(t.widget<Pulsante>(find.widgetWithText(Pulsante, 'Installa')).vai,
          isNull);
      evento('install-printer-res', {'success': false, 'msg': 'x'});
      await gira(t);
      expect(find.text('Non ha funzionato: riprova\nx'), findsOneWidget);
      finto.fissi['mainGetCommonSync'] = 'true';
      evento('install-printer-res', {'success': true, 'msg': ''});
      await gira(t);
      expect(find.text('Installata e pronta.'), findsOneWidget);
      // senza il permesso di stampare non serve
      await premi(t, interruttore('Stampare sulla sua stampante'));
      expect(find.text('Stampante CondividOS'), findsNothing);
    });
  }

  if (isLinux) {
    prova('solo Linux: lo schermo scelto su Wayland', (t) async {
      var ricordato = 'abc';
      finto.fissi['mainHandleWaylandScreencastRestoreToken'] = (Map a) {
        if (a['value'] == 'clear') ricordato = '';
        return Future<String>.value(ricordato);
      };
      await apri(t, avanzate);
      await premiIn(t, 'Schermo scelto su Wayland', 'Dimentica');
      aperta('Dimenticare lo schermo scelto?');
      await premi(
          t,
          find.descendant(
              of: find.byType(Finestrella), matching: find.text('Dimentica')));
      fatta('Schermo dimenticato');
      expect(find.text('Schermo scelto su Wayland'), findsNothing);
    });
  }
}
