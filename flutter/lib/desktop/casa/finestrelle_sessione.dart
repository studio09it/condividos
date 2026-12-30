import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/printer_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import 'file_coda.dart' show Totale;
import 'finestrelle.dart';
import 'menu.dart';
import 'pezzi.dart';
import 'schede.dart' show collegamento;
import 'stile.dart';

// CondividOS: le finestrelle di un collegamento già aperto. Le aprono la barra e
// il nucleo, con le funzioni di sempre di dialog.dart e model.dart.

/// Una cosa da sapere, e basta. Con un [link] si può andare a vedere.
Future<void> avvisoSemplice(
        OverlayDialogManager da, String titolo, String testo,
        {String link = ''}) =>
    modulo(
        da: da,
        titolo: titolo,
        altro: (_, __) => [testoDelNucleo(testo)],
        grigio: 'Close',
        pulsante: link.startsWith('http') ? translate('JumpLink') : '',
        fai: (_) async {
          await launchUrl(Uri.parse(link));
          return null;
        });

/// Un testo che non è nostro: si può copiare, e i suoi indirizzi si aprono.
/// Per conto suo: unito a quello che ha sopra, VoiceOver non lo legge.
Widget testoDelNucleo(String testo) => Semantics(
    container: true,
    child: Builder(
        builder: (context) => createDialogContent(testo,
            corpo: 14, collegamento: Colori.di(context).vt)));

/// Una riga di [Gruppo] da scegliere, con una spiegazione sotto.
class RigaScelta extends StatelessWidget {
  const RigaScelta(this.testi, this.vai, {Key? key, this.scelta})
      : super(key: key);
  final (String, String) testi;
  final VoidCallback vai;

  /// Null se non ce n'è già una scelta da prima.
  final bool? scelta;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return Tocco(
        vai: vai,
        scelto: scelta,
        raggio: 8,
        preme: false,
        figlio: (context, sopra, _) => Row(children: [
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(testi.$1, style: inter(14.5, peso: w600, colore: c.t)),
                    if (testi.$2.isNotEmpty)
                      Text(testi.$2, style: inter(13, colore: c.t2))
                  ])),
              const SizedBox(width: 10),
              Icona(scelta == true ? 'ok' : 'dx',
                  lato: 18,
                  colore: scelta == true ? c.vt : (sopra ? c.t : c.t2))
            ]));
  }
}

/// La nota di questo collegamento.
Future<void> nota(FFI ffi) => modulo(
    da: ffi.dialogManager,
    titolo: translate('Note'),
    campi: [
      Campo('',
          dire: translate('Note'),
          esempio: translate('input note here'),
          valore: bind.sessionGetLastAuditNote(sessionId: ffi.sessionId),
          righe: 4,
          massimo: 256,
          facoltativo: true)
    ],
    pulsante: translate('Save'),
    fai: (v) async {
      bind.sessionSendNote(sessionId: ffi.sessionId, note: v[0]);
      dici(translate('Note saved'));
      return null;
    });

/// La nota che si può lasciare quando un collegamento finisce.
class NotaFinale {
  NotaFinale(this.ffi);
  final FFI ffi;
  final campo =
      Campo(translate('Note'), righe: 4, massimo: 256, facoltativo: true);
  final _fissa = isOptionFixed(kOptionAllowAskForNoteAtEndOfConnection);
  var _chiedi =
      mainGetLocalBoolOptionSync(kOptionAllowAskForNoteAtEndOfConnection);

  List<Widget> casella(StateSetter aggiorna) => [
        if (!_fissa)
          Casella(translate('Ask for it every time'), _chiedi,
              vai: (v) => aggiorna(() => _chiedi = v))
      ];

  Future<void> salva() =>
      salvaNotaFinale(ffi, campo.valore, _fissa ? null : _chiedi);
}

