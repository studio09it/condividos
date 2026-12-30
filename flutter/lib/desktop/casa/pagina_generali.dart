import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart'
    show DesktopSettingPage, SettingsTabKey;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import 'finestrelle.dart';
import 'impostazioni.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: impostazioni, «Generali»: l'account e l'aspetto.

class PaginaGenerali extends PaginaImp {
  PaginaGenerali()
      : super('General', 'vista',
            per: const {SettingsTabKey.general, SettingsTabKey.account});

  List<(String, String)> _lingue = const [];

  @override
  Future<void> carica() async {
    _lingue = [
      for (final l in jsonDecode(await bind.mainGetLangs()) as List)
        // il nucleo ci aggiunge la sigla: «Italiano (it)»
        (l[0] as String, (l[1] as String).replaceFirst(' (${l[0]})', ''))
    ];
    aggiorna();
  }

  @override
  List<SezioneImp> sezioni(BuildContext context) {
    final String sistema = defaultOptionLang;
    final lingua = bind.mainGetLocalOption(key: kCommConfKeyLang);
    return [
      if (DesktopSettingPage.tabKeys.contains(SettingsTabKey.account))
        SezioneImp('', [
          Imp.pezzo(translate('Account'), (_, ferma) => _Account(ferma),
              parole: [
                // anche in inglese, dove «Login» si legge «Log in»
                for (final k in ['Login', 'Logout', 'Upgrade to Pro'])
                  '$k ${translate(k)}',
                traduci('{} minutes a day', '')
              ].join(' '))
        ]),
      if (DesktopSettingPage.tabKeys.contains(SettingsTabKey.general))
        SezioneImp(translate('Appearance'), [
          scelta<String>(
              translate('Theme'),
              [
                ('light', translate('Light')),
                ('dark', translate('Dark')),
                ('system', translate('Follow System'))
              ],
              MyTheme.getThemeModePreference().toShortString(),
              cambia: isOptionFixed(kCommConfKeyTheme)
                  ? null
                  : (v) =>
                      MyTheme.changeDarkMode(MyTheme.themeModeFromString(v))),
          tendina<String>(
              translate('Language'),
              [(sistema, translate('Follow System')), ..._lingue],
              _lingue.any((l) => l.$1 == lingua) ? lingua : sistema,
              // chi si trova davanti una lingua che non sa la cerca così
              parole: 'Language',
              cambia: isOptionFixed(kCommConfKeyLang)
                  ? null
                  : (v) async {
                      await bind.mainSetLocalOption(
                          key: kCommConfKeyLang, value: v);
                      reloadAllWindows();
                      bind.mainChangeLanguage(lang: v);
                    })
        ])
    ];
  }
}

/// Chi è entrato, con che piano e quanti minuti ha oggi; oppure «Accedi».
class _Account extends StatelessWidget {
  const _Account(this.ferma);
  final bool ferma;

  void _esci() => modulo(
      titolo: translate('Log out of your account?'),
      spiega: translate(
          'Your address book and computers disappear from here until you log in again.'),
      pulsante: translate('Logout'),
      fai: (_) async {
        // non si aspetta: mentre esce si vede già un'altra finestrella
        gFFI.userModel
            .logOut()
            .then((_) => dici(translate('You are logged out')));
        return null;
      });

  @override
  Widget build(BuildContext context) => Obx(() {
        final c = Colori.di(context);
        final u = gFFI.userModel;
        final dentro = u.isLogin, piano = u.piano.value;
        final nome = u.displayNameOrUserName;
        final chi = '\u2066@${u.userName.value}\u2069';
        // stessi conti della barra in alto
        final limite = u.minutiFree.value;
        final resto =
            limite - (u.secondiUsati.value / 60).round().clamp(0, limite);
        final sotto = !dentro
            ? traduci(
                'You need it to connect to other computers. It is free: {} minutes a day.',
                limite)
            : switch (piano) {
                'pro' => traduci('{}, Pro plan', chi),
                'free' => '${traduci('{}, Free plan', chi)}, '
                    '${traduci('{} minutes a day', limite)}\n'
                    '${resto > 0 ? traduci('Minutes left: {}', resto) : translate('No minutes left today')}',
                _ => chi // il sito non ha ancora risposto
              };
        final pulsanti = <(String, Tono, VoidCallback)>[
          if (!dentro) (translate('Login'), Tono.verde, () => loginDialog()),
          if (dentro && piano == 'free')
            (
              translate('Upgrade to Pro'),
              Tono.verde,
              () => launchUrl(Uri.parse('https://condividos.com/area.html'))
            ),
          if (dentro) (translate('Logout'), Tono.pannello, _esci)
        ];
        final comandi = [
          for (final (testo, tono, vai) in pulsanti)
            Pulsante(testo, tono: tono, vai: ferma ? null : vai)
        ];
        final iniziale = Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.mio, borderRadius: BorderRadius.circular(15)),
            child: Text(nome.characters.take(1).toUpperCase().toString(),
                style: bricolage(21, colore: c.mt)));
        final cima = Row(children: [
          if (dentro) ...[
            ExcludeSemantics(
                child: buildAvatarWidget(
                    avatar: bind.mainResolveAvatarUrl(avatar: u.avatar.value),
                    size: 46,
                    borderRadius: 15,
                    fallback: iniziale)),
            const SizedBox(width: 18)
          ],
          Expanded(
              // si copia, per dire con che account si è entrati
              child: SelectionArea(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                Text(dentro ? nome : translate('You have not logged in yet'),
                    style: inter(14.5, peso: w600, colore: c.t)),
                if (dentro)
                  Text(sotto, style: inter(13, colore: c.t2))
                else
                  LayoutBuilder(
                      builder: (context, spazio) => Text(
                          inDueRighe(sotto, inter(13), spazio.maxWidth),
                          style: inter(13, colore: c.t2)))
              ])))
        ]);
        return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: LayoutBuilder(builder: (context, spazio) {
              var testo = spazio.maxWidth - (dentro ? 64 : 0);
              for (final (nome, _, _) in pulsanti) {
                testo -= larghezza(nome, inter(14, peso: w600)) + 32 + 18;
              }
              // un pulsante accanto a una colonnina di parole si legge male
              if (testo < 170) {
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      cima,
                      Padding(
                          padding: EdgeInsetsDirectional.only(
                              start: dentro ? 64 : 0, top: 12),
                          child: Wrap(
                              spacing: 8, runSpacing: 8, children: comandi))
                    ]);
              }
              return Row(children: [
                Expanded(child: cima),
                for (final x in comandi) ...[const SizedBox(width: 18), x]
              ]);
            }));
      });
}
