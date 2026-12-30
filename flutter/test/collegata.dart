import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show Int32List;
import 'dart:ui' as ui;

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/screen/desktop_file_transfer_screen.dart';
import 'package:flutter_hbb/desktop/screen/desktop_port_forward_screen.dart';
import 'package:flutter_hbb/desktop/screen/desktop_remote_screen.dart';
import 'package:flutter_hbb/desktop/screen/desktop_terminal_screen.dart';
import 'package:flutter_hbb/desktop/screen/desktop_view_camera_screen.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/main.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'finto.dart';

// CondividOS: le finestre dei collegamenti nelle prove. Al posto del nucleo in
// Rust c'è [manda]: gli stessi eventi che arriverebbero dall'altro computer.

final _canali = <String, StreamController<EventToUI>>{};

/// Quello che il nucleo dice alla finestra di [id].
void manda(String id, String nome, [Map<String, dynamic> dati = const {}]) =>
    _canali[id]!.add(EventToUI.event(jsonEncode({'name': nome, ...dati})));

/// Le cartelle dei due computer: percorso, poi nome, tipo (0 cartella, 3 disco,
/// 4 file), byte e quanti giorni fa. Un percorso che manca è vuoto.
final cartelle = <String, List<(String, int, int, int)>>{
  '/Users/giulia/Documenti': [
    ('Fatture 2026', 0, 0, 1),
    ('Preventivi', 0, 0, 0),
    ('Contratto Rossi.docx', 4, 88064, 11),
    ('Foto vetrina.zip', 4, 155189248, 7),
    ('Listino primavera.pdf', 4, 2516582, 0),
    ('Note riunione.txt', 4, 4096, 14)
  ],
  '/Users/giulia/Documenti/Preventivi': [
    ('Preventivo con un nome lunghissimo, da tagliare (copia 2).pdf', 4, 918, 3)
  ],
  '/Users/giulia': [('Documenti', 0, 0, 0), ('Scrivania', 0, 0, 2)],
  '/Users': [('giulia', 0, 0, 0)],
  r'C:\Users\reception\Desktop': [
    ('Listini', 0, 0, 0),
    ('Scansioni', 0, 0, 9),
    ('Listino primavera.pdf', 4, 2202009, 27),
    ('Logo insegna.svg', 4, 28672, 17),
    ('Ordini dicembre.xlsx', 4, 319488, 1),
    ('Turni reception.pdf', 4, 194560, 27)
  ],
  r'C:\Users\reception': [('Desktop', 0, 0, 0), ('Documents', 0, 0, 4)],
  r'C:\': [('Users', 0, 0, 0), ('Windows', 0, 0, 400)],
  '/': [('C:', 3, 0, 0), ('D:', 3, 0, 0)]
};

String _cartella(String dove) => jsonEncode({
      'id': 0,
      'path': dove,
      'entries': [
        for (final (nome, tipo, byte, giorni)
            in cartelle[dove] ?? const <(String, int, int, int)>[])
          {
            'name': nome,
            'entry_type': tipo,
            'size': byte,
            'modified_time': DateTime.now()
                    .subtract(Duration(days: giorni))
                    .millisecondsSinceEpoch ~/
                1000
          }
      ]
    });

/// Da mettere fra i [Finto.fissi] prima di aprire una finestra.
Map<String, dynamic> fissiCollegata() {
  Stream<EventToUI> parte(Map a) {
    final c = _canali[a['id']] = StreamController<EventToUI>();
    return c.stream;
  }

  return {
    'mainGetHomeDir': Future.value('/Users/giulia/Documenti'),
    'sessionReadLocalDirSync': (Map a) =>
        Future<String>.value(_cartella(a['path'])),
    'sessionReadRemoteDir': (Map a) {
      manda(_canali.keys.first, 'file_dir',
          {'is_local': 'false', 'value': _cartella(a['path'])});
      return Future<void>.value();
    },
    'sessionAddSync': '',
    'sessionStart': parte,
    'sessionStartWithDisplays': parte,
    'isSupportMultiUiSession': true,
    'peerGetSessionsCount': 1,
    'sessionGetViewStyle': Future<String?>.value('adaptive'),
    'sessionGetScrollStyle': Future<String?>.value('scrollauto'),
    'sessionGetImageQuality': Future<String?>.value('balanced'),
    'sessionGetKeyboardMode': Future<String?>.value('map'),
    'sessionIsKeyboardModeSupported': true,
    'sessionGetToggleOption': Future<bool?>.value(false),
    'sessionGetEdgeScrollEdgeThickness': Future<int?>.value(100),
    'sessionGetTrackpadSpeed': Future<int?>.value(100),
    'sessionGetCustomImageQuality':
        Future<Int32List?>.value(Int32List.fromList([50])),
    'sessionAlternativeCodecs': Future<String>.value(jsonEncode(
        {'vp8': true, 'vp9': true, 'av1': true, 'h264': true, 'h265': true})),
    'mainSupportedInputSource':
        '[["Input source 1","input_source_1_tip"],["Input source 2","input_source_2_tip"]]',
    'mainGetInputSource': 'Input source 1',
    'mainGetPeerSync': (Map a) {
      final i =
          [for (final c in computer) c.$1.replaceAll(' ', '')].indexOf(a['id']);
      return i < 0
          ? '{}'
          : jsonEncode({
              'info': {
                'hostname': computer[i].$2,
                'username': computer[i].$3,
                'platform': computer[i].$4
              },
              'port_forwards': [
                [8080, 'localhost', 80],
                [15432, '192.168.1.20', 5432]
              ]
            });
    },
  };
}

