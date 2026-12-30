import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/api_server_warning.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart' show TrustedDevice;
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'computer.dart';
import 'file_testi.dart' show linguaDi;
import 'finestrelle.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: le finestrelle di «Chi si collega a me» e «Avanzate». [poi] si
// richiama quando qualcosa è cambiato davvero.

String get _nonVa => translate('It did not work: try again');

/// Per quello che si fa fuori da una finestrella: se non va lo dice, e il
/// motivo resta nel registro.
Future<bool> riesce(Future<void> Function() fai) async {
  try {
    await fai();
    return true;
  } catch (perche) {
    debugPrint('$perche');
    dici(_nonVa, bene: false);
    return false;
  }
}

/// Una domanda prima di togliere qualcosa, poi il messaggio [fatto].
void _conferma(String titolo, String spiega, String pulsante, String fatto,
        Future<void> Function() fai,
        {VoidCallback? poi, bool rosso = true}) =>
    modulo(
        titolo: translate(titolo),
        spiega: translate(spiega),
        pulsante: translate(pulsante),
        rosso: rosso,
        fai: (_) async {
          await fai();
          poi?.call();
          dici(translate(fatto));
          return null;
        });

// --- rete

const _introvabile =
    'This server cannot be found: check the spelling and the connection';

/// I server da usare al posto di quelli dell'app.
Future<void> finestraServer(VoidCallback poi) async {
  var ora = ServerConfig();
  if (!await riesce(() async => ora =
      ServerConfig.fromOptions(jsonDecode(await bind.mainGetOptions())))) {
    return;
  }
  final testi = [
    for (final x in [ora.idServer, ora.relayServer, ora.apiServer, ora.key])
      TextEditingController(text: x)
  ];
  final [id, relay, api, chiave] = testi;
  ServerConfig scritta() => ServerConfig(
      idServer: id.text,
      relayServer: relay.text,
      apiServer: api.text,
      key: chiave.text);

  // una configurazione copiata da un altro computer riempie tutti i campi
  id.addListener(() {
    final ServerConfig letta;
    try {
      letta = ServerConfig.decode(id.text.trim());
    } catch (_) {
      return; // è un indirizzo
    }
    if (letta.idServer.isEmpty) return;
    id.text = letta.idServer;
    relay.text = letta.relayServer;
    api.text = letta.apiServer;
    chiave.text = letta.key;
    dici(translate('Configuration read: check it and save'));
  });

  Campo campo(String nome, TextEditingController testo, {Widget? sotto}) =>
      Campo(translate(nome),
          testo: testo,
          facoltativo: true,
          verso: TextDirection.ltr,
          sotto: sotto);
  modulo(
      titolo: translate('Server'),
      spiega: traduci(
          'Leave it empty to use the ones of RustDesk. If you copied a configuration, paste it in {}.',
          translate('ID Server')),
      campi: [
        campo('ID Server', id),
        campo('Relay Server', relay),
        campo('API Server', api,
            sotto: ApiServerWarning(
                controller: api,
                idController: id,
                message: translate('api_server_connection_tip'),
                emptyMessage: translate('api_server_empty_tip'),
                mostra: _Avviso.new)),
        campo('Key', chiave)
      ],
      sinistra: (
        translate('Copy everything'),
        () {
          Clipboard.setData(ClipboardData(text: scritta().encode()));
          dici(translate('Export server configuration successfully'));
        }
      ),
      resta: true,
      pulsante: translate('Save'),
      fai: (_) async {
        final errori = [for (var i = 0; i < 3; i++) ''.obs];
        await setServerConfig(null, errori, scritta());
        final i = errori.indexWhere((e) => e.isNotEmpty);
        if (i >= 0) {
          debugPrint(errori[i].value);
          return (i, translate(i == 2 ? 'invalid_http' : _introvabile));
        }
        poi();
        dici(translate('Server saved'));
        return null;
      });
}

/// Qualcosa da sapere su quello che c'è in un campo, senza impedire niente.
class _Avviso extends StatelessWidget {
  const _Avviso(this.testo);
  final String testo;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(testo, style: inter(13, colore: Colori.di(context).ambra)));
}

