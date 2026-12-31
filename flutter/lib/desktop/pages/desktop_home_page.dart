import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/animated_rotation_widget.dart';
import 'package:flutter_hbb/common/widgets/custom_password.dart';
import 'package:flutter_hbb/common/widgets/piano.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/casa/barra.dart';
import 'package:flutter_hbb/desktop/casa/casa.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart' show passwordFissa;
import 'package:flutter_hbb/desktop/casa/menu.dart';
import 'package:flutter_hbb/desktop/casa/pezzi.dart';
import 'package:flutter_hbb/desktop/casa/primo_avvio.dart';
import 'package:flutter_hbb/desktop/pages/connection_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/utils/http_service.dart' as http;
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;
import '../widgets/button.dart';

class DesktopHomePage extends StatefulWidget {
  const DesktopHomePage({Key? key}) : super(key: key);

  @override
  State<DesktopHomePage> createState() => _DesktopHomePageState();
}

const borderColor = Color(0xFF2F65BA);

/// True se [sito], letto dalla rete, è un numero di versione più alto di [installata].
/// Non usa versionCmp perché passa da Rust, che nei test Dart non c'è.
bool versionePiuAlta(String sito, String installata) {
  String chiave(String v) => v.split('.').map((n) => n.padLeft(5, '0')).join();
  return RegExp(r'^\d+\.\d+\.\d+$').hasMatch(sito) &&
      chiave(sito).compareTo(chiave(installata)) > 0;
}

/// CondividOS: la versione di un'app del Mac; vuota se non si può leggere.
@visibleForTesting
String Function(String app) versioneDi = (app) {
  try {
    final info = File('$app/Contents/Info.plist').readAsStringSync();
    return RegExp(
                r'<key>CFBundleShortVersionString</key>\s*<string>([^<]*)</string>')
            .firstMatch(info)?[1] ??
        '';
  } catch (_) {
    return '';
  }
};

/// CondividOS: la versione sul sito, solo se è più alta di questa. La cerca la
/// finestra principale una volta al giorno; si vede anche nelle Informazioni.
final versioneNuova = ''.obs;

/// "Scarica" del sito nella lingua dell'app, in inglese se il sito non ce l'ha.
void apriScarica() {
  final scelta = bind.mainGetLocalOption(key: kCommConfKeyLang);
  final lingua = (scelta.isEmpty || scelta == defaultOptionLang
          ? localeName
          : scelta)
      .split(RegExp('[-_]'))
      .first;
  const altre = ['de', 'fr', 'es', 'pt', 'nl', 'pl', 'ro', 'cs', 'sv', 'el'];
  launchUrl(Uri.parse(lingua == 'it'
      ? 'https://condividos.com/#scarica'
      : 'https://condividos.com/${altre.contains(lingua) ? lingua : 'en'}/#download'));
}

