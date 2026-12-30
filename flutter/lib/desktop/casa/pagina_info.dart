import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show apriScarica, versioneNuova;
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show SettingsTabKey;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import 'computer.dart' show idIntero;
import 'file_testi.dart' show linguaDi;
import 'impostazioni.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: impostazioni, «Informazioni».

class PaginaInfo extends PaginaImp {
  PaginaInfo() : super('About', 'info', per: const {SettingsTabKey.about});

  String _versione = '', _data = '', _id = '', _impronta = '', _licenza = '';

  @override
  Future<void> carica() async {
    _versione = await bind.mainGetVersion();
    _data = await bind.mainGetBuildDate();
    _id = await bind.mainGetMyId();
    _impronta = await bind.mainGetFingerprint();
    _licenza = await bind.mainGetLicense();
    aggiorna();
  }

  static VoidCallback? _copia(String cosa, String detto) => cosa.isEmpty
      ? null
      : () {
          Clipboard.setData(ClipboardData(text: cosa));
          dici(translate(detto));
        };

  @override
  List<SezioneImp> sezioni(BuildContext context) => [
        SezioneImp(translate('Your Desktop'), [
          pulsante(translate('ID'), translate('Copy'),
              sotto: idIntero(_id), vai: _copia(_id, 'ID copied')),
          pulsante(translate('Fingerprint'), translate('Copy'),
              sotto: translate(
                  'It is used to check that it really is this computer.'),
              firma: _impronta,
              vai: _copia(_impronta, 'Fingerprint copied'))
        ]),
        SezioneImp('', [
          Imp.pezzo(appName, (context, _) => _app(context),
              parole: [
                for (final x in [
                  'Version',
                  'Check for software update on startup',
                  'Source code: {}, license AGPL-3.0',
                  'Privacy Statement',
                  'Website'
                ])
                  translate(x),
                'Copyright RustDesk'
              ].join(' '))
        ]),
        // CondividOS non li mostra: gli avvisi arrivano dal suo sito
        SezioneImp('', [
          if (!bind.isCustomClient())
            opzione(translate('Check for software update on startup'),
                kOptionEnableCheckUpdate,
                dove: Dove.app),
          if (!bind.isCustomClient() &&
              bind.mainIsInstalled() &&
              (isWindows ||
                  isMacOS && bind.mainIsInstalledDaemon(prompt: false)))
            opzione(translate('Auto update'), kOptionAllowAutoUpdate)
        ])
      ];

  Widget _app(BuildContext context) {
    final c = Colori.di(context);
    final piccolo = inter(13, colore: c.t2, alto: 1.6);
    // BUILD_DATE di Rust: 2026-12-29 10:30
    final giorno = DateTime.tryParse(_data);
    final data =
        giorno == null ? _data : linguaDi(context).formatCompactDate(giorno);
    final [prima, ...dopo] =
        traduci('Source code: {}, license AGPL-3.0', '\u0001').split('\u0001');
    return Padding(
        // con quello del riquadro fanno 24
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Simbolo(largo: 58, sullaPagina: true),
            const SizedBox(width: 16),
            Expanded(
                // si copia, per dire che versione si ha
                child: SelectionArea(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                  Text(appName, style: bricolage(22, colore: c.t, alto: 1.5)),
                  Text(
                      [
                        '${translate('Version')} $_versione',
                        if (data.isNotEmpty) traduci('released on {}', data)
                      ].join(', '),
                      style: inter(14, colore: c.t2))
                ])))
          ]),
          const SizedBox(height: 18),
          Obx(() => versioneNuova.isEmpty
              ? Text(
                  translate('I check once a day whether there is a new one.'),
                  style: inter(14, colore: c.t2))
              : Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                      Text(traduci('Version {} is out.', versioneNuova.value),
                          style: inter(14, peso: w600, colore: c.t)),
                      Pulsante(translate('Download'),
                          alto: 36, tono: Tono.verde, vai: apriScarica)
                    ])),
          const SizedBox(height: 18),
          SelectionArea(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                for (final x in [
                  'Copyright © ${DateTime.now().year} STUDIO 09 S.R.L.',
                  'Based on RustDesk © Purslane Tech Pte. Ltd.'
                ])
                  Text(x, textDirection: TextDirection.ltr, style: piccolo),
                Text.rich(
                    TextSpan(children: [
                      TextSpan(text: prima),
                      WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: _sorgente(piccolo)),
                      TextSpan(text: dopo.join())
                    ]),
                    style: piccolo),
                // solo in certe copie già pronte per Windows
                if (_licenza.isNotEmpty) Text(_licenza, style: piccolo)
              ])),
          const SizedBox(height: 18),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Pulsante(translate('Privacy Statement'),
                vai: () => _apri('condividos.com/privacy.html')),
            Pulsante(translate('Website'), vai: () => _apri('condividos.com'))
          ])
        ]));
  }

  static void _apri(String dove) => launchUrl(Uri.parse('https://$dove'));

  /// L'indirizzo del codice, che la licenza vuole sempre a portata di mano.
  static Widget _sorgente(TextStyle stile) {
    const dove = 'github.com/studio09it/condividos';
    return SelectionContainer.disabled(
        child: Tocco(
            vai: () => _apri(dove),
            raggio: 4,
            preme: false,
            figlio: (context, sopra, _) => Text(dove,
                textDirection: TextDirection.ltr,
                style: stile.copyWith(
                    color: sopra ? Colori.di(context).t : null,
                    decoration: TextDecoration.underline))));
  }
}
