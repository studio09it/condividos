import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/models/cm_file_model.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'computer.dart';
import 'file_testi.dart' show traduciDue;
import 'menu.dart';
import 'pezzi.dart';
import 'stile.dart';

// CondividOS: di cosa è fatta la finestra di chi riceve: chi è, cosa può fare,
// la chiamata, i file che passano.

/// Il nome lo sceglie chi si collega: via gli a capo, gli spazi in fila e i
/// segni che girano la scritta (farebbero dire altro alla frase), e corto.
String nomeDi(Client c) {
  final nome = _corto(_pulito(c.name), 40);
  return nome.isEmpty ? idIntero(c.peerId) : nome;
}

String _corto(String s, int quante) {
  final lettere = s.characters;
  return lettere.length > quante ? '${lettere.take(quante).string.trim()}…' : s;
}

String _pulito(String nome) => nome
    .replaceAll(
        RegExp(
            '[\u0000-\u001f\u007f-\u009f\u061c\u200b\u200e\u200f\u2028-\u202e'
            '\u2060-\u206f\ufeff]'),
        ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Numeri, misure e indirizzi si leggono da sinistra anche dove il resto va da
/// destra.
String daSinistra(String s) => '\u2066$s\u2069';

/// Quanti sono, e «9+» oltre [massimo].
String quanti(int n, int massimo) =>
    n > massimo ? daSinistra('$massimo+') : '$n';

/// Icona e nome del tipo di collegamento, cosa vuole fare, cosa sta facendo, e
/// cosa è bene sapere prima di dire di sì.
({String icona, String tipo, String vuole, String sta, String avviso}) tipoDi(
        Client c) =>
    switch (c.type_()) {
      ClientType.remote => (
          icona: 'pc',
          tipo: translate('Screen'),
          vuole: '{} wants to see and use your computer',
          // magari guarda e basta: da qui non si può sapere
          sta: '{} is connected',
          avviso: ''
        ),
      ClientType.file => (
          icona: 'file',
          tipo: translate('Files'),
          vuole: '{} wants to open your files',
          sta: '{} is using your files',
          avviso: translate('They can see, copy and delete them.')
        ),
      ClientType.camera => (
          icona: 'cam',
          tipo: translate('Camera'),
          vuole: '{} wants to look through your camera',
          sta: '{} is looking through your camera',
          avviso: ''
        ),
      ClientType.terminal => (
          icona: 'term',
          tipo: translate('Terminal'),
          vuole: '{} wants to give commands to your computer',
          sta: '{} is giving commands to your computer',
          avviso: translate(
              'They can do anything, and you do not see what they do.')
        ),
      ClientType.portForward => (
          icona: 'tunnel',
          tipo: translate('Tunnel'),
          vuole: '{} wants to use your network',
          sta: '{} is using your network',
          avviso: traduci('From here they reach {}.', _arriva(c.portForward))
        )
    };

/// «192.168.1.20, porta 5432»: il nucleo scrive indirizzo:porta, e l'indirizzo
/// lo sceglie chi si collega.
String _arriva(String dove) {
  final i = dove.lastIndexOf(':');
  if (i < 1) return daSinistra(_corto(_pulito(dove), 60));
  final host = daSinistra(_corto(_pulito(dove.substring(0, i)), 60));
  return '$host, ${traduci('port {}', _pulito(dove.substring(i + 1)))}';
}

/// La lingua dell'app, o quella del computer se non se n'è scelta una.
String get _lingua {
  final scelta = bind.mainGetLocalOption(key: kCommConfKeyLang);
  return (scelta.isEmpty || scelta == defaultOptionLang ? localeName : scelta)
      .split(RegExp('[-_.]'))
      .first;
}

/// In mezzo a una frase. In tedesco i nomi restano maiuscoli.
String minuscolo(String s) => _lingua == 'de' ? s : s.toLowerCase();

/// «Marco, schermo».
String schedaDi(Client c) => '${nomeDi(c)}, ${minuscolo(tipoDi(c).tipo)}';

/// «4 minuti».
String quanto(int secondi) {
  final m = secondi ~/ 60;
  if (m == 0) return translate('less than a minute');
  if (m == 1) return translate('1 minute');
  if (m < 60) return traduci('{} minutes', m);
  return traduciDue('{} h # min', m ~/ 60, m % 60);
}

/// «2,4 MB», con la virgola dove si usa.
String peso(num byte) {
  const unita = ['B', 'KB', 'MB', 'GB', 'TB'];
  var n = byte.toDouble(), u = 0;
  while (n >= 1000 && u < unita.length - 1) {
    n /= 1024;
    u++;
  }
  final cifre = NumberFormat(
      '0.#',
      Intl.verifiedLocale(_lingua, NumberFormat.localeExists,
          onFailure: (_) => 'en'));
  return daSinistra('${cifre.format(n)}\u00a0${unita[u]}');
}

/// Il disegno dell'altro computer con l'iniziale di chi si collega, o la sua
/// immagine se ne ha una; [spento] se non c'è più.
class Volto extends StatelessWidget {
  const Volto(this.chi, {Key? key, this.alto = 134, this.spento = false})
      : super(key: key);
  final Client chi;
  final double alto;
  final bool spento;

  @override
  Widget build(BuildContext context) {
    final grande = alto > 120, lato = grande ? 64.0 : 56.0;
    final nome = _pulito(chi.name);
    final iniziale = Container(
        width: lato,
        height: lato,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: const Color(0xFF0B0D12),
            borderRadius: BorderRadius.circular(grande ? 20 : 18)),
        child: Text(nome.isEmpty ? '?' : nome.characters.first.toUpperCase(),
            style: bricolage(grande ? 30 : 26,
                alto: 1, stretto: 0, colore: const Color(0xFFF3F0EA))));
    return ExcludeSemantics(
        child: AnimatedContainer(
            duration: durata(context, 200),
            curve: Curves.easeOut,
            height: alto,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            clipBehavior: Clip.hardEdge,
            decoration: const BoxDecoration(),
            child: Stack(children: [
              Positioned.fill(
                  child: Schermo(spento ? null : chi.peerId,
                      raggio: 20, largo: true)),
              PositionedDirectional(
                  start: 18,
                  bottom: grande ? 16 : 14,
                  child: buildAvatarWidget(
                          avatar: chi.avatar,
                          size: lato,
                          borderRadius: grande ? 20 : 18,
                          fallback: iniziale) ??
                      iniziale)
            ])));
  }
}