class _DesktopHomePageState extends State<DesktopHomePage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  final _leftPaneScrollController = ScrollController();

  @override
  bool get wantKeepAlive => true;
  var systemError = '';
  StreamSubscription? _uniLinksSubscription;
  var svcStopped = false.obs;
  var watchIsCanScreenRecording = false;
  var watchIsProcessTrust = false;
  var watchIsCanRecordAudio = false;
  // CondividOS: Accessibilità e Monitoraggio input contano solo per i processi
  // avviati dopo il permesso, e macOS (a differenza della Registrazione
  // schermo) non chiede di riavviare: lo chiediamo noi. Il Monitoraggio input
  // l'app lo vede solo dopo il riavvio (sui macOS recenti è lo stesso
  // interruttore dell'Accessibilità), quindi da qui la scheda Riavvia prende il
  // suo posto.
  var restartForPermissions = false;
  Timer? _updateTimer;
  bool isCardClosed = false;
  // CondividOS: a parte, o chiuderne uno nasconderebbe anche l'altro
  bool _waylandChiuso = false;
  Timer? _versioneTimer;

  final RxBool _editHover = false.obs;
  final RxBool _block = false.obs;

  final GlobalKey _childKey = GlobalKey();

  late final _nuova = finestraNuova;
  late final _passwordPreimpostata = buildPresetPasswordWarning();

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_nuova) {
      return _buildBlock(
          child: Column(children: [
        _passwordPreimpostata,
        Expanded(child: Obx(() {
          if (primoAvvio.value) {
            return PrimoAvvio(
                riavvia: restartForPermissions,
                avvio: !svcStopped.value && bind.mainIsInstalled(),
                chiedi: _chiedi,
                riapri: restartMacApp);
          }
          final avviso = buildHelpCards(versioneNuova.value);
          return Casa(
              spento: svcStopped.value,
              permessi: isMacOS &&
                      (!bind.mainIsCanScreenRecording(prompt: false) ||
                          !bind.mainIsProcessTrusted(prompt: false))
                  ? _apriPermessiMac
                  : null,
              avviso: avviso is Striscia ? avviso : null,
              invita: _copyIdAndPassword);
        })),
      ]));
    }
    final isIncomingOnly = bind.isIncomingOnly();
    return _buildBlock(
        child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildLeftPane(context),
        if (!isIncomingOnly) const VerticalDivider(width: 1),
        if (!isIncomingOnly) Expanded(child: buildRightPane(context)),
      ],
    ));
  }

  Widget _buildBlock({required Widget child}) {
    return buildRemoteBlock(
        block: _block, mask: true, use: canBeBlocked, child: child);
  }

  Widget buildLeftPane(BuildContext context) {
    final isIncomingOnly = bind.isIncomingOnly();
    final isOutgoingOnly = bind.isOutgoingOnly();
    final children = <Widget>[
      if (!isOutgoingOnly) buildPresetPasswordWarning(),
      Align(
        alignment: Alignment.center,
        child: loadLogo(),
      ),
      buildTip(context),
      if (!isOutgoingOnly) buildIDCard(context),
      if (!bind.isDisableAccount()) buildPianoCard(context),
      FutureBuilder<Widget>(
        future: Future.value(
            Obx(() => buildHelpCards(versioneNuova.value))),
        builder: (_, data) {
          if (data.hasData) {
            if (isIncomingOnly) {
              if (isInHomePage()) {
                Future.delayed(Duration(milliseconds: 300), () {
                  _updateWindowSize();
                });
              }
            }
            return data.data!;
          } else {
            return const Offstage();
          }
        },
      ),
    ];
    if (isIncomingOnly) {
      children.addAll([
        Divider(),
        OnlineStatusWidget(
          onSvcStatusChanged: () {
            if (isInHomePage()) {
              Future.delayed(Duration(milliseconds: 300), () {
                _updateWindowSize();
              });
            }
          },
        ).marginOnly(bottom: 6, right: 6)
      ]);
    }
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Container(
        width: isIncomingOnly ? 280.0 : 240.0,
        color: Theme.of(context).colorScheme.background,
        child: Stack(
          children: [
            Column(
              children: [
                // Flexible: con le schede in più (piano, permessi) la colonna
                // può superare la finestra, e così scorre invece di sforare
                Flexible(
                  child: SingleChildScrollView(
                    controller: _leftPaneScrollController,
                    child: Column(
                      key: _childKey,
                      children: children,
                    ),
                  ),
                ),
              ],
            ),
            if (isOutgoingOnly)
              Positioned(
                bottom: 6,
                left: 12,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    child: Obx(
                      () => Icon(
                        Icons.settings,
                        color: _editHover.value
                            ? textColor
                            : Colors.grey.withOpacity(0.5),
                        size: 22,
                      ),
                    ),
                    onTap: () => {
                      if (DesktopSettingPage.tabKeys.isNotEmpty)
                        {
                          DesktopSettingPage.switch2page(
                              DesktopSettingPage.tabKeys[0])
                        }
                    },
                    onHover: (value) => _editHover.value = value,
                  ),
                ),
              )
          ],
        ),
      ),
    );
  }

  buildRightPane(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? null : Theme.of(context).scaffoldBackgroundColor,
        gradient: isDark
            // come #gl sul sito: verde all'11% che sfuma entro il 62%
            ? RadialGradient(
                center: Alignment(0.6, -0.7),
                radius: 0.9,
                colors: [
                  Color.alphaBlend(MyTheme.verde.withOpacity(0.11),
                      Theme.of(context).scaffoldBackgroundColor),
                  Theme.of(context).scaffoldBackgroundColor,
                ],
                stops: [0, 0.62],
              )
            : null,
      ),
      child: ConnectionPage(),
    );
  }

  // Come la scheda "Il tuo ID / Password temporanea" del sito
  Widget buildIDCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      padding: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: isDark ? MyTheme.cardScura : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor),
        boxShadow: [
          BoxShadow(
              color: MyTheme.verde.withOpacity(isDark ? 0.07 : 0.05),
              blurRadius: 32,
              offset: Offset(0, 10)),
        ],
      ),
      child: Column(children: [
        Obx(() => _buildCardStatus(context)),
        buildIDBoard(context),
        Divider(height: 1, indent: 16, endIndent: 16),
        buildPasswordBoard(context),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _copyIdAndPassword,
            style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600)),
            icon: const Icon(Icons.copy_rounded, size: 16),
            // una riga sola anche nel pannello stretto da 240 px
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(translate('Copy ID and password'), maxLines: 1)),
          ),
        ).marginOnly(left: 14, right: 14, bottom: 14),
      ]),
    );
  }

  // Piano e minuti di chi controlla da qui. "Passa a Pro" solo sul desktop:
  // sui telefoni niente inviti a pagare (App Store 3.1.3)
  Widget buildPianoCard(BuildContext context) => Obx(() {
        final u = gFFI.userModel;
        if (!u.isLogin || u.piano.value.isEmpty) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? MyTheme.cardScura
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u.accountLabelWithHandle,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            pianoAccount(context),
            if (u.piano.value == 'free')
              OutlinedButton(
                onPressed: () =>
                    launchUrl(Uri.parse('https://condividos.com/area.html')),
                child: Text(translate('Upgrade to Pro')),
              ).marginOnly(top: 12),
          ]),
        );
      });

  // Chi riceve assistenza vede subito se è pronto (prima era in basso a destra)
  Widget _buildCardStatus(BuildContext context) {
    final status = stateGlobal.svcStatus.value;
    // Mac senza Registrazione schermo o Accessibilità: non è davvero pronto
    final permessi = isMacOS &&
        !svcStopped.value &&
        !bind.isOutgoingOnly() &&
        (!bind.mainIsCanScreenRecording(prompt: false) ||
            !bind.mainIsProcessTrusted(prompt: false));
    final ready = !svcStopped.value && status == SvcStatus.ready && !permessi;
    final color = svcStopped.value || permessi || status == SvcStatus.connecting
        ? kColorWarn
        : ready
            ? MyTheme.verde
            : const Color.fromARGB(255, 224, 79, 95);
    final text = svcStopped.value
        ? translate("Service is not running")
        : permessi
            ? translate('mac-permission-status-tip')
            : status == SvcStatus.connecting
                ? translate("connecting_status")
                : status == SvcStatus.notReady
                    ? translate("not_ready_status")
                    : translate('Ready to receive support');
    return Row(children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          boxShadow: ready ? [BoxShadow(color: color, blurRadius: 8)] : null,
        ),
      ).marginOnly(right: 8),
      Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text,
            style: TextStyle(fontSize: 12.5, color: ready ? color : null)),
        if (permessi)
          InkWell(
            onTap: _apriPermessiMac,
            child: Text(translate('Open System Setting'),
                style: const TextStyle(
                    fontSize: 12.5, decoration: TextDecoration.underline)),
          ).marginOnly(top: 2),
      ])),
      if (svcStopped.value)
        InkWell(
          onTap: () => start_service(true),
          child: Text(translate("Start service"),
              style: const TextStyle(
                  fontSize: 12.5, decoration: TextDecoration.underline)),
        ).marginOnly(left: 8),
    ]).marginOnly(left: 16, right: 16, top: 8, bottom: 2);
  }

  static bool _hasOneTimePassword(ServerModel model) =>
      model.approveMode != 'click' &&
      model.verificationMethod != kUsePermanentPassword;

  // Trattino o "Generazione ...": il servizio non ha ancora dato la password
  static bool _passwordMissing(String text) =>
      text.isEmpty || text == '-' || text == translate("Generating ...");

  // Pronto da incollare in WhatsApp o in una mail. Il link apre condividos.com/c/,
  // che passa ID e password all'app (condividos://): chi assiste non scrive niente.
  // ID e password stanno dopo il #, quindi non arrivano al server del sito.
  void _copyIdAndPassword() {
    final model = gFFI.serverModel;
    final id = model.serverId.text.replaceAll(' ', '');
    final pw = model.serverPasswd.text;
    var text = '${bind.mainGetAppNameSync()} · ID ${model.serverId.text}';
    // con la barra finale: /c rimanda a http://…/c/ e poi a https, due passaggi in più
    var link = 'https://condividos.com/c/#id=${Uri.encodeComponent(id)}';
    if (_hasOneTimePassword(model) && !_passwordMissing(pw)) {
      text += ' · ${translate("Password")} $pw';
      link += '&pw=${Uri.encodeComponent(pw)}';
    }
    text += '\n$link';
    Clipboard.setData(ClipboardData(text: text));
    dici(translate('Invite copied: paste it in a message'));
  }

  static TextStyle _cardLabel(BuildContext context) => TextStyle(
      fontSize: 10.5,
      letterSpacing: 1.4,
      fontWeight: FontWeight.w500,
      color: Theme.of(context).textTheme.titleLarge?.color?.withOpacity(0.5));

  buildIDBoard(BuildContext context) {
    final model = gFFI.serverModel;
    return Container(
      margin: const EdgeInsets.only(left: 16, right: 8),
      height: 62,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 25,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          translate("ID").toUpperCase(),
                          style: _cardLabel(context),
                        ).marginOnly(top: 8),
                        buildPopupMenu(context)
                      ],
                    ),
                  ),
                  Flexible(
                    child: GestureDetector(
                      onDoubleTap: () {
                        Clipboard.setData(
                            ClipboardData(text: model.serverId.text));
                        showToast(translate("Copied"));
                      },
                      child: TextFormField(
                        controller: model.serverId,
                        readOnly: true,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.only(top: 10, bottom: 10),
                        ),
                        style: MyTheme.mono.copyWith(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                        ),
                      ).workaroundFreezeLinuxMint(),
                    ),
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildPopupMenu(BuildContext context) {
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    RxBool hover = false.obs;
    return InkWell(
      onTap: DesktopTabPage.onAddSetting,
      child: Tooltip(
        message: translate('Settings'),
        child: Obx(
          () => CircleAvatar(
            radius: 15,
            backgroundColor:
                hover.value ? Theme.of(context).hoverColor : Colors.transparent,
            child: Icon(
              Icons.more_vert_outlined,
              size: 20,
              color: hover.value ? textColor : textColor?.withOpacity(0.5),
            ),
          ),
        ),
      ),
      onHover: (value) => hover.value = value,
    );
  }

  buildPasswordBoard(BuildContext context) {
    return ChangeNotifierProvider.value(
        value: gFFI.serverModel,
        child: Consumer<ServerModel>(
          builder: (context, model, child) {
            return buildPasswordBoard2(context, model);
          },
        ));
  }

  buildPasswordBoard2(BuildContext context, ServerModel model) {
    RxBool refreshHover = false.obs;
    RxBool editHover = false.obs;
    final textColor = Theme.of(context).textTheme.titleLarge?.color;
    final showOneTime = _hasOneTimePassword(model);
    final preparing = showOneTime && _passwordMissing(model.serverPasswd.text);
    return Container(
      margin: EdgeInsets.only(left: 16.0, right: 8, top: 12, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AutoSizeText(
                    translate("One-time Password").toUpperCase(),
                    style: _cardLabel(context),
                    maxLines: 1,
                  ),
                  Row(
                    children: [
                      if (preparing)
                        Expanded(
                          child: Obx(() => Row(children: [
                                if (!svcStopped.value)
                                  const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 1.5),
                                  ).marginOnly(right: 8),
                                Text(translate('Preparing…'),
                                    style: TextStyle(
                                        fontSize: 14, color: textColor)),
                              ]).marginOnly(top: 14, bottom: 10)),
                        )
                      else
                        Expanded(
                          child: GestureDetector(
                            onDoubleTap: () {
                              if (showOneTime) {
                                Clipboard.setData(ClipboardData(
                                    text: model.serverPasswd.text));
                                showToast(translate("Copied"));
                              }
                            },
                            child: TextFormField(
                              controller: model.serverPasswd,
                              readOnly: true,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                filled: false,
                                contentPadding:
                                    EdgeInsets.only(top: 14, bottom: 10),
                              ),
                              style: MyTheme.mono.copyWith(
                                  fontSize: 16, fontWeight: FontWeight.w600),
                            ).workaroundFreezeLinuxMint(),
                          ),
                        ),
                      if (showOneTime)
                        AnimatedRotationWidget(
                          onPressed: () => bind.mainUpdateTemporaryPassword(),
                          child: Tooltip(
                            message: translate('Refresh Password'),
                            child: Obx(() => RotatedBox(
                                quarterTurns: 2,
                                child: Icon(
                                  Icons.refresh,
                                  color: refreshHover.value
                                      ? textColor
                                      : textColor?.withOpacity(0.35),
                                  size: 22,
                                ))),
                          ),
                          onHover: (value) => refreshHover.value = value,
                        ).marginOnly(right: 8, top: 4),
                      if (!bind.isDisableSettings())
                        InkWell(
                          child: Tooltip(
                            message: translate('Change Password'),
                            child: Obx(
                              () => Icon(
                                Icons.edit,
                                color: editHover.value
                                    ? textColor
                                    : textColor?.withOpacity(0.35),
                                size: 22,
                              ).marginOnly(right: 8, top: 4),
                            ),
                          ),
                          onTap: () => DesktopSettingPage.switch2page(
                              SettingsTabKey.safety),
                          onHover: (value) => editHover.value = value,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  buildTip(BuildContext context) {
    final isOutgoingOnly = bind.isOutgoingOnly();
    return Padding(
      padding:
          const EdgeInsets.only(left: 20.0, right: 16, top: 16.0, bottom: 5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              if (!isOutgoingOnly)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    translate("Your Desktop"),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
            ],
          ),
          SizedBox(
            height: 10.0,
          ),
          if (!isOutgoingOnly)
            Text(
              translate("desk_tip"),
              overflow: TextOverflow.clip,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (isOutgoingOnly)
            Text(
              translate("outgoing_only_desk_tip"),
              overflow: TextOverflow.clip,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  /// CondividOS: sul Mac, se questa è più nuova di quella in Applicazioni.
  late final _piuNuova = versionePiuAlta(
      versioneDi(File(Platform.resolvedExecutable).parent.parent.parent.path),
      versioneDi('/Applications/${bind.mainGetAppNameSync()}.app'));

  Widget buildHelpCards(String versioneNuova) {
    if (isWindows &&
        !bind.isDisableInstallation() &&
        bind.mainIsInstalled() &&
        !bind.isOutgoingOnly() &&
        !mainGetBoolOptionSync(kOptionStopService) &&
        !bind.mainIsInstalledDaemon(prompt: false)) {
      return buildInstallCard("", "install_daemon_tip", "Install", () async {
        await rustDeskWinManager.closeAllSubWindows();
        await start_service(true);
      });
    }
    if (versioneNuova.isNotEmpty && !isCardClosed) {
      return buildInstallCard(
          "Status",
          "${translate("new-version-of-{${bind.mainGetAppNameSync()}}-tip")} ($versioneNuova).",
          "Download",
          apriScarica,
          closeButton: true);
    }
    if (systemError.isNotEmpty) {
      return buildInstallCard("", systemError, "", () {});
    }

    if (isWindows && !bind.isDisableInstallation()) {
      if (!bind.mainIsInstalled()) {
        return buildInstallCard(
            "", bind.isOutgoingOnly() ? "" : "install_tip", "Install",
            () async {
          await rustDeskWinManager.closeAllSubWindows();
          bind.mainGotoInstall();
        });
      } else if (bind.mainIsInstalledLowerVersion()) {
        return buildInstallCard(
            "Status", "Your installation is lower version.", "Click to upgrade",
            () async {
          await rustDeskWinManager.closeAllSubWindows();
          bind.mainUpdateMe();
        });
      }
    } else if (isMacOS) {
      final isOutgoingOnly = bind.isOutgoingOnly();
      // Aperta dal .dmg con il servizio già installato: trascinarla in Applicazioni fallisce
      // ("in uso"), quindi aggiorna lei la copia installata.
      if (!bind.mainIsInstalled() &&
          bind.mainIsInstalledDaemon(prompt: false) &&
          _piuNuova) {
        return buildInstallCard("Status", "Your installation is lower version.",
            "Click to upgrade", _aggiorna);
      }
      if (!(isOutgoingOnly || bind.mainIsCanScreenRecording(prompt: false))) {
        return buildInstallCard(
            "Permissions", "config_screen", "Configure", _apriPermessiMac);
      } else if (!isOutgoingOnly && !bind.mainIsProcessTrusted(prompt: false)) {
        return buildInstallCard(
            "Permissions", "config_acc", "Configure", _apriPermessiMac);
      } else if (!restartForPermissions &&
          !bind.mainIsCanInputMonitoring(prompt: false)) {
        return buildInstallCard("Permissions", "config_input", "Configure",
            () => _chiedi(Passo.tastiera));
      } else if (restartForPermissions) {
        return buildInstallCard(
            "Permissions", "config_restart", "Restart", restartMacApp);
      } else if (!isOutgoingOnly &&
          !svcStopped.value &&
          bind.mainIsInstalled() &&
          !bind.mainIsInstalledDaemon(prompt: false)) {
        return buildInstallCard("", "install_daemon_tip", "Install",
            () => _chiedi(Passo.avvio));
      }
      //// Disable microphone configuration for macOS. We will request the permission when needed.
      // else if ((await osxCanRecordAudio() !=
      //     PermissionAuthorizeType.authorized)) {
      //   return buildInstallCard("Permissions", "config_microphone", "Configure",
      //       () async {
      //     osxRequestAudio();
      //     watchIsCanRecordAudio = true;
      //   });
      // }
    } else if (isLinux) {
      if (bind.isOutgoingOnly()) {
        return Container();
      }
      final LinuxCards = <Widget>[];
      final drmSupported = bind.mainIsInstalled() &&
          bind.mainGetCommonSync(key: 'is-drm-capture-supported') == 'true';
      if (drmSupported && mainGetBoolOptionSync(kOptionAllowDrmCapture)) {
        // DRM capture reaches the session and the login screen: no warning.
      } else if (drmSupported &&
          !isOptionFixed(kOptionAllowDrmCapture) &&
          !bind.isDisableSettings()) {
        final currentIsWayland = bind.mainCurrentIsWayland();
        if (currentIsWayland || bind.mainIsLoginWayland()) {
          LinuxCards.add(buildInstallCard(
              "Warning",
              currentIsWayland ? "wayland-drm-tip" : "login-wayland-drm-tip",
              "Enable", () async {
            await mainSetBoolOption(kOptionAllowDrmCapture, true);
            setState(() {});
          },
              marginTop: LinuxCards.isEmpty ? 20.0 : 5.0));
        }
      } else if (bind.mainCurrentIsWayland()) {
        LinuxCards.add(buildInstallCard(
            "Warning", "wayland_experiment_tip", "", () async {},
            marginTop: LinuxCards.isEmpty ? 20.0 : 5.0));
      } else if (bind.mainIsLoginWayland()) {
        LinuxCards.add(buildInstallCard("Warning",
            "Login screen using Wayland is not supported", "", () async {},
            marginTop: LinuxCards.isEmpty ? 20.0 : 5.0));
      }
      if (LinuxCards.isNotEmpty) {
        return LinuxCards.first; // ce n'è sempre una sola
      }
    }
    if (bind.isIncomingOnly()) {
      final quitButtonText =
          bind.mainGetBuildinOption(key: kOptionQuitButtonText).trim();
      return Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton(
          onPressed: () {
            SystemNavigator.pop(); // Close the application
            // https://github.com/flutter/flutter/issues/66631
            if (isWindows) {
              exit(0);
            }
          },
          child: Text(quitButtonText.isEmpty ? translate('Quit') : quitButtonText),
        ),
      ).marginAll(14);
    }
    return Container();
  }

  // Accanto a ogni file del sito c'è la sua versione (server/sito/aggiorna-download.py
  // nel progetto CondividOS). La richiesta non porta dati; se il sito non risponde
  // non si vede niente e si riprova il giorno dopo.
  Future<void> _cercaVersioneNuova() async {
    final file = isWindows
        ? 'CondividOS-setup.exe'
        : isLinux
            ? 'condividos_amd64.deb'
            : Platform.version.contains('arm64')
                ? 'CondividOS-AppleSilicon.dmg'
                : 'CondividOS-Intel.dmg';
    try {
      final r = await http
          .get(Uri.parse('https://condividos.com/download/$file.txt'));
      final sito = r.statusCode == 200 ? r.body.trim() : '';
      versioneNuova.value =
          versionePiuAlta(sito, await bind.mainGetVersion()) ? sito : '';
    } catch (e) {
      debugPrint('Versione sul sito: $e');
    }
  }

  // Chiede il primo permesso che manca per ricevere assistenza.
  void _apriPermessiMac() =>
      _chiedi(bind.mainIsCanScreenRecording(prompt: false)
          ? Passo.accessibilita
          : Passo.schermo);

  // Apre anche la sua voce nelle Impostazioni: macOS mostra la richiesta una
  // volta sola per app, poi senza il pannello i clic non farebbero niente.
  void _chiedi(Passo p) {
    void pannello(String voce) => launchUrl(Uri.parse(
        'x-apple.systempreferences:com.apple.preference.security?Privacy_$voce'));
    switch (p) {
      case Passo.schermo:
        bind.mainIsCanScreenRecording(prompt: true);
        watchIsCanScreenRecording = true;
        pannello('ScreenCapture');
      case Passo.accessibilita:
        bind.mainIsProcessTrusted(prompt: true);
        watchIsProcessTrust = true;
        pannello('Accessibility');
      case Passo.tastiera:
        bind.mainIsCanInputMonitoring(prompt: true); // il pannello lo apre lui
        setState(() => restartForPermissions = true);
      case Passo.avvio:
        bind.mainIsInstalledDaemon(prompt: true);
    }
  }

  // Riavvia la finestra e il --server, che è il processo che controlla il Mac:
  // launchd lo fa ripartire da solo (KeepAlive), poi `open` riapre la finestra.
  void restartMacApp() async {
    final exe = Platform.resolvedExecutable;
    final app = File(exe).parent.parent.parent.path;
    await Process.start(
        '/bin/sh',
        [
          '-c',
          r'sleep 1; /usr/bin/pkill -f "$0 --server"; sleep 2; /usr/bin/open "$1"',
          exe,
          app
        ],
        mode: ProcessStartMode.detached);
    // non exit: smonterebbe gli oggetti del C++ mentre Flutter sta ancora disegnando, e il programma cadrebbe
    Process.killPid(pid, ProcessSignal.sigkill);
  }

  Widget buildInstallCard(String title, String content, String btnText,
      GestureTapCallback onPressed,
      {double marginTop = 20.0,
      String? help,
      String? link,
      bool? closeButton,
      String? closeOption}) {
    if (bind.mainGetBuildinOption(key: kOptionHideHelpCards) == 'Y' &&
        content != 'install_daemon_tip') {
      return const SizedBox();
    }
    void closeCard() async {
      if (closeOption != null) {
        await bind.mainSetLocalOption(key: closeOption, value: 'N');
        if (bind.mainGetLocalOption(key: closeOption) == 'N') {
          setState(() {
            isCardClosed = true;
          });
        }
      } else {
        setState(() {
          isCardClosed = true;
        });
      }
    }

    if (_nuova) {
      return _striscia(content, btnText, onPressed,
          chiudi: closeCard);
    }

    return Stack(
      children: [
        Container(
          margin: EdgeInsets.fromLTRB(
              14, marginTop, 14, bind.isIncomingOnly() ? marginTop : 0),
          child: Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  // CondividOS: verdi del sito al posto del rosa di RustDesk
                  Color(0xFF0B5D34),
                  MyTheme.accent,
                ],
              )),
              padding: EdgeInsets.all(20),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: (title.isNotEmpty
                          ? <Widget>[
                              Center(
                                  child: Text(
                                translate(title),
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15),
                              ).marginOnly(bottom: 6)),
                            ]
                          : <Widget>[]) +
                      <Widget>[
                        if (content.isNotEmpty)
                          Text(
                            translate(content),
                            style: TextStyle(
                                height: 1.5,
                                color: Colors.white,
                                fontWeight: FontWeight.normal,
                                fontSize: 13),
                          ).marginOnly(bottom: 20)
                      ] +
                      (btnText.isNotEmpty
                          ? <Widget>[
                              Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    FixedWidthButton(
                                      width: 150,
                                      padding: 8,
                                      isOutline: true,
                                      text: translate(btnText),
                                      textColor: Colors.white,
                                      borderColor: Colors.white,
                                      textSize: 20,
                                      radius: 10,
                                      onTap: onPressed,
                                    )
                                  ])
                            ]
                          : <Widget>[]) +
                      (help != null
                          ? <Widget>[
                              Center(
                                  child: InkWell(
                                      onTap: () async =>
                                          await launchUrl(Uri.parse(link!)),
                                      child: Text(
                                        translate(help),
                                        style: TextStyle(
                                            decoration:
                                                TextDecoration.underline,
                                            color: Colors.white,
                                            fontSize: 12),
                                      )).marginOnly(top: 6)),
                            ]
                          : <Widget>[]))),
        ),
        if (closeButton != null && closeButton == true)
          Positioned(
            top: 18,
            right: 14,
            child: IconButton(
              icon: Icon(
                Icons.close,
                color: Colors.white,
                size: 20,
              ),
              onPressed: closeCard,
            ),
          ),
      ],
    );
  }

  // CondividOS: gli stessi avvisi nella finestra nuova, in una striscia: cosa
  // succede, perché conta, cosa si può fare.
  /// Finché non ha finito tiene ferma la finestra: prima si mostra che lavora.
  /// Se torna, non è riuscito.
  bool _aggiorno = false;
  Future<void> _aggiorna() async {
    setState(() => _aggiorno = true);
    await Future.delayed(const Duration(milliseconds: 200));
    bind.mainUpdateMe();
    if (mounted) setState(() => _aggiorno = false);
  }

  Widget _striscia(String content, String btnText, VoidCallback onPressed,
      {required VoidCallback chiudi}) {
    Striscia fai(String icona, String testo, String sotto, String pulsante,
            {bool ambra = false, VoidCallback? chiudi}) =>
        Striscia(
            icona: icona,
            testo: translate(testo),
            sotto: sotto.isEmpty ? '' : translate(sotto),
            pulsante: pulsante.isEmpty ? '' : translate(pulsante),
            vai: _aggiorno ? null : onPressed,
            ambra: ambra,
            chiudi: chiudi);
    if (btnText == 'Download') {
      return fai('su', 'Version {${versioneNuova.value}} is out.',
          'You download it from the website.', btnText,
          chiudi: chiudi);
    }
    switch (content) {
      case 'install_daemon_tip':
        return fai('spegni', 'After a restart this computer cannot be reached.',
            'RustDesk does not start by itself yet.', 'Turn on');
      case 'install_tip':
        return fai(
            'scende',
            'RustDesk is not installed yet.',
            'Install it, so whoever helps you does not stop when Windows asks for a confirmation.',
            'Install');
      case 'Your installation is lower version.':
        return fai('su', 'This version is newer than the installed one.', '',
            _aggiorno ? 'In progress' : 'Update');
      case 'config_screen':
        return fai('avviso', 'This Mac cannot receive help yet.',
            'It needs the Screen Recording permission.', 'Turn it on',
            ambra: true);
      case 'config_acc':
        return fai('avviso', 'This Mac cannot receive help yet.',
            'It needs the ${Passo.accessibilita.nome} permission.', 'Turn it on',
            ambra: true);
      case 'config_input':
        return fai('avviso', 'To type on other computers one permission is missing.',
            'It is called Input Monitoring.', 'Turn it on');
      case 'config_restart':
        return fai(
            'giro', 'Restart RustDesk to use the new permissions.', '', 'Restart');
      case 'wayland-drm-tip':
      case 'login-wayland-drm-tip':
        return fai('avviso', 'Get help from the login screen too.',
            'Turn on full screen capture.', 'Turn on');
      case 'wayland_experiment_tip':
        return _waylandChiuso
            ? const SizedBox()
            : fai('avviso', 'With Wayland the connection can be unstable.',
                'If you can, log in with X11.', '',
                ambra: true,
                chiudi: () => setState(() => _waylandChiuso = true));
      case 'Login screen using Wayland is not supported':
        return fai('avviso', 'You cannot get help from the login screen.',
            'It uses Wayland, which RustDesk cannot show there.', '',
            ambra: true);
      case '':
        return const SizedBox();
    }
    // un errore del servizio: il testo arriva da Rust
    return fai('avviso', content, '', '', ambra: true);
  }

  @override
  void initState() {
    super.initState();
    _updateTimer = periodic_immediate(const Duration(seconds: 1), () async {
      await gFFI.serverModel.fetchID();
      final error = await bind.mainGetError();
      if (systemError != error) {
        systemError = error;
        setState(() {});
      }
      final v = await mainGetBoolOption(kOptionStopService);
      if (v != svcStopped.value) {
        svcStopped.value = v;
        setState(() {});
      }
      if (watchIsCanScreenRecording) {
        if (bind.mainIsCanScreenRecording(prompt: false)) {
          watchIsCanScreenRecording = false;
          setState(() {});
        }
      }
      if (watchIsProcessTrust) {
        if (bind.mainIsProcessTrusted(prompt: false)) {
          watchIsProcessTrust = false;
          restartForPermissions = true;
          setState(() {});
        }
      }
      if (watchIsCanRecordAudio) {
        if (isMacOS) {
          Future.microtask(() async {
            if ((await osxCanRecordAudio() ==
                PermissionAuthorizeType.authorized)) {
              watchIsCanRecordAudio = false;
              setState(() {});
            }
          });
        } else {
          watchIsCanRecordAudio = false;
          setState(() {});
        }
      }
    });
    _versioneTimer =
        periodic_immediate(const Duration(days: 1), _cercaVersioneNuova);
    Get.put<RxBool>(svcStopped, tag: 'stop-service');
    rustDeskWinManager.registerActiveWindowListener(onActiveWindowChanged);

    screenToMap(window_size.Screen screen) => {
          'frame': {
            'l': screen.frame.left,
            't': screen.frame.top,
            'r': screen.frame.right,
            'b': screen.frame.bottom,
          },
          'visibleFrame': {
            'l': screen.visibleFrame.left,
            't': screen.visibleFrame.top,
            'r': screen.visibleFrame.right,
            'b': screen.visibleFrame.bottom,
          },
          'scaleFactor': screen.scaleFactor,
        };

    bool isChattyMethod(String methodName) {
      switch (methodName) {
        case kWindowBumpMouse: return true;
      }

      return false;
    }

    rustDeskWinManager.setMethodHandler((call, fromWindowId) async {
      if (!isChattyMethod(call.method)) {
        debugPrint(
          "[Main] call ${call.method} with args ${call.arguments} from window $fromWindowId");
      }
      if (call.method == kWindowMainWindowOnTop) {
        windowOnTop(null);
      } else if (call.method == kWindowRefreshCurrentUser) {
        gFFI.userModel.refreshCurrentUser();
      } else if (call.method == kWindowGetScreenList) {
        return jsonEncode(
            (await window_size.getScreenList()).map(screenToMap).toList());
      } else if (call.method == kWindowActionRebuild) {
        reloadCurrentWindow();
      } else if (call.method == kWindowEventShow) {
        await rustDeskWinManager.registerActiveWindow(call.arguments["id"]);
      } else if (call.method == kWindowEventHide) {
        await rustDeskWinManager.unregisterActiveWindow(call.arguments['id']);
        gFFI.userModel.aggiornaConto(); // finestra di sessione chiusa: minuti nuovi
      } else if (call.method == kWindowConnect) {
        await connectMainDesktop(
          call.arguments['id'],
          isFileTransfer: call.arguments['isFileTransfer'],
          isViewCamera: call.arguments['isViewCamera'],
          isTerminal: call.arguments['isTerminal'],
          isTcpTunneling: call.arguments['isTcpTunneling'],
          isRDP: call.arguments['isRDP'],
          password: call.arguments['password'],
          forceRelay: call.arguments['forceRelay'],
          connToken: call.arguments['connToken'],
          loginMethod: call.arguments['loginMethod'] ?? '',
        );
      } else if (call.method == kWindowBumpMouse) {
        return RdPlatformChannel.instance.bumpMouse(
          dx: call.arguments['dx'],
          dy: call.arguments['dy']);
      } else if (call.method == kWindowEventMoveTabToNewWindow) {
        final args = call.arguments.split(',');
        int? windowId;
        try {
          windowId = int.parse(args[0]);
        } catch (e) {
          debugPrint("Failed to parse window id '${call.arguments}': $e");
        }
        WindowType? windowType;
        try {
          windowType = WindowType.values.byName(args[3]);
        } catch (e) {
          debugPrint("Failed to parse window type '${call.arguments}': $e");
        }
        if (windowId != null && windowType != null) {
          await rustDeskWinManager.moveTabToNewWindow(
              windowId, args[1], args[2], windowType);
        }
      } else if (call.method == kWindowEventOpenMonitorSession) {
        final args = jsonDecode(call.arguments);
        final windowId = args['window_id'] as int;
        final peerId = args['peer_id'] as String;
        final display = args['display'] as int;
        final displayCount = args['display_count'] as int;
        final windowType = args['window_type'] as int;
        final screenRect = parseParamScreenRect(args);
        await rustDeskWinManager.openMonitorSession(
            windowId, peerId, display, displayCount, screenRect, windowType);
      } else if (call.method == kWindowEventRemoteWindowCoords) {
        final windowId = int.tryParse(call.arguments);
        if (windowId != null) {
          return jsonEncode(
              await rustDeskWinManager.getOtherRemoteWindowCoords(windowId));
        }
      }
    });
    _uniLinksSubscription = listenUniLinks();

    if (bind.isIncomingOnly()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _updateWindowSize();
      });
    }
    WidgetsBinding.instance.addObserver(this);
  }

  _updateWindowSize() {
    RenderObject? renderObject = _childKey.currentContext?.findRenderObject();
    if (renderObject == null) {
      return;
    }
    if (renderObject is RenderBox) {
      final size = renderObject.size;
      if (size != imcomingOnlyHomeSize) {
        imcomingOnlyHomeSize = size;
        windowManager.setSize(getIncomingOnlyHomeSize());
      }
    }
  }

  @override
  void dispose() {
    _uniLinksSubscription?.cancel();
    Get.delete<RxBool>(tag: 'stop-service');
    _updateTimer?.cancel();
    _versioneTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      shouldBeBlocked(_block, canBeBlocked);
      // un permesso può essere stato dato (o tolto) dalle Impostazioni di Sistema
      if (isMacOS && _nuova) setState(() {});
    }
  }
}