/// Il proxy con cui l'app esce in rete.
Future<void> finestraProxy(VoidCallback poi) async {
  final ora = await bind.mainGetSocks();
  final fisso = isOptionFixed('proxy-url');
  Campo campo(int i, String nome,
          {String esempio = '', bool segreto = false, int? massimo}) =>
      Campo(translate(nome),
          valore: ora.length == 3 ? ora[i] : '',
          esempio: esempio,
          facoltativo: true,
          segreto: segreto,
          massimo: massimo,
          fermo: fisso,
          verso: TextDirection.ltr);
  modulo(
      titolo: translate('Proxy'),
      spiega: translate('default_proxy_tip'),
      campi: [
        campo(0, 'Server', esempio: 'proxy.example.com'),
        campo(1, 'Username'),
        campo(2, 'Password', segreto: true, massimo: bind.mainMaxEncryptLen())
      ],
      grigio: fisso ? 'Close' : 'Cancel',
      pulsante: fisso ? '' : translate('Save'),
      fai: fisso
          ? null
          : (v) async {
              final [server, nome, password] = [for (final x in v) x.trim()];
              if (server.isNotEmpty) {
                final no = await bind.mainTestIfValidServer(
                    server: server.split('://').last, testWithProxy: false);
                if (no.isNotEmpty) {
                  debugPrint(no);
                  return (0, translate(_introvabile));
                }
              }
              await bind.mainSetSocks(
                  proxy: server, username: nome, password: password);
              poi();
              dici(translate('Proxy saved'));
              return null;
            });
}

// --- verifica in due passaggi

Future<void> attivaVerifica(VoidCallback poi) async {
  final indirizzo = await bind.mainGenerate2Fa();
  final chiave = RegExp(r'secret=([^&]+)').firstMatch(indirizzo)?.group(1);
  if (chiave == null) return dici(_nonVa, bene: false);
  modulo(
      titolo: translate('enable-2fa-title'),
      spiega: translate(
          'Scan the code with an app like Google Authenticator, then type the 6 digits.'),
      prima: [_Inquadra(indirizzo, chiave)],
      campi: [
        Campo(translate('Code'),
            esempio: '123 456',
            manca: 'The code is missing',
            massimo: 6,
            verso: TextDirection.ltr,
            formati: [FilteringTextInputFormatter.digitsOnly])
      ],
      sinistra: (
        translate('Copy the key'),
        () {
          Clipboard.setData(ClipboardData(text: chiave));
          dici(translate('Copied: paste it in the verification app'));
        }
      ),
      resta: true,
      pulsante: translate('Turn on'),
      fai: (v) async {
        if (!await bind.mainVerify2Fa(code: v[0])) {
          return (
            0,
            translate(
                'Wrong code: type the 6 digits you see now in the app. If it still fails, check the clock of this computer.')
          );
        }
        poi();
        dici(translate('Two-step verification is on'));
        return null;
      });
}

/// Il codice per l'app di verifica, da inquadrare o da scrivere.
class _Inquadra extends StatelessWidget {
  const _Inquadra(this.indirizzo, this.chiave);
  final String indirizzo, chiave;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    const quadrati = QrEyeStyle(eyeShape: QrEyeShape.square, color: Colori.sv);
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // il fondo resta bianco anche nel tema scuro: così si inquadra bene
          Container(
              width: 150,
              height: 150,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: QrImageView(
                  data: indirizzo,
                  padding: EdgeInsets.zero,
                  eyeStyle: quadrati,
                  dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colori.sv),
                  semanticsLabel: translate('Code to scan with your phone'))),
          const SizedBox(height: 14),
          Text(translate('Cannot scan it? Type this key in the app:'),
              style: inter(14, colore: c.t2)),
          SelectableText(
              // a gruppi di quattro si copia a mano senza perdersi
              chiave.replaceAllMapped(RegExp(r'.{4}(?=.)'), (m) => '${m[0]} '),
              textDirection: TextDirection.ltr,
              style: MyTheme.mono.copyWith(
                  fontSize: 13.5, height: 1.6, fontWeight: w600, color: c.t))
        ]);
  }
}