/// In fondo a quello che scorre, il testo si spegne piano; se c'è altro lo dice
/// anche la barra, che qui non sparisce.
class Sfuma extends StatelessWidget {
  const Sfuma(this.figlio, {Key? key}) : super(key: key);
  final Widget figlio;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
      behavior: const _Sfumato(),
      child: ScrollbarTheme(
          data: ScrollbarTheme.of(context)
              .copyWith(thumbVisibility: const MaterialStatePropertyAll(true)),
          child: figlio));
}

/// La maschera sta sotto la barra, che resta intera.
class _Sfumato extends MaterialScrollBehavior {
  const _Sfumato();

  @override
  Widget buildScrollbar(
          BuildContext context, Widget child, ScrollableDetails details) =>
      super.buildScrollbar(
          context,
          AnimatedBuilder(
              animation: details.controller!,
              builder: (_, __) => ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) {
                    // solo quello che resta sotto: alla fine niente. Si chiede
                    // qui, quando le misure ci sono già
                    final resta = details.controller!.position.extentAfter;
                    return LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black,
                          Colors.black,
                          resta > 0 ? Colors.transparent : Colors.black
                        ],
                        stops: [
                          0,
                          max(0, 1 - min(30, resta) / max(1, r.height)),
                          1
                        ]).createShader(r);
                  },
                  child: child)),
          details);
}