/// Prima di chiudere un collegamento. Vero se ci si ripensa, o se intanto è
/// arrivato altro da leggere: non si chiude niente senza un sì.
Future<bool> ripensaScollega(FFI ffi, {bool conNota = true}) async {
  // è già caduto: lo dice il suo pannello, e questa ci resterebbe sotto
  if (ffi.collegarsi.rinuncia()) return true;
  final nota = conNota ? NotaFinale(ffi) : null;
  var salva = false;
  final fatto = await modulo(
      da: ffi.dialogManager,
      titolo: traduci('Disconnect from {}?', ffi.collegarsi.nome),
      spiega: conNota
          ? translate('If you like, leave a note about what you did.')
          : '',
      campi: [if (nota != null) nota.campo],
      altro: (aggiorna, _) => [
            ...?nota?.casella(aggiorna),
            if (salva) const Barretta(null),
          ],
      pulsante: translate('Disconnect'),
      rosso: true,
      invio: true,
      etichetta: 'scollega',
      fai: (_) async {
        salva = conNota;
        await nota?.salva();
        return null;
      });
  return fatto != true;
}

/// Prima di chiudere una finestra con più collegamenti. Vero se si chiude.
Future<bool> scollegaTutti() async {
  var chiedi = true;
  // quello che sta passando si ferma: va detto prima
  final inCorso = desktopType == DesktopType.fileTransfer &&
      Get.find<DesktopTabController>().state.value.tabs.any((s) {
        final ffi = collegamento('ft_${s.key}');
        return ffi != null &&
            Totale(ffi.fileModel.jobController.jobTable).attivi > 0;
      });
  final fatto = await modulo(
      da: gFFI.dialogManager,
      titolo: translate('Disconnect all devices?'),
      spiega: translate(desktopType == DesktopType.cm
          ? 'All the connections to this computer end at once.'
          : inCorso
              ? 'A transfer is in progress: it stops, and you can resume it later.'
              : 'The computers stay on: only this window closes.'),
      altro: (aggiorna, _) => [
            Casella(translate('Ask every time'), chiedi,
                vai: (v) => aggiorna(() => chiedi = v))
          ],
      pulsante: translate('Disconnect all'),
      rosso: true,
      invio: true,
      etichetta: 'scollega',
      fai: (_) async {
        await bind.mainSetLocalOption(
            key: kOptionEnableConfirmClosingTabs,
            value: bool2option(kOptionEnableConfirmClosingTabs, chiedi));
        return null;
      });
  return fatto == true;
}

Future<void> riavvia(FFI ffi) => modulo(
    da: ffi.dialogManager,
    titolo: traduci('Restart {}?', ffi.collegarsi.nome),
    spiega: translate(
        'Whoever is working on it may lose what they have not saved.'),
    pulsante: translate('Restart'),
    rosso: true,
    fai: (_) async {
      bind.sessionRestartRemoteDevice(sessionId: ffi.sessionId);
      return null;
    });

/// Quella che si scrive all'accensione dell'altro computer. Con [invia] parte
/// subito, altrimenti si salva per dopo.
Future<void> passwordDiSistema(FFI ffi,
    {required bool invia, String? salvata}) async {
  final s = ffi.sessionId;
  Future<String> opzione(String nome) async =>
      await bind.sessionGetOption(sessionId: s, arg: nome) ?? '';
  Future<void> scrivi(String password, bool sempre) async {
    await bind.sessionPeerOption(
        sessionId: s, name: 'os-password', value: password);
    await bind.sessionPeerOption(
        sessionId: s, name: 'auto-login', value: sempre ? 'Y' : '');
  }

  final prima = salvata ?? await opzione('os-password');
  var sempre = (await opzione('auto-login')).isNotEmpty;
  await modulo(
      da: ffi.dialogManager,
      titolo: translate('OS Password'),
      spiega: traduci(
          'It is the one you type when {} starts. It is saved only here.',
          ffi.collegarsi.nome),
      campi: [
        Campo(translate('Password'),
            segreto: true, valore: prima, manca: 'The password is missing')
      ],
      altro: (aggiorna, _) => [
            Casella(translate('Auto Login'), sempre,
                vai: (v) => aggiorna(() => sempre = v))
          ],
      sinistra: prima.isEmpty
          ? null
          : (translate('Remove it'), () => scrivi('', false)),
      pulsante: translate(invia ? 'Save and send' : 'Save'),
      fai: (v) async {
        final password = v[0].trim();
        await scrivi(password, sempre);
        if (sempre) await bloccaAllaFine(s);
        if (invia) {
          await bind.sessionInputOsPassword(sessionId: s, value: password);
        }
        dici([
          translate(invia ? 'Password sent' : 'Password saved'),
          if (sempre) translate('At the end the computer gets locked')
        ].join('. '));
        return null;
      });
}