void togliVerifica(VoidCallback poi) => _conferma(
    'cancel-2fa-confirm-tip',
    'To get into this computer the password will be enough.',
    'Remove',
    'Two-step verification removed',
    () => bind.mainSetOption(key: '2fa', value: ''),
    poi: poi);

/// «/ciao» si scrive così com'è: non va a capo dopo la barra.
String _comando(String testo) => testo.replaceAll('/', '/\u2060');

void collegaTelegram(VoidCallback poi) => modulo(
    titolo: translate('Connect Telegram'),
    spiega: _comando(translate(
        'Create a bot on Telegram with @BotFather. Send /hello to the new bot, then paste its token here.')),
    campi: [
      Campo(translate('Bot token'),
          esempio: '123456:ABC',
          manca: 'The token is missing',
          verso: TextDirection.ltr)
    ],
    pulsante: translate('Link it'),
    fai: (v) async {
      final no = await bind.mainVerifyBot(token: v[0].trim());
      if (no.isEmpty) {
        poi();
        dici(translate('Telegram connected'));
        return null;
      }
      debugPrint(no);
      // le due risposte che si possono spiegare; le altre sono della rete
      if (no.startsWith('To activate the bot')) {
        return (
          0,
          _comando(translate(
              'The bot has no messages yet: send it /hello and try again'))
        );
      }
      if (no.contains('error_code')) {
        return (
          0,
          translate('The token is not right: copy it again from @BotFather')
        );
      }
      return (-1, _nonVa);
    });

void scollegaTelegram(VoidCallback poi) => _conferma(
    'cancel-bot-confirm-tip',
    'You will no longer receive codes and notices.',
    'Disconnect',
    'Telegram disconnected',
    () => bind.mainSetOption(key: 'bot', value: ''),
    poi: poi);

/// I dispositivi da cui si entra senza il codice della verifica.
Future<void> dispositiviFidati() async {
  final lista = <TrustedDevice>[].obs;
  Future<void> leggi() async => lista.assignAll(await TrustedDevice.get());
  if (!await riesce(leggi)) return;
  String soloLui(TrustedDevice d) => jsonEncode([d.recordId.toList()]);
  modulo(
      titolo: translate('Trusted devices'),
      spiega: translate('From these you get in without the code.'),
      grigio: 'Close',
      altro: (_, __) => [
            Obx(() => lista.isEmpty
                ? Text(translate(
                    'None yet: whoever connects can add theirs when they type the code.'))
                : Gruppo([
                    for (final d in lista)
                      _Fidato(d, rinnova: (nome) async {
                        if (await riesce(() async {
                          await bind.mainRenewTrustedDevices(json: soloLui(d));
                          await leggi();
                        })) {
                          dici(traduci('Trust renewed for {}', nome));
                        }
                      }, togli: (nome) async {
                        if (await riesce(() =>
                            bind.mainRemoveTrustedDevices(json: soloLui(d)))) {
                          lista.remove(d);
                          dici(traduci('No longer trusted: {}', nome));
                        }
                      })
                  ]))
          ],
      sinistra: lista.length < 2
          ? null
          : (
              translate('Remove them all'),
              () => _conferma(
                  'Remove all the trusted devices?',
                  'From now on they will need the code again.',
                  'Remove them all',
                  'Trusted devices removed',
                  bind.mainClearTrustedDevices)
            ));
}