/// Icona, testo e qualcosa in fondo.
class RigaEntrata extends StatelessWidget {
  const RigaEntrata(this.icona, this.testo,
      {Key? key, this.sotto = '', this.coda, this.alto = 46})
      : super(key: key);
  final String icona, testo, sotto;
  final Widget? coda;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return ConstrainedBox(
        constraints: BoxConstraints(minHeight: alto),
        child: Padding(
            padding: EdgeInsets.symmetric(vertical: sotto.isEmpty ? 4 : 9),
            child: Row(
                crossAxisAlignment: sotto.isEmpty
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  Icona(icona, colore: c.t),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(testo, style: inter(14, colore: c.t)),
                        if (sotto.isNotEmpty)
                          Text(sotto,
                              style: inter(12.5, alto: 1.35, colore: c.t2))
                      ])),
                  if (coda != null) ...[const SizedBox(width: 12), coda!]
                ])));
  }
}

/// Un permesso: come si chiama qui e nel nucleo, e com'è adesso.
typedef Permesso = ({String nome, String icona, String chiave, bool si});

/// Quello che [c] può fare. Chi apre i file, i comandi o la rete non ha
/// permessi da cambiare: può fare quello e basta.
List<Permesso> permessiDi(Client c) {
  Permesso uno(String nome, String icona, String chiave, bool si) =>
      (nome: translate(nome), icona: icona, chiave: chiave, si: si);
  final audio = uno('Audio', 'suono', 'audio', c.audio);
  final registra = uno('Recording', 'rec', 'recording', c.recording);
  return switch (c.type_()) {
    ClientType.camera => [audio, registra],
    ClientType.remote => [
        uno('Mouse and keyboard', 'mouse', 'keyboard', c.keyboard),
        uno('Copy and paste', 'appunti', 'clipboard', c.clipboard),
        audio,
        uno('Copy and paste files', 'file', 'file', c.file),
        uno('Reboot', 'spegni', 'restart', c.restart),
        registra,
        // solo Windows sa farlo
        if (isWindows)
          uno('Block your mouse and keyboard', 'lucchetto', 'block_input',
              c.blockInput),
        if (bind.mainSupportedPrivacyModeImpls() != '[]')
          uno('Black out your screen', 'occhio', 'privacy_mode', c.privacyMode)
      ],
    _ => const []
  };
}

void _permetti(Client c, String chiave, bool si) {
  bind.cmSwitchPermission(connId: c.id, name: chiave, enabled: si);
  switch (chiave) {
    case 'keyboard':
      c.keyboard = si;
    case 'clipboard':
      c.clipboard = si;
    case 'audio':
      c.audio = si;
    case 'file':
      c.file = si;
    case 'restart':
      c.restart = si;
    case 'recording':
      c.recording = si;
    case 'block_input':
      c.blockInput = si;
    case 'privacy_mode':
      c.privacyMode = si;
  }
}

/// I permessi di [c] in una riga.
String riassunto(Client c) {
  final tutti = permessiDi(c);
  final si = tutti.where((p) => p.si), no = tutti.where((p) => !p.si);
  if (no.isEmpty) {
    return translate(c.type_() == ClientType.camera
        ? 'Audio and recording'
        : 'Everything: use mouse and keyboard, copy files, record, restart '
            'and more');
  }
  if (si.isEmpty) return translate('Only watch');
  final pochi = si.length * 2 <= tutti.length;
  return traduci(pochi ? 'Only: {}' : 'Everything except: {}',
      (pochi ? si : no).map((p) => minuscolo(p.nome)).join(', '));
}

/// Gli interruttori dei permessi: valgono subito. Chi ha preparato l'app può
/// averli bloccati: allora si vedono e basta.
class Permessi extends StatelessWidget {
  const Permessi(this.chi, {Key? key, required this.cambiati})
      : super(key: key);
  final Client chi;
  final VoidCallback cambiati;

