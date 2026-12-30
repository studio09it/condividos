import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import 'finestrelle.dart';
import 'impostazioni.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: i tunnel (una porta di questo computer che arriva all'altro o
// alla sua rete) e Desktop remoto, che è un tunnel aperto da solo.

/// Porta di questo computer, indirizzo e porta dove arriva.
typedef _Aperto = (int, String, int);

/// I tunnel verso un computer, e il modulo per aggiungerne.
class Tunnel extends StatefulWidget {
  const Tunnel(this.ffi, {Key? key}) : super(key: key);
  final FFI ffi;

  @override
  State<Tunnel> createState() => _TunnelState();
}

class _TunnelState extends State<Tunnel> {
  // porta locale, indirizzo remoto, porta remota
  final _testi = List.generate(3, (_) => TextEditingController());
  final _fuochi = List.generate(3, (_) => FocusNode());
  late List<_Aperto> _aperti = _leggi();
  Errore? _errore;

  /// Le porte dei tunnel tolti da qui. Chi li stava usando può tenerle occupate
  /// ancora un po', ma il nucleo le riapre lo stesso.
  final _tolte = <int>{};

  /// Se ne è aggiunto uno meno di mezzo secondo fa.
  Timer? _appena;

  @override
  void dispose() {
    _appena?.cancel();
    for (final t in _testi) {
      t.dispose();
    }
    for (final f in _fuochi) {
      f.dispose();
    }
    super.dispose();
  }

  List<_Aperto> _leggi() => [
        for (final t in jsonDecode(
                bind.mainGetPeerSync(id: widget.ffi.id))['port_forwards'] ??
            const [])
          (t[0] as int, t[1] as String, t[2] as int)
      ];

  Future<void> _aggiungi() async {
    // il secondo clic di un doppio clic troverebbe i campi già vuoti
    if (_appena?.isActive ?? false) return;
    final qui = int.tryParse(_testi[0].text), la = int.tryParse(_testi[2].text);
    if (qui == null || la == null) {
      return _sbagliato(qui == null ? 0 : 2, translate('Type both ports'));
    }
    if (max(qui, la) > 65535) {
      return _sbagliato(
          qui > 65535 ? 0 : 2, translate('The port goes up to 65535'));
    }
    if (_aperti.any((t) => t.$1 == qui)) {
      return _sbagliato(0, traduci('Port {} is already in the list', qui));
    }
    if (!_tolte.contains(qui) && !await _libera(qui)) {
      return _sbagliato(
          0,
          traduci(
              'Port {} is not free on this computer: choose another one', qui));
    }
    final indirizzo = _testi[1].text.trim();
    await bind.sessionAddPortForward(
        sessionId: widget.ffi.sessionId,
        localPort: qui,
        remoteHost: indirizzo.isEmpty ? 'localhost' : indirizzo,
        remotePort: la);
    if (!mounted) return;
    for (final t in _testi) {
      t.clear();
    }
    _appena = Timer(const Duration(milliseconds: 500), () {});
    setState(() {
      _errore = null;
      _aperti = _leggi();
    });
    _fuochi[0].requestFocus();
  }

  void _sbagliato(int campo, String testo) {
    if (!mounted) return;
    setState(() => _errore = (campo, testo));
    _fuochi[campo].requestFocus();
  }

  Future<void> _togli(int porta) async {
    await bind.sessionRemovePortForward(
        sessionId: widget.ffi.sessionId, localPort: porta);
    _tolte.add(porta);
    if (mounted) setState(() => _aperti = _leggi());
  }

  @override
  Widget build(BuildContext context) => _Pagina(
      titolo: translate('Tunnels'),
      spiega: translate(
          'What you open below reaches the other computer or its network.'),
      ascolta: _aperti.isEmpty ? '' : translate('not_close_tcp_tip'),
      pezzi: (largo) => [
            if (_aperti.isNotEmpty) ...[
              const SizedBox(height: 26),
              RiquadroImp(SezioneImp('', [
                for (final t in _aperti)
                  Imp.pezzo('${t.$1}', (c, _) => _riga(c, t))
              ])),
              const SizedBox(height: 14)
            ] else
              const SizedBox(height: 26),
            ..._modulo(largo)
          ]);

