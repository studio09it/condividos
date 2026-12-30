import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:visibility_detector/visibility_detector.dart';

class _Binding extends Fake implements RustdeskImpl {
  final scollegati = <int>[];
  String chiediConferma = '';

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) =>
      key == 'enable-confirm-closing-tabs' ? chiediConferma : '';

  @override
  Future<void> mainSetLocalOption(
      {required String key, required String value, dynamic hint}) async {}

  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';

  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';

  @override
  String mainGetPeerOptionSync(
          {required String id, required String key, dynamic hint}) =>
      '';

  @override
  bool isDisableAb({dynamic hint}) => false;

  @override
  bool isDisableAccount({dynamic hint}) => false;

  @override
  bool isDisableGroupPanel({dynamic hint}) => false;

  @override
  bool isCustomClient({dynamic hint}) => true;

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  int getDoubleClickTime({dynamic hint}) => 500;

  @override
  bool cmCanElevate({dynamic hint}) => false;

  @override
  String mainSupportedPrivacyModeImpls({dynamic hint}) => '[]';

  @override
  Future<void> cmCloseConnection({required int connId, dynamic hint}) async =>
      scollegati.add(connId);

  @override
  Future<void> cmCheckClickTime({required int connId, dynamic hint}) async {}

  @override
  Future<double> cmGetClickTime({dynamic hint}) async => 0;

  @override
  Future<void> sessionClose(
      {required UuidValue sessionId, dynamic hint}) async {}
}

/// Il pulsante rosso della finestra di chi riceve, che esiste solo su Mac.
void main() {
  final binding = _Binding();
  final finestra = <String>[];
  final domanda = find.text('Disconnect all devices?');

  setUpAll(() async {
    isTest = true;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    platformFFI.setBindingForTesting(binding);
    await initGlobalFFI();
  });

  Future<void> apri(WidgetTester tester, Client client) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    for (final canale in ['window_manager', 'org.rustdesk.rustdesk/host']) {
      messenger.setMockMethodCallHandler(MethodChannel(canale), (call) async {
        finestra.add(call.method);
        return call.method.startsWith('is') ? false : null;
      });
    }
    binding.scollegati.clear();
    binding.chiediConferma = '';
    final model = gFFI.serverModel;
    model.clients
      ..clear()
      ..add(client);
    model.tabController.state.value.tabs.clear();
    model.tabController.add(TabInfo(
        key: '${client.id}',
        label: client.name,
        closable: false,
        page: const SizedBox()));
    await tester.pumpWidget(MaterialApp(
        navigatorKey: globalKey,
        theme: MyTheme.lightTheme,
        home: const DesktopServerPage()));
    await tester.pump(const Duration(seconds: 1));
    expect(finestra, contains('setPreventClose'));
    finestra.clear();
    addTearDown(gFFI.dialogManager.dismissAll);
  }

  Future<void> premiRosso(WidgetTester tester) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'window_manager',
        const StandardMethodCodec().encodeMethodCall(
            const MethodCall('onEvent', {'eventName': 'close'})),
        (_) {});
    await tester.pump(const Duration(seconds: 1));
  }

  Client collegato() =>
      Client(7, true, false, false, 'Giulia', '123456789', true, true, true);

  testWidgets('chiede prima di scollegare e Annulla non cambia niente',
      (tester) async {
    await apri(tester, collegato());
    await premiRosso(tester);
    await premiRosso(tester);
    expect(domanda, findsOneWidget);
    expect(finestra, isNot(contains('hide')));

    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(seconds: 1));
    expect(domanda, findsNothing);
    expect(binding.scollegati, isEmpty);
    expect(finestra, isNot(contains('terminate')));

    await premiRosso(tester);
    await tester.tap(find.text('Disconnect all'));
    await tester.pump(const Duration(seconds: 1));
    expect(binding.scollegati, [7]);
    expect(finestra, contains('terminate'));
  }, skip: !Platform.isMacOS);

  testWidgets('se se ne vanno tutti si chiude anche a domanda aperta',
      (tester) async {
    await apri(tester, collegato());
    await premiRosso(tester);
    expect(domanda, findsOneWidget);
    gFFI.serverModel.clients.first.disconnected = true;
    await premiRosso(tester);
    expect(finestra, contains('terminate'));
  }, skip: !Platform.isMacOS);

  testWidgets('niente domanda per chi sta solo chiedendo di entrare',
      (tester) async {
    await apri(tester, collegato()..authorized = false);
    await premiRosso(tester);
    expect(domanda, findsNothing);
    expect(finestra, contains('terminate'));
  }, skip: !Platform.isMacOS);

  testWidgets('niente domanda se la conferma è spenta', (tester) async {
    await apri(tester, collegato());
    binding.chiediConferma = 'N';
    await premiRosso(tester);
    expect(domanda, findsNothing);
    expect(binding.scollegati, [7]);
  }, skip: !Platform.isMacOS);
}