/// Il nucleo manda la password da solo solo ai computer che alla fine si
/// bloccano: senza, «a ogni collegamento» non farebbe niente.
Future<void> bloccaAllaFine(SessionID s) async {
  const opzione = 'lock-after-session-end';
  if (bind.sessionGetToggleOptionSync(sessionId: s, arg: opzione)) return;
  await bind.sessionToggleOption(sessionId: s, value: opzione);
}

/// I permessi di amministratore sull'altro Windows: li dà chi è lì premendo Sì,
/// o un account che li ha.
Future<void> permessi(FFI ffi) => modulo(
    da: ffi.dialogManager,
    titolo: translate('Administrator permissions'),
    spiega: traduci(
        'Whoever is in front of {} has to press Yes in the Windows dialog. If they are not an administrator, type here an account that is.',
        ffi.collegarsi.nome),
    campi: [
      Campo(translate('Username'), facoltativo: true),
      Campo(translate('Password'), segreto: true, facoltativo: true)
    ],
    pulsante: translate('Ask'),
    fai: (v) async {
      final [utente, password] = v;
      if (utente.isEmpty && password.isEmpty) {
        await bind.sessionElevateDirect(sessionId: ffi.sessionId);
      } else if (utente.isEmpty) {
        return (0, translate('Username missed'));
      } else if (password.isEmpty) {
        return (1, translate('The password is missing'));
      } else {
        await bind.sessionElevateWithLogon(
            sessionId: ffi.sessionId, username: utente, password: password);
      }
      ffi.collegarsi.aspettaSi();
      return null;
    });

Future<void> invertiRuoli(FFI ffi) => modulo(
    da: ffi.dialogManager,
    titolo: translate('Switch the roles?'),
    spiega: traduci('{} will see and use your computer.', ffi.collegarsi.nome),
    pulsante: translate('Switch'),
    fai: (_) async {
      await bind.sessionSwitchSides(sessionId: ffi.sessionId);
      dici(translate('Now you are the one showing the screen'));
      closeConnection(id: ffi.id);
      return null;
    });

/// L'altro computer ha mandato qualcosa da stampare qui.
Future<void> stampaInArrivo(FFI ffi, int id, String percorso) async {
  final prima = PrinterOptions.load();
  // per il nucleo quella predefinita non ha nome
  var scelta =
      prima.action == kValuePrinterIncomingJobSelected ? prima.printerName : '';
  var ricorda = mainGetLocalBoolOptionSync(kKeyPrinterSave), mai = false;
  Future<void> scrivi(String chiave, String valore) =>
      bind.mainSetLocalOption(key: chiave, value: valore);
  final fatto = await modulo(
      da: ffi.dialogManager,
      titolo: translate('Incoming Print Job'),
      spiega: translate('print-incoming-job-confirm-tip'),
      altro: (aggiorna, _) => [
            SottoNome(
                translate('Printer'),
                Tendina([
                  ('', translate('use-the-default-printer-tip')),
                  for (final s in prima.printerNames) (s, s)
                ],
                    dire: translate('Printer'),
                    scelto: scelta,
                    alto: 48,
                    intera: true,
                    vai: (s) => aggiorna(() => scelta = s))),
            Casella(translate('save-settings-tip'), ricorda, vai: (v) {
              aggiorna(() => ricorda = v);
              mainSetLocalBoolOption(kKeyPrinterSave, v);
            }),
            Casella(translate('dont-show-again-tip'), mai,
                vai: (v) => aggiorna(() => mai = v))
          ],
      pulsante: translate('Print'),
      fai: (_) async {
        await bind.sessionPrinterResponse(
            sessionId: ffi.sessionId,
            id: id,
            path: percorso,
            printerName: scelta);
        if (ricorda || mai) {
          await scrivi(kKeyPrinterSelected, scelta);
          await scrivi(
              kKeyPrinterIncomingJobAction,
              scelta.isEmpty
                  ? kValuePrinterIncomingJobDefault
                  : kValuePrinterIncomingJobSelected);
        }
        if (mai) await mainSetLocalBoolOption(kKeyPrinterAllowAutoPrint, true);
        return null;
      });
  if (fatto == false && mai) {
    await scrivi(kKeyPrinterIncomingJobAction, kValuePrinterIncomingJobDismiss);
  }
}