/// I pezzi del sistema che le finestre dei collegamenti chiamano in più.
void _canaliFinti() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final (nome, fai) in <(String, Object? Function(MethodCall))>[
    for (final n in ['texture_rgba_renderer', 'flutter_gpu_texture_renderer'])
      (n, (c) => c.method == 'createTexture' ? -1 : null),
    ('flutter/windowsize', (_) => null),
    ('mixin.one/flutter_multi_window_channel', (_) => null),
    (
      'mixin.one/flutter_multi_window',
      (c) => switch (c.method) {
            'getFrame' => {
                'left': 0.0,
                'top': 0.0,
                'width': 0.0,
                'height': 0.0
              },
            final n when n.startsWith('is') => false,
            _ => null
          }
    )
  ]) {
    m.setMockMethodCallHandler(MethodChannel(nome), (c) async => fai(c));
  }
  m.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage([null]));
}

enum Finestra { sessione, file, telecamera, terminale, tunnel, rdp }

/// Nella stessa finestra si apre un altro collegamento, come quando lo chiede la
/// finestra principale; [evento] è uno dei kWindowEventNew….
Future<void> altraScheda(WidgetTester t, String id, String evento) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      'mixin.one/flutter_multi_window_channel',
      const StandardMethodCodec().encodeMethodCall(MethodCall(evento, {
        'fromWindowId': 0,
        'arguments': jsonEncode({'id': id})
      })),
      (_) {});
}

/// Quella di [apriCollegata], per chi la usa più di una volta.
FFI ffiDi(String id) => Get.find<FFI>(tag: id);

/// Apre la finestra vera di un collegamento con [id], che resta in attesa.
Future<void> apriCollegata(WidgetTester t, Finestra quale, Size misura,
    {String id = '905771320',
    bool chiaro = false,
    bool daDestra = false}) async {
  kWindowId = 1;
  kWindowType = switch (quale) {
    Finestra.sessione => WindowType.RemoteDesktop,
    Finestra.file => WindowType.FileTransfer,
    Finestra.telecamera => WindowType.ViewCamera,
    Finestra.terminale => WindowType.Terminal,
    _ => WindowType.PortForward
  };
  stateGlobal.setWindowId(1);
  _canaliFinti();
  await Get.deleteAll(force: true);
  finto.fissi.addAll(fissiCollegata());
  _canali.clear();
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = misura * 2;
  addTearDown(t.view.reset);
  final params = <String, dynamic>{
    'id': id,
    'windowId': 1,
    if (quale == Finestra.rdp) 'isRDP': true,
    if (quale == Finestra.tunnel) 'isRDP': false
  };
  final toast = BotToastInit();
  await t.pumpWidget(RepaintBoundary(
      child: GetMaterialApp(
          navigatorKey: globalKey,
          debugShowCheckedModeBanner: false,
          theme: MyTheme.lightTheme,
          darkTheme: MyTheme.darkTheme,
          themeMode: chiaro ? ThemeMode.light : ThemeMode.dark,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: supportedLocales,
          builder: (context, pagina) => toast(
              context,
              Directionality(
                  textDirection: daDestra || Finto.daDestra
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  child: pagina!)),
          home: switch (quale) {
            Finestra.sessione => DesktopRemoteScreen(params: params),
            Finestra.file => DesktopFileTransferScreen(params: params),
            Finestra.telecamera => DesktopViewCameraScreen(params: params),
            Finestra.terminale => DesktopTerminalScreen(params: params),
            _ => DesktopPortForwardScreen(params: params)
          })));
  await gira(t);
}

/// Fa passare il tempo; con un'animazione che non finisce `pumpAndSettle` non
/// tornerebbe più.
Future<void> gira(WidgetTester t, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 60));
  }
}