  @override
  Widget build(BuildContext context) {
    final si =
        bind.mainGetBuildinOption(key: kOptionEnablePermChangeInAcceptWindow) !=
            'N';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final p in permessiDi(chi))
        RigaEntrata(p.icona, p.nome,
            coda: Interruttore(p.si,
                dire: p.nome,
                vai: !si
                    ? null
                    : () => checkClickTime(chi.id, () {
                          _permetti(chi, p.chiave, !p.si);
                          cambiati();
                        })))
    ]);
  }
}

/// La chiamata: chi chiama, o quella in corso con il microfono da usare.
class Chiamata extends StatelessWidget {
  const Chiamata(this.chi, {Key? key}) : super(key: key);
  final Client chi;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), arriva = chi.incomingVoiceCall;
    Pulsante uno(String testo, Tono tono, VoidCallback vai, {Color? fondo}) =>
        Pulsante(translate(testo),
            tono: tono,
            fondo: fondo,
            alto: 34,
            lati: const EdgeInsets.symmetric(horizontal: 13),
            vai: () => checkClickTime(chi.id, vai));
    void rispondi(bool si) =>
        bind.cmHandleIncomingVoiceCall(id: chi.id, accept: si);
    final pulsanti = arriva
        ? [
            uno('Answer', Tono.verde, () => rispondi(true)),
            uno('No', Tono.pannello, () => rispondi(false), fondo: c.p1)
          ]
        : [uno('Hang up', Tono.rosso, () => bind.cmCloseVoiceCall(id: chi.id))];
    final testo = arriva
        ? traduci('{} is calling you', nomeDi(chi))
        : translate('On a call');
    final stile = inter(14, peso: w600, colore: c.t);
    final scritta = Row(children: [
      Icona('tel', lato: 18, colore: c.vt),
      const SizedBox(width: 9),
      Expanded(child: Text(testo, style: stile))
    ]);
    return Semantics(
        liveRegion: true,
        container: true,
        child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(13, 9, 9, 9),
            decoration: BoxDecoration(
                color: c.p3, borderRadius: BorderRadius.circular(14)),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(builder: (context, spazio) {
                    // i pulsanti accanto alla scritta se le resta posto per una
                    // parola lunga, se no sotto
                    final larghi = pulsanti.fold(
                        0.0,
                        (a, p) =>
                            a + 34 + larghezza(p.testo, inter(14, peso: w600)));
                    final resta = spazio.maxWidth - 27 - larghi;
                    final parola = testo
                        .split(' ')
                        .map((p) => larghezza(p, stile))
                        .fold(0.0, max);
                    if (resta >= max(90, parola)) {
                      return Row(children: [
                        Expanded(child: scritta),
                        for (final p in pulsanti) ...[
                          const SizedBox(width: 8),
                          p
                        ]
                      ]);
                    }
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          scritta,
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 8, children: pulsanti)
                        ]);
                  }),
                  if (!arriva) ...[
                    const SizedBox(height: 8),
                    _Microfono(chi.id)
                  ]
                ])));
  }
}

class _Microfono extends StatefulWidget {
  const _Microfono(this.id);
  final int id;

  @override
  State<_Microfono> createState() => _MicrofonoState();
}

class _MicrofonoState extends State<_Microfono> {
  List<String>? _tutti;
  var _scelto = '';

  @override
  void initState() {
    super.initState();
    _leggi();
  }

  Future<void> _leggi() async {
    final info = await AudioInput.getDevicesInfo(true, true);
    if (!mounted) return;
    setState(() {
      _tutti = info['devices'] as List<String>;
      _scelto = info['current'] as String;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), tutti = _tutti;
    if (tutti != null && tutti.isEmpty) {
      return Padding(
          padding: const EdgeInsetsDirectional.only(end: 4, bottom: 2),
          child: Text(translate('no_audio_input_device_tip'),
              style: inter(13, colore: c.t2)));
    }
    return Tendina<String>([for (final d in tutti ?? <String>[]) (d, d)],
        dire: translate('Microphone'),
        scelto: _scelto,
        altrimenti: _scelto,
        alto: 34,
        intera: true,
        fondo: c.p1,
        vai: (d) => checkClickTime(widget.id, () async {
              await AudioInput.setDevice(d, true, true);
              if (mounted) setState(() => _scelto = d);
            }));
  }
}

/// Quello che [chi] sta facendo con i file, dal più recente.
class Registro extends StatelessWidget {
  const Registro(this.chi, {Key? key}) : super(key: key);
  final Client chi;

