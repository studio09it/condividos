// original cm window in Sciter version.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/entrata_scheda.dart';
import 'package:flutter_hbb/desktop/casa/finestra_entrata.dart';
import 'package:flutter_hbb/desktop/casa/in_entrata.dart';
import 'package:flutter_hbb/desktop/casa/menu.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../common.dart';
import '../../models/platform_model.dart';
import '../../models/server_model.dart';

// CondividOS: qui c'è chi apre, chiude e protegge la finestra di chi riceve un
// collegamento; quello che si vede è in casa/in_entrata.dart.

/// Set only by this window's own close control, and only once the user has confirmed. Any other
/// way the window can go - a session logout closing every window, the window manager, a native
/// title-bar button this app does not draw - leaves it false, which is the honest answer:
/// nothing in that close says who asked for it. It lives at file scope because the control that
/// sets it (`ConnectionManagerState`) and the handler that reads it (`_DesktopServerPageState`)
/// are different widgets.
bool _cmClosedByOperator = false;

class DesktopServerPage extends StatefulWidget {
  const DesktopServerPage({Key? key}) : super(key: key);

  @override
  State<DesktopServerPage> createState() => _DesktopServerPageState();
}

class _DesktopServerPageState extends State<DesktopServerPage>
    with WindowListener, AutomaticKeepAliveClientMixin {
  final tabController = gFFI.serverModel.tabController;

  _DesktopServerPageState() {
    gFFI.ffiModel.updateEventListener(gFFI.sessionId, "");
    Get.put<DesktopTabController>(tabController);
    tabController.onRemoved = (_, id) {
      onRemoveId(id);
    };
  }

  // La domanda è aperta: il pulsante rosso del Mac le resta sopra e si può ripremere
  bool _confirmingClose = false;

  @override
  void initState() {
    windowManager.addListener(this);
    // Se no il pulsante rosso chiude la finestra prima della domanda di onWindowClose
    if (isMacOS) windowManager.setPreventClose(true);
    super.initState();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowClose() async {
    // CondividOS: il pulsante rosso del Mac arriva qui senza passare da
    // handleWindowCloseButton, quindi la domanda si fa qui. Se non c'è più nessuno
    // collegato la finestra si chiude da sola, anche con la domanda ancora aperta.
    if (isMacOS && collegati.isNotEmpty) {
      if (_confirmingClose) return;
      _confirmingClose = true;
      final confirmed = await chiediTutti();
      _confirmingClose = false;
      if (!confirmed) return;
    }
    // Other platforms keep the old behaviour exactly: the ambiguity this guards against is a
    // Linux session logout, which closes every window in the session.
    final byOperator = _cmClosedByOperator || !isLinux;
    Future.wait([gFFI.serverModel.closeAll(byOperator: byOperator), gFFI.close()]).then((_) {
      if (isMacOS) {
        RdPlatformChannel.instance.terminate();
      } else {
        windowManager.setPreventClose(false);
        windowManager.close();
      }
    });
    super.onWindowClose();
  }

  // CondividOS: finché è ridotta a icona non diventa una striscia
  @override
  void onWindowRestore() => stateGlobal.setMinimized(false);

  void onRemoveId(String id) {
    // CondividOS: se n'è andato qualcuno: prima lo si dice, e a chiudere pensa
    // ServerModel dopo qualche secondo
    if (tabController.state.value.tabs.isEmpty &&
        gFFI.serverModel.ultimo == null) {
      windowManager.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: gFFI.serverModel),
        ChangeNotifierProvider.value(value: gFFI.chatModel),
      ],
      child: Consumer<ServerModel>(
        builder: (context, serverModel, child) {
          final body = Scaffold(
            backgroundColor: Theme.of(context).colorScheme.background,
            body: ConnectionManager(),
          );
          return isLinux
              ? buildVirtualWindowFrame(context, body)
              : workaroundWindowBorder(
                  context,
                  Container(
                    decoration: BoxDecoration(
                        border:
                            Border.all(color: MyTheme.color(context).border!)),
                    child: body,
                  ));
        },
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class ConnectionManager extends StatefulWidget {
  @override
  State<StatefulWidget> createState() => ConnectionManagerState();
}

class ConnectionManagerState extends State<ConnectionManager>
    with WidgetsBindingObserver {
  late final Timer _battito;

  /// Il puntatore è sulla finestra; da quanti secondi nessuno la usa.
  bool _sopra = false;
  int _liberi = 0;

  ConnectionManagerState() {
    gFFI.serverModel.tabController.onSelected = (client_id_str) {
      final client_id = int.tryParse(client_id_str);
      if (client_id != null) {
        final client =
            gFFI.serverModel.clients.firstWhereOrNull((e) => e.id == client_id);
        if (client != null) {
          gFFI.chatModel.changeCurrentKey(MessageKey(client.peerId, client.id));
          if (client.unreadChatMessageCount.value > 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              client.unreadChatMessageCount.value = 0;
              // CondividOS: il registro dei file, e la chat di chi non c'è più,
              // sulla loro scheda si vedono già
              if (!haChat(client) || client.disconnected) return;
              gFFI.chatModel.showChatPage(MessageKey(client.peerId, client.id));
            });
          }
          windowManager.setTitle(getWindowNameWithId(client.peerId));
          gFFI.cmFileModel.updateCurrentClientId(client.id);
        }
      }
    };
    gFFI.chatModel.isConnManager = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (!allowRemoteCMModification()) {
        shouldBeBlocked(_controlPageBlock, null);
        shouldBeBlocked(_sidePageBlock, null);
      }
    }
  }

  @override
  void initState() {
    gFFI.serverModel.updateClientState();
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_puntatore);
    _battito = Timer.periodic(const Duration(seconds: 1), (_) => _unSecondo());
    // i messaggi non coprono i pulsanti in fondo: Scollega si deve sempre vedere
    sottoMessaggi = 96;
    super.initState();
  }

  @override
  void dispose() {
    _battito.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_puntatore);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _puntatore(PointerEvent e) {
    _sopra = e is! PointerRemovedEvent;
    _liberi = 0;
  }

  /// Conta da quanto sono collegati. Se per tre secondi nessuno usa la finestra
  /// e non c'è niente a cui rispondere, la riduce a una striscia.
  void _unSecondo() {
    cmRicorda();
    final model = gFFI.serverModel;
    for (final c in collegati) {
      c.secondi.value++;
    }
    final libera = cmRiposa &&
        cmStretta.isFalse &&
        !_sopra &&
        !model.hideCm &&
        !stateGlobal.isMinimized &&
        !gFFI.chatModel.isShowCMSidePage &&
        !gFFI.dialogManager.aperto &&
        collegati.isNotEmpty &&
        !daRispondere;
    _liberi = libera ? _liberi + 1 : 0;
    // il primo battito arriva quando capita: con quattro sono tre interi
    if (_liberi != 4) return;
    // un menu rimasto aperto coprirebbe la striscia
    Navigator.of(context).popUntil((r) => r is PageRoute);
    cmRiduci(daSola: true);
  }

  @override
  Widget build(BuildContext context) => DesktopTab(
      controller: gFFI.serverModel.tabController,
      onWindowCloseButton: handleWindowCloseButton,
      // CondividOS: di DesktopTab serve solo quello che ascolta dalla finestra
      barra: const SizedBox.shrink(),
      pageViewBuilder: (_) => InEntrata(chiudi: handleWindowCloseButton));

  Future<bool> handleWindowCloseButton() async {
    if (gFFI.serverModel.tabController.length > 1 && !await chiediTutti()) {
      return false;
    }
    // After the dialog, never before it: an external close while it is open must not
    // inherit an intent the user had not expressed yet.
    _cmClosedByOperator = true;
    windowManager.close();
    return true;
  }
}