class _Fidato extends StatelessWidget {
  const _Fidato(this.d, {required this.rinnova, required this.togli});
  final TrustedDevice d;
  final void Function(String nome) rinnova, togli;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    final id = 'ID ${idIntero(d.id)}';
    final nome = [d.name, d.platform].where((x) => x.isNotEmpty).join(', ');
    final chi = nome.isEmpty ? id : nome;
    // se non scade non c'è niente da rinnovare, e con «Sempre» il servizio si
    // rifiuta di farlo
    final scade = d.expiresAt != 0;
    final rinnovabile = scade &&
        bind.mainGetOptionSync(key: kOptionTrustedDeviceExpiration) != '0';
    return Row(children: [
      Expanded(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(chi, style: inter(14.5, peso: w600, colore: c.t)),
            Text(
                [
                  if (nome.isNotEmpty) id,
                  scade
                      ? traduci(
                          'until {}',
                          linguaDi(context).formatCompactDate(
                              DateTime.fromMillisecondsSinceEpoch(d.expiresAt)))
                      : translate('no expiry')
                ].join(', '),
                style: inter(13, colore: c.t2))
          ])),
      const SizedBox(width: 10),
      if (rinnovabile)
        PulsanteIcona('giro',
            dire: traduci('Renew {}', chi),
            grande: 18,
            vai: () => rinnova(chi)),
      const SizedBox(width: 8),
      PulsanteIcona('x',
          dire: traduci('Remove {}', chi), grande: 17, vai: () => togli(chi))
    ]);
  }
}

// --- chi può entrare

/// Chi c'è in un elenco, in breve: tutti, l'unico o quanti.
String inElenco(String chiave) {
  final voci = _voci(chiave);
  return switch (voci.length) {
    0 => translate('All'),
    1 => idIntero(voci.first),
    _ => traduci('In the list: {}', voci.length)
  };
}

List<String> _voci(String chiave) => bind
    .mainGetOptionSync(key: chiave)
    .split(',')
    .where((v) => v.isNotEmpty)
    .toList();

/// Un elenco di chi può entrare. [spezza] divide quello che si scrive, [va]
/// dice se una voce è scritta bene.
void _ammessi(String chiave, String titolo, String spiega, String esempio,
    {required Iterable<String> Function(String) spezza,
    required bool Function(String) va,
    required String errore,
    required VoidCallback poi}) {
  final fisso = isOptionFixed(chiave);
  modulo(
      titolo: titolo,
      spiega: spiega,
      campi: [
        Campo('',
            dire: titolo,
            valore: _voci(chiave).join('\n'),
            esempio: esempio,
            facoltativo: true,
            fermo: fisso,
            righe: 4,
            verso: TextDirection.ltr)
      ],
      grigio: fisso ? 'Close' : 'Cancel',
      pulsante: fisso ? '' : translate('Save'),
      fai: fisso
          ? null
          : (v) async {
              final voci = spezza(v[0]).where((x) => x.isNotEmpty).toList();
              for (final x in voci) {
                if (!va(x)) return (0, '${translate(errore)}: $x');
              }
              await bind.mainSetOption(
                  key: chiave,
                  value:
                      voci.isEmpty ? defaultOptionWhitelist : voci.join(','));
              poi();
              dici(translate('List saved'));
              return null;
            });
}

final _ipv4 = RegExp(
    r'^(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]?|0)\.(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]?|0)\.(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]?|0)\.(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9][0-9]?|0)(\/([1-9]|[1-2][0-9]|3[0-2])){0,1}$');
final _ipv6 = RegExp(
    r'^(((?:[0-9A-Fa-f]{1,4}))*((?::[0-9A-Fa-f]{1,4}))*::((?:[0-9A-Fa-f]{1,4}))*((?::[0-9A-Fa-f]{1,4}))*|((?:[0-9A-Fa-f]{1,4}))((?::[0-9A-Fa-f]{1,4})){7})(\/([1-9]|[1-9][0-9]|1[0-1][0-9]|12[0-8])){0,1}$');

void ipAmmessi(VoidCallback poi) => _ammessi(
    kOptionWhitelist,
    translate('Allowed IP addresses'),
    translate(
        'One per line, even whole networks like 192.168.1.0/24. Empty means everyone.'),
    '192.168.1.20',
    spezza: (t) => t.split(RegExp(r'[\s,;]+')),
    va: (x) => _ipv4.hasMatch(x) || _ipv6.hasMatch(x),
    errore: 'Invalid IP',
    poi: poi);