  @override
  Widget build(BuildContext context) => Obx(() {
        final voci = gFFI.cmFileModel.currentJobTable.reversed.toList();
        if (voci.isEmpty && chi.disconnected) return const SizedBox();
        return voci.isEmpty
            ? Align(
                alignment: AlignmentDirectional.topStart,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                    child: Text(translate('No transfers in progress'),
                        style: inter(14, colore: Colori.di(context).t2))))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
                itemCount: voci.length,
                itemBuilder: (context, i) =>
                    _RigaFile(voci[i], nomeDi(chi), chi.disconnected));
      });
}

class _RigaFile extends StatelessWidget {
  const _RigaFile(this.f, this.nome, this.via);
  final CmFileLog f;
  final String nome;

  /// Chi lo stava facendo non è più collegato.
  final bool via;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    // «percorso -> nome nuovo»
    final i = f.fileName.lastIndexOf(' -> ');
    final cambiato = f.action == CmFileAction.rename && i > 0;
    final percorso = cambiato ? f.fileName.substring(0, i) : f.fileName;
    final vecchio = percorso
        .split(RegExp(r'[/\\]'))
        .lastWhere((p) => p.isNotEmpty, orElse: () => percorso);
    final titolo = cambiato ? f.fileName.substring(i + 4) : vecchio;
    final qui = f.action == CmFileAction.localToRemote;
    final (icona, fatto) = switch (f.action) {
      CmFileAction.localToRemote => ('scende', 'Sent by {}'),
      CmFileAction.remoteToLocal => ('su', 'Copied by {}'),
      CmFileAction.remove => ('cestino', 'Deleted by {}'),
      CmFileAction.createDir => ('cartella', 'Folder created by {}'),
      CmFileAction.rename => ('matita', 'Renamed by {}'),
      CmFileAction.none => ('file', '')
    };
    final intero = f.totalSize > 0 ? peso(f.totalSize) : '';
    var sotto = '', ancora = '';
    var male = false;
    if (!f.isTransfer()) {
      sotto = fatto.isEmpty ? '' : traduci(fatto, nome);
      if (cambiato) ancora = traduci('It was called {}', vecchio);
    } else if (f.state == JobState.inProgress) {
      final parte = f.totalSize > 0 ? f.finishedSize / f.totalSize : null;
      sotto = [
        if (via)
          translate('Not finished')
        else
          traduci(qui ? '{} is sending it' : '{} is copying it', nome),
        if (parte != null) '${(parte * 100).floor()}%',
        if (via) intero
      ].where((t) => t.isNotEmpty).join(', ');
      if (!via) {
        ancora = [intero, if (f.speed > 0) '${peso(f.speed)}/s']
            .where((t) => t.isNotEmpty)
            .join(', ');
      }
    } else if (f.state == JobState.done && f.err.isEmpty) {
      sotto = [traduci(fatto, nome), if (intero.isNotEmpty) intero].join(', ');
    } else {
      male = f.state == JobState.error;
      if (male) {
        sotto =
            [f.display(), if (f.err.isNotEmpty) translate(f.err)].join(': ');
        ancora = intero;
      } else {
        sotto = [f.display(), if (intero.isNotEmpty) intero].join(', ');
      }
    }
    final piccolo = inter(12.5, alto: 1.35, colore: c.t2);
    return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Icona(icona, colore: c.t),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Aiuto(
                        f.fileName,
                        Text(titolo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: inter(14, peso: w600, colore: c.t))),
                    if (sotto.isNotEmpty)
                      Text(sotto,
                          style: male
                              ? piccolo.copyWith(color: c.rosso)
                              : piccolo),
                    if (ancora.isNotEmpty) Text(ancora, style: piccolo)
                  ]))
            ])));
  }
}