Widget buildConnectionCard(Client client) =>
    SchedaEntrata(client, key: ValueKey(client.id));

/// Il mouse di chi è collegato è sopra ai comandi, o alla chat.
final RxBool _controlPageBlock = false.obs, _sidePageBlock = false.obs;

/// CondividOS: quello che decide chi è davanti al computer. Non risponde al
/// mouse di chi è collegato e non ci si arriva con la tastiera, che può essere
/// la sua.
Widget comandiCm(Widget child) {
  final comandi = ExcludeFocus(child: child);
  return allowRemoteCMModification()
      ? comandi
      : buildRemoteBlock(
          child: comandi, block: _controlPageBlock, mask: false);
}

/// CondividOS: la chat: qui la tastiera serve. Il velo fa vedere che non risponde.
Widget chatCm(Widget child) => allowRemoteCMModification()
    ? child
    : buildRemoteBlock(child: child, block: _sidePageBlock, mask: true);

void checkClickTime(int id, Function() callback) async {
  if (allowRemoteCMModification()) {
    callback();
    return;
  }
  var clickCallbackTime = DateTime.now().millisecondsSinceEpoch;
  await bind.cmCheckClickTime(connId: id);
  Timer(const Duration(milliseconds: 120), () async {
    var d = clickCallbackTime - await bind.cmGetClickTime();
    if (d > 120) callback();
  });
}

bool allowRemoteCMModification() {
  return option2bool(kOptionAllowRemoteCmModification,
      bind.mainGetLocalOption(key: kOptionAllowRemoteCmModification));
}
