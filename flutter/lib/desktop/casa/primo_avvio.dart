import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart' show trimID;
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';

import 'barra.dart';
import 'due_meta.dart' show senzaId;
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: la prima volta su un Mac, i permessi da dare uno per uno, al
// posto dell'elenco dei computer. Chi rimanda trova gli avvisi in cima.

/// 27 con macOS 27.2.
@visibleForTesting
int versioneMac = int.tryParse(
        RegExp(r'\d+').stringMatch(Platform.operatingSystemVersion) ?? '') ??
    0;

/// Quello che si chiede, nell'ordine in cui si chiede.
enum Passo {
  schermo('Screen Recording', 'So whoever connects can see this screen.'),
  accessibilita(
      'Accessibility', 'So whoever connects can use mouse and keyboard.'),
  tastiera('Input Monitoring',
      "So you can use your keyboard on other people's computers."),
  avvio('Automatic start',
      'So this Mac can be reached after a restart too, with the app closed.');

  const Passo(this._nome, this.perche);
  final String _nome, perche;

  /// Come si chiama nelle Impostazioni di Sistema: da macOS 27 il permesso
  /// Accessibilità ha un altro nome.
  String get nome => this == accessibilita && versioneMac >= 27
      ? 'Device Control and Data Access'
      : _nome;

  /// Com'è adesso. Se il Mac non sa rispondere vale come fatto: qui non si deve
  /// restare fermi.
  bool get fatto {
    try {
      return switch (this) {
        schermo => bind.mainIsCanScreenRecording(prompt: false),
        accessibilita => bind.mainIsProcessTrusted(prompt: false),
        tastiera => bind.mainIsCanInputMonitoring(prompt: false),
        avvio => bind.mainIsInstalledDaemon(prompt: false)
      };
    } catch (e) {
      debugPrint('Permesso $name: $e');
      return true;
    }
  }
}

const _finito = 'first-run-done';

/// Se si vede: lo leggono la pagina principale e la barra, che allora ha solo
/// «Lo faccio dopo».
final primoAvvio = servePrimoAvvio().obs;

bool servePrimoAvvio() {
  if (!isMacOS ||
      bind.mainGetLocalOption(key: _finito) == 'Y' ||
      bind.mainGetBuildinOption(key: kOptionHideHelpCards) == 'Y' ||
      // aperta dal .dmg con il servizio già installato: prima si aggiorna, e lo
      // dice l'avviso in cima
      !bind.mainIsInstalled() && Passo.avvio.fatto) {
    return false;
  }
  // l'avvio automatico da solo non basta: non è un permesso, e ha il suo avviso
  if (Passo.values.any((p) => p != Passo.avvio && !p.fatto)) return true;
  // c'è già tutto: se un giorno macOS ne toglie uno, non sarà la prima volta
  bind.mainSetLocalOption(key: _finito, value: 'Y');
  return false;
}

/// Si è finito, o si è rimandato: da qui in poi ci sono gli avvisi in cima.
void finisciPrimoAvvio() {
  bind.mainSetLocalOption(key: _finito, value: 'Y');
  primoAvvio.value = false;
}

class PrimoAvvio extends StatefulWidget {
  const PrimoAvvio(
      {Key? key,
      required this.riavvia,
      required this.avvio,
      required this.chiedi,
      required this.riapri})
      : super(key: key);

  /// Si è dato un permesso che vale solo dopo aver riaperto l'app.
  final bool riavvia;

  /// L'app può partire da sola all'accensione.
  final bool avvio;
  final void Function(Passo) chiedi;
  final VoidCallback riapri;

  @override
  State<PrimoAvvio> createState() => _PrimoAvvioState();
}

class _PrimoAvvioState extends State<PrimoAvvio> {
  late final Timer _ogni;
  bool _pronto = false;

  // anche se lo si dà dalle Impostazioni di Sistema, senza passare da qui
  final _mancava = !Passo.accessibilita.fatto;
  bool get _riavvia => widget.riavvia || _mancava && Passo.accessibilita.fatto;

  /// Il Monitoraggio input l'app lo vede solo dopo il riavvio: intanto vale
  /// come fatto e, se manca ancora, poi si torna qui.
  bool _fatto(Passo p) => p.fatto || p == Passo.tastiera && _riavvia;

  List<Passo> get _passi => [
        for (final p in Passo.values)
          if (p != Passo.avvio || widget.avvio) p
      ];

  @override
  void initState() {
    super.initState();
    _ogni = Timer.periodic(const Duration(seconds: 1), (_) => _guarda());
  }

  @override
  void dispose() {
    _ogni.cancel();
    super.dispose();
  }