/// Il collegamento riesce: arrivano com'è protetto e com'è l'altro computer.
Future<void> collegato(WidgetTester t, String id,
    {String sistema = 'Windows',
    int schermi = 1,
    bool cifrato = true,
    bool diretto = true,
    String versione = '1.4.4',
    bool installato = true,
    Map<String, bool> permessi = const {},
    Map<String, dynamic> altro = const {}}) async {
  manda(id, 'connection_ready', {
    'secure': '$cifrato',
    'direct': '$diretto',
    'stream_type': diretto ? 'TCP' : 'Relay'
  });
  manda(id, 'fingerprint',
      {'fingerprint': '7f1a 03c9 e25b 84d6 90ab 5c3e 17f4 d802'});
  manda(id, 'permission', {
    for (final p in [
      'keyboard',
      'clipboard',
      'audio',
      'file',
      'restart',
      'recording',
      'block_input',
      'privacy_mode'
    ])
      p: '${permessi[p] ?? true}'
  });
  final c = [
    for (final c in computer)
      if (c.$1.replaceAll(' ', '') == id) c,
    computer.first
  ].first;
  manda(id, 'peer_info', {
    'username': c.$3,
    'hostname': c.$2,
    'platform': sistema,
    'sas_enabled': '${sistema == 'Windows' && installato}',
    'displays': jsonEncode([
      for (var i = 0; i < schermi; i++)
        {
          'x': i * 1920,
          'y': 0,
          'width': 1920,
          'height': 1080,
          'cursor_embedded': 0,
          'original_width': 1920,
          'original_height': 1080
        }
    ]),
    'version': versione,
    'features': jsonEncode({'privacy_mode': true}),
    'current_display': '0',
    'resolutions': jsonEncode([
      for (final (l, a) in [(1920, 1080), (1680, 1050), (1280, 720)])
        {'width': l, 'height': a}
    ]),
    'platform_additions': jsonEncode({
      if (sistema == 'Windows') 'is_installed': installato,
      if (sistema == 'Windows') 'idd_impl': 'rustdesk_idd',
      if (sistema == 'Windows')
        'supported_privacy_mode_impl': [
          ['privacy_mode_impl_mag', 'privacy_mode_impl_mag_tip'],
          [
            'privacy_mode_impl_virtual_display',
            'privacy_mode_impl_virtual_display_tip'
          ]
        ],
      'has_file_clipboard': true,
      ...altro
    }),
  });
  await gira(t);
}

/// Si aprono i due pannelli dei file, ognuno nella sua cartella.
Future<void> pannelli(WidgetTester t, String id) async {
  manda(id, 'file_dir',
      {'is_local': 'false', 'value': _cartella(r'C:\Users\reception\Desktop')});
  await t.pump(const Duration(seconds: 2));
  await gira(t);
}

/// Arriva la prima immagine: la scrivania dell'altro computer.
Future<void> immagine(WidgetTester t, String id) async {
  final ffi = ffiDi(id);
  await ffi.imageModel.update(scrivania(ffi.ffiModel.rect?.size));
  await ffi.onEvent2UIRgba();
  await gira(t);
}

/// Una scrivania finta: sfondo, una finestra aperta, la barra in basso.
ui.Image scrivania([Size? misura]) {
  final m = misura ?? const Size(1920, 1080);
  final r = ui.PictureRecorder(), c = Canvas(r);
  void rett(double x, double y, double l, double a, int colore,
          [double raggio = 0]) =>
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, l, a), Radius.circular(raggio)),
          Paint()..color = Color(colore));
  rett(0, 0, m.width, m.height, 0xFF1D4F73);
  rett(0, m.height * .55, m.width, m.height * .45, 0xFF17405E);
  for (var i = 0; i < 5; i++) {
    rett(36, 40.0 + i * 120, 64, 64, 0xFFE7EDF3, 10);
    rett(28, 112.0 + i * 120, 80, 10, 0x99FFFFFF, 5);
  }
  rett(420, 150, 1080, 700, 0xFFF7F7F5, 12);
  rett(420, 150, 1080, 54, 0xFFE3E4E8, 12);
  for (var i = 0; i < 12; i++) {
    rett(470, 250.0 + i * 46, i % 4 == 3 ? 420 : 860, 14, 0xFFC4C8D0, 7);
  }
  rett(0, m.height - 60, m.width, 60, 0xFFE9EDF2);
  for (var i = 0; i < 6; i++) {
    rett(m.width / 2 - 180 + i * 62, m.height - 48, 36, 36, 0xFF8AA0B8, 8);
  }
  return r.endRecording().toImageSync(m.width.toInt(), m.height.toInt());
}

/// Chiude la finestra e lascia finire i conti alla rovescia.
Future<void> chiudiCollegata(WidgetTester t) async {
  gFFI.dialogManager.dismissAll();
  await gira(t, 2);
  await t.pumpWidget(const SizedBox());
  for (final c in _canali.values) {
    unawaited(c.close());
  }
  await t.pump(const Duration(seconds: 12));
}