  Widget _riga(BuildContext context, _Aperto t) {
    final c = Colori.di(context);
    final (qui, dove, la) = t;
    final indirizzo = 'localhost:$qui';
    return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(indirizzo,
                        textDirection: TextDirection.ltr,
                        style: MyTheme.mono.copyWith(
                            fontSize: 16,
                            height: 1.5,
                            fontWeight: w600,
                            color: c.t)),
                    Text(
                        dove == 'localhost'
                            ? traduci('port {} of the other computer', la)
                            : traduci('reaches {}',
                                '$dove, ${traduci('port {}', la)}'),
                        style: inter(13, colore: c.t2))
                  ])),
              const SizedBox(width: 18),
              Pulsante(translate('Copy'),
                  alto: 36, dire: '${translate('Copy')} $indirizzo', vai: () {
                Clipboard.setData(ClipboardData(text: indirizzo));
                dici(traduci('Copied: {}', indirizzo));
              }),
              const SizedBox(width: 18),
              PulsanteIcona('x',
                  grande: 17,
                  dire: translate('Remove this tunnel'),
                  vai: () => _togli(qui))
            ])));
  }

  List<Widget> _modulo(double largo) {
    Widget campo(int i, String nome, String esempio) => CampoTesto(
        Campo(nome,
            esempio: esempio,
            // un numero non comincia con lo zero: la porta 0 non esiste
            formati: i == 1
                ? const []
                : [
                    FilteringTextInputFormatter.digitsOnly,
                    FilteringTextInputFormatter.deny(RegExp('^0+'))
                  ],
            massimo: i == 1 ? null : 5,
            verso: TextDirection.ltr,
            testo: _testi[i],
            fuoco: _fuochi[i]),
        sbagliato: _errore?.$1 == i,
        invio: _aggiungi);
    final nomi = [
      translate('Local Port'),
      translate('Remote address'),
      translate('Remote Port')
    ];
    final locale = campo(0, nomi[0], '8080'),
        indirizzo = campo(1, nomi[1], 'localhost'),
        remota = campo(2, nomi[2], '80'),
        aggiungi = Pulsante(translate('Add'),
            tono: Tono.verde, alto: 48, vai: _aggiungi);
    const spazio = SizedBox(width: 10, height: 10);
    Widget riga(List<Widget> pezzi) =>
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: pezzi);
    // riguarda sempre una porta: sta sotto la riga dove sono
    final sbaglio = [
      if (_errore != null) ...[const SizedBox(height: 10), Sbaglio(_errore!.$2)]
    ];
    // tutto in una riga solo se i nomi dei campi non vanno a capo
    final nome = inter(14, peso: w600);
    final porta = (largo -
            3 * 10 -
            2 * 16 -
            larghezza(translate('Add'), nome).ceilToDouble()) /
        3.7;
    if (porta >=
        max(108, max(larghezza(nomi[0], nome), larghezza(nomi[2], nome)))) {
      return [
        riga([
          Expanded(flex: 10, child: locale),
          spazio,
          Expanded(flex: 17, child: indirizzo),
          spazio,
          Expanded(flex: 10, child: remota),
          spazio,
          aggiungi
        ]),
        ...sbaglio
      ];
    }
    return [
      riga([Expanded(child: locale), spazio, Expanded(child: remota)]),
      ...sbaglio,
      spazio,
      riga([Expanded(child: indirizzo), spazio, aggiungi])
    ];
  }
}

/// Se il nucleo potrà ascoltare su [porta]. Lui lo scoprirebbe solo con il
/// tunnel già nell'elenco, e risponde con l'errore del sistema, in inglese.
Future<bool> _libera(int porta) async {
  try {
    await (await ServerSocket.bind(InternetAddress.loopbackIPv4, porta))
        .close();
    return true;
  } on SocketException {
    return false;
  }
}

/// Desktop remoto (solo Windows): lo apre il nucleo appena è pronto, da qui si
/// riapre.
class DesktopRemoto extends StatelessWidget {
  const DesktopRemoto(this.ffi, {Key? key}) : super(key: key);
  final FFI ffi;

  @override
  Widget build(BuildContext context) {
    final porta =
        int.tryParse(bind.mainGetPeerOptionSync(id: ffi.id, key: 'rdp_port')) ??
            3389;
    final apri = translate('Open Remote Desktop');
    return _Pagina(
        titolo: translate('Remote Desktop'),
        spiega: translate(
            'It opens by itself in another window, already connected to the other computer.'),
        ascolta:
            translate('Keep this window open while you use Remote Desktop.'),
        pezzi: (_) => [
              const SizedBox(height: 26),
              RiquadroImp(SezioneImp('', [
                Imp(translate('If you close it, open it again from here'),
                    sotto: traduci('port {} of the other computer', porta),
                    serve:
                        larghezza(apri, inter(14, peso: w600)).ceilToDouble() +
                            32,
                    comandi: (_) => [
                          Pulsante(apri,
                              tono: Tono.verde,
                              vai: () =>
                                  bind.sessionNewRdp(sessionId: ffi.sessionId))
                        ])
              ]))
            ]);
  }
}

/// Titolo, a cosa serve e il resto, che scorre; in fondo, finché si ascolta,
/// perché la finestra deve restare aperta ([ascolta]).
class _Pagina extends StatelessWidget {
  const _Pagina(
      {required this.titolo,
      required this.spiega,
      required this.ascolta,
      required this.pezzi});
  final String titolo, spiega, ascolta;
  final List<Widget> Function(double largo) pezzi;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    // i messaggi stanno sopra la riga in fondo, che c'è quando c'è da copiare;
    // sempre: tornando su una scheda la pagina non si ridisegna
    sottoMessaggi = 72;
    return LayoutBuilder(builder: (context, spazio) {
      final stretta = spazio.maxWidth < 760;
      final lati = spazio.maxWidth < 860 ? 16.0 : 32.0;
      final largo = min(700.0, spazio.maxWidth - 2 * lati);
      Widget colonna(Widget figlio) => Center(
          heightFactor: 1,
          child: SizedBox(width: max(0, largo), child: figlio));
      return Column(children: [
        Expanded(
            child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    lati, stretta ? 4 : 8, lati, stretta ? 40 : 48),
                child: colonna(Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 14),
                      Semantics(
                          header: true,
                          child: Text(titolo,
                              style: bricolage(26, alto: 1.2, colore: c.t))),
                      const SizedBox(height: 6),
                      Text(inDueRighe(spiega, inter(15), largo),
                          style: inter(15, colore: c.t2)),
                      ...pezzi(largo)
                    ])))),
        if (ascolta.isNotEmpty)
          Padding(
              padding: EdgeInsets.fromLTRB(lati, 12, lati, stretta ? 14 : 16),
              child: colonna(Row(children: [
                const Pallino(Colori.v, lato: 10),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(
                        inDueRighe('${translate('Listening ...')} $ascolta',
                            inter(14), largo - 20),
                        style: inter(14, colore: c.t)))
              ])))
      ]);
    });
  }
}