void idAmmessi(VoidCallback poi) => _ammessi(
    kOptionIdWhitelist,
    translate('Who can connect'),
    [
      'One ID per line, empty for everyone.',
      'id_whitelist_wildcard_tip',
      'id_whitelist_caveat_tip'
    ].map(translate).join(' '),
    idIntero('613208447'),
    spezza: (t) => t.split(RegExp(r'[,;\r\n]+')).expand((riga) {
          final spazi = RegExp(r'\s+');
          // un ID si legge a gruppi di tre: «613 208 447» è uno, non tre
          return RegExp(r'^\s*\d{1,3}(\s\d{3})+\s*$').hasMatch(riga)
              ? [riga.replaceAll(spazi, '')]
              : riga.split(spazi);
        }),
    va: (x) => x.runes.every((r) => r > 0x1f && (r < 0x7f || r > 0x9f)),
    errore: 'Invalid ID',
    poi: poi);

// --- questo computer

void cambiaId(VoidCallback poi) => modulo(
    titolo: translate('Change ID'),
    spiega: translate('id_change_tip'),
    campi: [
      Campo(translate('Your new ID'),
          esempio: translate('smith-office'),
          manca: 'The new ID is missing',
          massimo: 16,
          verso: TextDirection.ltr)
    ],
    pulsante: translate('Change'),
    fai: (v) async {
      final id = v[0].trim();
      if (!RegExp(r'^[a-zA-Z][\w-]{5,15}$').hasMatch(id)) {
        return (
          0,
          translate('From 6 to 16 characters, the first must be a letter')
        );
      }
      await bind.mainChangeId(newId: id);
      var stato = await bind.mainGetAsyncStatus();
      while (stato == ' ') {
        await Future.delayed(const Duration(milliseconds: 100));
        stato = await bind.mainGetAsyncStatus();
      }
      if (stato.isEmpty) {
        poi();
        dici(translate('ID changed'));
        return null;
      }
      const perche = {'Not available', 'Too frequent', 'server_not_support'};
      if (perche.contains(stato)) return (0, translate(stato));
      debugPrint(stato);
      return (0, _nonVa);
    });

/// Un PIN per sbloccare le impostazioni, al posto della password di
/// amministratore.
void impostaPin(VoidCallback poi) {
  Campo campo(String nome, String manca) => Campo(nome,
      segreto: true, manca: manca, massimo: bind.mainMaxEncryptLen());
  modulo(
      titolo: translate('Set PIN'),
      spiega: translate('At least 4 characters.'),
      campi: [
        campo('PIN', 'The PIN is missing'),
        campo(translate('Type it again'), 'Repeat the PIN')
      ],
      pulsante: translate('Save'),
      fai: (v) async {
        final pin = v[0].trim();
        if (v[1].trim() != pin) {
          return (1, translate('The two PINs are different: write them again'));
        }
        final no = bind.mainSetUnlockPin(pin: pin);
        if (no.isNotEmpty) return (0, translate(no));
        poi();
        dici(translate('PIN saved'));
        return null;
      });
}

/// Chiede il PIN per sbloccare le impostazioni.
void scriviPin(String giusto, VoidCallback fatto) => modulo(
    titolo: translate('Type the PIN'),
    campi: [Campo('PIN', segreto: true, manca: 'The PIN is missing')],
    pulsante: translate('Unlock'),
    fai: (v) async {
      if (v[0].trim() != giusto) return (0, translate('Wrong PIN'));
      fatto();
      return null;
    });

const kWaylandRestoreToken = 'wayland-restore-token';

/// Su Wayland chi condivide sceglie quale schermo; l'app se lo ricorda.
void dimenticaSchermo(VoidCallback poi) => _conferma(
        'confirm_clear_Wayland_screen_selection_tip',
        'clear_Wayland_screen_selection_tip',
        'Forget it',
        'Screen forgotten', () async {
      final no = await bind.mainHandleWaylandScreencastRestoreToken(
          key: kWaylandRestoreToken, value: 'clear');
      if (no.isNotEmpty) throw no;
    }, poi: poi, rosso: false);