  void _guarda() {
    final pronto = !_riavvia && _passi.every(_fatto);
    if (pronto && _pronto) {
      dici(translate('All set'));
      return finisciPrimoAvvio();
    }
    // il tempo di vedere i due pezzi uniti, poi si entra
    setState(() => _pronto = pronto);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, spazio) => _disponi(context, spazio.biggest));

  Widget _disponi(BuildContext context, Size s) {
    final c = Colori.di(context);
    final stretta = s.width < 560;
    // aperta dal .dmg: tolto quello, l'app non ci sarebbe più
    final daSpostare = !bind.mainIsInstalled();
    // con quattro riquadri ci sta tutto, nella finestra come si apre
    final bassa = s.height <= 680 - Barra.alta;
    final lati = stretta ? 16.0 : 24.0;
    final largo = max(0.0, min(620.0, s.width - lati * 2));
    final passi = _passi;
    final mancano = passi.where((p) => !_fatto(p)).toList();
    final riapri = mancano.isEmpty && _riavvia;
    final m = gFFI.serverModel;
    final arte = TweenAnimationBuilder<double>(
        tween: Tween(end: bassa || mancano.isEmpty ? 96 : 150),
        duration: durata(context, 300),
        builder: (context, alto, _) => Arte(
            senzaId(m) ? null : trimID(m.serverId.text),
            alto: alto,
            raggio: 20,
            simbolo: bassa ? 64 : 96,
            stacco: mancano.length / passi.length,
            luce: switch (mancano.length) { 0 => 1, 1 => .65, _ => .3 }));
    final colonna =
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      arte,
      SizedBox(height: mancano.isEmpty ? 18 : 26),
      Semantics(
          header: true,
          child: Text(translate('Set up this Mac'),
              style: bricolage(34, alto: 1.08, colore: c.t))),
      const SizedBox(height: 10),
      Text(
          inDueRighe(
              translate(
                  'macOS needs your consent for these things. You give it in System Settings.'),
              inter(15),
              largo),
          style: inter(15, colore: c.t2)),
      const SizedBox(height: 12),
      if (daSpostare)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Striscia(
                icona: 'info',
                testo: translate('RustDesk is not installed yet.'),
                sotto: translate('Drag it to Applications.'),
                fondo: c.p1)),
      for (final (i, p) in passi.indexed)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _passo(c, i + 1, p, largo,
                stretta: stretta,
                fatto: !mancano.contains(p),
                primo: p == mancano.firstOrNull))
    ]);
    return ColoredBox(
        color: c.bg,
        child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
              child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(lati, stretta ? 4 : 8, lati,
                      riapri ? 10 : (stretta ? 28 : 40)),
                  child:
                      Center(child: SizedBox(width: largo, child: colonna)))),
          // sempre in vista, anche quando i passi scorrono
          if (riapri)
            Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 14),
                child: Pulsante(translate('Reopen RustDesk and finish'),
                    tono: Tono.verde,
                    alto: 50,
                    corpo: 16,
                    largo: largo,
                    vai: widget.riapri))
        ])));
  }

  Widget _passo(Colori c, int numero, Passo p, double largo,
      {required bool stretta, required bool fatto, required bool primo}) {
    final nome = translate(p.nome), attiva = translate('Turn on');
    // al testo tolgono posto il numero e il pulsante, se non va sotto
    var testo = largo - 36 - 52;
    final accanto = testo - larghezza(attiva, inter(14, peso: w600)) - 32 - 16;
    final aCapo = stretta || accanto < 200;
    if (!fatto && !aCapo) testo = accanto;
    final premi = Pulsante(attiva,
        dire: '$attiva, $nome',
        tono: primo ? Tono.verde : Tono.pannello,
        vai: () => widget.chiedi(p));
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration:
            BoxDecoration(color: c.p1, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Semantics(
                // si aggiorna da solo: chi non vede la spunta lo sente dire
                liveRegion: fatto,
                label: fatto ? '${translate('Done')}, $nome' : null,
                child: AnimatedContainer(
                    duration: durata(context, 150),
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: fatto ? Colori.v : c.p3,
                        borderRadius: BorderRadius.circular(12)),
                    child: fatto
                        ? const Icona('ok', colore: Colori.sv)
                        : Text('$numero',
                            style: inter(14, peso: w700, colore: c.t)))),
            const SizedBox(width: 16),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(nome, style: inter(15.5, peso: w600, colore: c.t)),
                  const SizedBox(height: 1),
                  Text(inDueRighe(translate(p.perche), inter(13.5), testo),
                      style: inter(13.5, colore: c.t2))
                ])),
            if (!aCapo && !fatto) ...[const SizedBox(width: 16), premi]
          ]),
          if (aCapo && !fatto)
            Padding(
                padding: const EdgeInsetsDirectional.only(start: 52, top: 16),
                child: premi)
        ]));
  }
}