void setPasswordDialog({VoidCallback? notEmptyCallback}) async {
  final p0 = TextEditingController(text: "");
  final p1 = TextEditingController(text: "");
  var errMsg0 = "";
  var errMsg1 = "";
  final localPasswordSet =
      (await bind.mainGetCommon(key: "local-permanent-password-set")) == "true";
  final permanentPasswordSet =
      (await bind.mainGetCommon(key: "permanent-password-set")) == "true";
  final presetPassword = permanentPasswordSet && !localPasswordSet;
  if (isDesktop) {
    passwordFissa(
        prima: (propria: localPasswordSet, preimpostata: presetPassword),
        poi: notEmptyCallback);
    return;
  }
  var canSubmit = false;
  final RxString rxPass = "".obs;
  final rules = [
    DigitValidationRule(),
    UppercaseValidationRule(),
    LowercaseValidationRule(),
    // SpecialCharacterValidationRule(),
    MinCharactersValidationRule(8),
  ];
  final maxLength = bind.mainMaxEncryptLen();
  final statusTip = localPasswordSet
      ? translate('password-hidden-tip')
      : (presetPassword ? translate('preset-password-in-use-tip') : '');
  final showStatusTipOnMobile =
      statusTip.isNotEmpty && !isDesktop && !isWebDesktop;

  gFFI.dialogManager.show((setState, close, context) {
    updateCanSubmit() {
      canSubmit = p0.text.trim().isNotEmpty || p1.text.trim().isNotEmpty;
    }

    submit() async {
      if (!canSubmit) {
        return;
      }
      setState(() {
        errMsg0 = "";
        errMsg1 = "";
      });
      final pass = p0.text.trim();
      if (pass.isNotEmpty) {
        final Iterable violations = rules.where((r) => !r.validate(pass));
        if (violations.isNotEmpty) {
          setState(() {
            errMsg0 =
                '${translate('Prompt')}: ${violations.map((r) => r.name).join(', ')}';
          });
          return;
        }
      }
      if (p1.text.trim() != pass) {
        setState(() {
          errMsg1 =
              '${translate('Prompt')}: ${translate("The confirmation is not identical.")}';
        });
        return;
      }
      final ok = await bind.mainSetPermanentPasswordWithResult(password: pass);
      if (!ok) {
        setState(() {
          errMsg0 = '${translate('Prompt')}: ${translate("Failed")}';
        });
        return;
      }
      if (pass.isNotEmpty) {
        notEmptyCallback?.call();
      }
      close();
    }

    return CustomAlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.key, color: MyTheme.accent),
          Text(translate("Set Password")).paddingOnly(left: 10),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: showStatusTipOnMobile ? 0.0 : 6.0,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: translate('Password'),
                        errorText: errMsg0.isNotEmpty ? errMsg0 : null),
                    controller: p0,
                    autofocus: true,
                    onChanged: (value) {
                      rxPass.value = value.trim();
                      setState(() {
                        errMsg0 = '';
                        updateCanSubmit();
                      });
                    },
                    maxLength: maxLength,
                  ).workaroundFreezeLinuxMint(),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(child: PasswordStrengthIndicator(password: rxPass)),
              ],
            ).marginOnly(top: 2, bottom: showStatusTipOnMobile ? 2 : 8),
            SizedBox(
              height: showStatusTipOnMobile ? 0.0 : 8.0,
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: translate('Confirmation'),
                        errorText: errMsg1.isNotEmpty ? errMsg1 : null),
                    controller: p1,
                    onChanged: (value) {
                      setState(() {
                        errMsg1 = '';
                        updateCanSubmit();
                      });
                    },
                    maxLength: maxLength,
                  ).workaroundFreezeLinuxMint(),
                ),
              ],
            ),
            if (statusTip.isNotEmpty)
              Row(
                children: [
                  Icon(Icons.info, color: Colors.amber, size: 18)
                      .marginOnly(right: 6),
                  Expanded(
                      child: Text(
                    statusTip,
                    style: const TextStyle(fontSize: 13, height: 1.1),
                  ))
                ],
              ).marginOnly(top: 6, bottom: 2),
            SizedBox(
              height: showStatusTipOnMobile ? 0.0 : 8.0,
            ),
            Obx(() => Wrap(
                  runSpacing: showStatusTipOnMobile ? 2.0 : 8.0,
                  spacing: 4,
                  children: rules.map((e) {
                    var checked = e.validate(rxPass.value.trim());
                    return Chip(
                        label: Text(
                          e.name,
                          style: TextStyle(
                              color: checked
                                  ? const Color(0xFF0A9471)
                                  : Color.fromARGB(255, 198, 86, 157)),
                        ),
                        backgroundColor: checked
                            ? const Color(0xFFD0F7ED)
                            : Color.fromARGB(255, 247, 205, 232));
                  }).toList(),
                ))
          ],
        ),
      ),
      actions: (() {
        final cancelButton = dialogButton(
          "Cancel",
          icon: Icon(Icons.close_rounded),
          onPressed: close,
          isOutline: true,
        );
        final removeButton = dialogButton(
          "Remove",
          icon: Icon(Icons.delete_outline_rounded),
          onPressed: () async {
            setState(() {
              errMsg0 = "";
              errMsg1 = "";
            });
            final ok =
                await bind.mainSetPermanentPasswordWithResult(password: "");
            if (!ok) {
              setState(() {
                errMsg0 = '${translate('Prompt')}: ${translate("Failed")}';
              });
              return;
            }
            close();
          },
          buttonStyle: ButtonStyle(
              backgroundColor: MaterialStatePropertyAll(Colors.red)),
        );
        final okButton = dialogButton(
          "OK",
          icon: Icon(Icons.done_rounded),
          onPressed: canSubmit ? submit : null,
        );
        if (!isDesktop && !isWebDesktop && localPasswordSet) {
          return [
            Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    cancelButton,
                    const SizedBox(width: 4),
                    removeButton,
                    const SizedBox(width: 4),
                    okButton,
                  ],
                ),
              ),
            ),
          ];
        }
        return [
          cancelButton,
          if (localPasswordSet) removeButton,
          okButton,
        ];
      })(),
      onSubmit: canSubmit ? submit : null,
      onCancel: close,
    );
  });
}
