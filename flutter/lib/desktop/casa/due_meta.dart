import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';

import 'forme.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: le due metà in cima alla finestra principale. A sinistra questo
// computer (ID e password da dare a chi aiuta), a destra quello da raggiungere.

/// Come sta il collegamento di questo computer alla rete.
enum Rete { pronto, nonPronto, collegamento, spento, internet }

/// L'ID non è ancora arrivato.
bool senzaId(ServerModel m) =>
    m.serverId.text.isEmpty || m.serverId.text == translate('Generating ...');

/// Si entra anche con la password usa e getta, quella mostrata qui.
bool conMonouso(ServerModel m) =>
    m.approveMode != 'click' && m.verificationMethod != kUsePermanentPassword;

/// Trattino o "Generazione ...": il servizio non ha ancora dato la password.
bool senzaPassword(ServerModel m) {
  final p = m.serverPasswd.text;
  return p.isEmpty || p == '-' || p == translate('Generating ...');
}

class DueMeta extends StatelessWidget {
  const DueMeta(
      {Key? key,
      required this.finestra,
      required this.rete,
      required this.permessi,
      required this.fissa,
      required this.fuori,
      required this.campo,
      required this.fuoco,
      required this.invita,
      required this.scegliPassword,
      required this.riaccendi,
      required this.vai,
      required this.modi,
      required this.accedi,
      required this.crea})
      : super(key: key);

  /// Larghezza della finestra: è quella a decidere la disposizione.
  final double finestra;
  final Rete rete;

  /// Apre i permessi del Mac, se ne mancano.
  final VoidCallback? permessi;

  /// C'è una password fissa: si può accettare solo quella e non averla scelta.
  final bool fissa;

  /// Nessun account: per collegarsi agli altri il server lo chiede.
  final bool fuori;
  final TextEditingController campo;
  final FocusNode fuoco;
  final VoidCallback invita, riaccendi, vai, accedi, crea;

  /// Apre la pagina della password; null se le impostazioni sono bloccate.
  final VoidCallback? scegliPassword;

  /// Gli altri modi di collegarsi, sotto il loro pulsante.
  final void Function(Rect) modi;

  @override
  Widget build(BuildContext context) {
    final m = gFFI.serverModel;
    return AnimatedBuilder(
        animation: Listenable.merge([m, m.serverId, m.serverPasswd]),
        builder: (context, _) => LayoutBuilder(
            builder: (context, spazio) =>
                _disponi(context, m, spazio.maxWidth)));
  }

  Widget _disponi(BuildContext context, ServerModel m, double w) {
    final c = Colori.di(context);
    final gruppi =
        senzaId(m) ? const <String>[] : m.serverId.text.trim().split(' ');
    final stile = _id(100);
    final idUno = gruppi.isEmpty
        ? 4.2 // il posto di un ID di nove cifre
        : (gruppi.fold(0.0, (x, g) => x + larghezza(g, stile)) +
                20 * (gruppi.length - 1)) /
            100;
    final riga = _RigaPassword(this, m);
    final meta = Meta(w, finestra, idUno, riga.pezzi);
    final (:grande, :media) = (grande: meta.grande, media: meta.media);
    final lato = grande ? 27.0 : (media ? 23.0 : 19.0);
    final aCapo = meta.riga == RigaPassword.dueRighe;

    Widget posto(int i, EdgeInsetsDirectional margini, Widget figlio) {
      final r = meta.riquadri[i];
      return PositionedDirectional(
          start: r.left,
          top: r.top,
          width: r.width,
          height: r.height,
          child: Padding(padding: margini, child: figlio));
    }

    return SizedBox(
        height: meta.altezza,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
              child: CustomPaint(painter: _Fondo(meta, c, daDestra(context)))),
          posto(
              0,
              EdgeInsetsDirectional.only(
                  start: lato, top: grande ? 19 : (media ? 17 : 16), end: 12),
              _questo(context, c, gruppi, meta)),
          posto(
              1,
              EdgeInsetsDirectional.only(
                  start: lato,
                  end: grande ? 14 : (media ? 12 : 9),
                  bottom: grande ? 14 : (media ? 12 : 9)),
              riga.costruisci(context, c, meta)),
          posto(
              2,
              grande
                  ? const EdgeInsetsDirectional.only(
                      start: 78, end: 24, top: 26)
                  : media
                      ? const EdgeInsetsDirectional.only(
                          start: 70, end: 18, top: 19)
                      : EdgeInsetsDirectional.only(
                          start: finestra < 480 ? 22 : 26, end: 12, top: 20),
              _titolo(context, c, meta)),
          posto(
              3,
              media
                  ? EdgeInsetsDirectional.only(
                      end: grande ? 18 : 14,
                      top: 4,
                      bottom: aCapo ? (grande ? 14 : 11) : 0)
                  // il pannello scuro comincia 8 più sotto: 9 sopra e 9 sotto
                  : const EdgeInsetsDirectional.only(
                      start: 12, end: 12, top: 17),
              Align(
                  alignment: media
                      ? (aCapo ? Alignment.bottomCenter : Alignment.center)
                      : Alignment.topCenter,
                  child: _Campo(this)))
        ]));
  }

  static TextStyle _id(double corpo) =>
      bricolage(corpo, alto: .86, stretto: -.025);

  /// ID e stato della rete.
  Widget _questo(
      BuildContext context, Colori c, List<String> gruppi, Meta meta) {
    final (stato, colore) = switch (rete) {
      Rete.pronto => ('Ready', c.mv),
      Rete.nonPronto => ('Not ready yet', c.ma),
      Rete.collegamento => ('Connecting to the network', c.ma),
      Rete.spento => ('Access is off', c.mt2),
      Rete.internet => ('You are offline', c.mr)
    };
    final etichetta = inter(13, peso: w600, colore: c.mt2);
    final testo = translate(stato);
    final corto = translate('Your ID');
    final lungo = translate('Your ID, for whoever helps you');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, spazio) {
        final ciSta = rete == Rete.pronto &&
            larghezza(lungo, etichetta) + larghezza(testo, etichetta) + 24 <=
                spazio.maxWidth;
        final premi = rete == Rete.nonPronto ? permessi : null;
        final Widget come = Row(mainAxisSize: MainAxisSize.min, children: [
          Batte(attivo: rete == Rete.collegamento, figlio: Pallino(colore)),
          const SizedBox(width: 6),
          Flexible(
              child: Semantics(
                  liveRegion: true,
                  child: Text(testo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: etichetta.copyWith(
                          color: colore,
                          decoration:
                              premi == null ? null : TextDecoration.underline,
                          decorationColor: colore))))
        ]);
        return Row(children: [
          Text(ciSta ? lungo : corto, maxLines: 1, style: etichetta),
          const SizedBox(width: 10),
          Flexible(
              child: premi == null
                  ? come
                  // l'avviso in cima può essere un altro: ai permessi si arriva
                  // sempre da qui
                  : Tocco(
                      vai: premi,
                      aiuto: translate('mac-permission-status-tip'),
                      raggio: 6,
                      coloreFuoco: c.mv,
                      figlio: (_, __, ___) => come))
        ]);
      }),
      const SizedBox(height: 9),
      if (gruppi.isEmpty)
        Semantics(
            label: translate('Preparing…'),
            child: SizedBox(
                height: meta.corpoId * .86,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                        width: meta.corpoId * 1.25,
                        height: meta.corpoId * .62,
                        margin: EdgeInsetsDirectional.only(
                            end: i == 2 ? 0 : meta.corpoId * .2),
                        decoration: BoxDecoration(
                            color: c.mp,
                            borderRadius:
                                BorderRadius.circular(meta.corpoId * .1)))
                ])))
      else
        Transform.translate(
            offset: Offset(meta.corpoId * (daDestra(context) ? .03 : -.03), 0),
            child: Tocco(
                vai: () => _copia(gruppi.join(' '), 'ID copied'),
                dire: '${translate('Copy your ID')}, ${gruppi.join(' ')}',
                aiuto: translate('Copy your ID'),
                raggio: 10,
                coloreFuoco: c.mv,
                figlio: (context, _, __) => Row(
                        mainAxisSize: MainAxisSize.min,
                        // le cifre si leggono sempre da sinistra
                        textDirection: TextDirection.ltr,
                        children: [
                          for (final (i, g) in gruppi.indexed)
                            Padding(
                                padding: EdgeInsets.only(
                                    left: i == 0 ? 0 : meta.corpoId * .2),
                                child: Text(g,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: _id(meta.corpoId)
                                        .copyWith(color: c.mt)))
                        ])))
    ]);
  }

  Widget _titolo(BuildContext context, Colori c, Meta meta) {
    if (!meta.media) {
      return Align(
          alignment: AlignmentDirectional.topStart,
          child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                  header: true,
                  child: Text(translate('Get connected'),
                      style:
                          bricolage(finestra < 480 ? 18 : 20, colore: c.t)))));
    }
    return LayoutBuilder(builder: (context, spazio) {
      final corpo = !meta.grande ? 22.0 : (finestra < 980 ? 25.0 : 28.0);
      final stile = bricolage(corpo, colore: c.t);
      final titolo = translate('Connect to another computer');
      final unaRiga = larghezza(titolo, stile) <= spazio.maxWidth;
      final spiega = inter(13.5, colore: c.t2);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
            header: true,
            child: Text(inDueRighe(titolo, stile, spazio.maxWidth),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: stile)),
        // la spiegazione c'è solo dove ci sta tutta
        if (meta.grande && unaRiga && meta.riquadri[2].height >= 112) ...[
          const SizedBox(height: 8),
          ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                  inDueRighe(
                      fuori
                          ? translate(
                              'It is free: {${gFFI.userModel.minutiFree.value}} minutes a day to use another computer from here.')
                          : translate(
                              'Ask whoever is using it for the ID and password, or pick a computer below.'),
                      spiega,
                      min(340, spazio.maxWidth)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: spiega))
        ]
      ]);
    });
  }

  static void _copia(String testo, String detto) {
    Clipboard.setData(ClipboardData(text: testo));
    dici(translate(detto));
  }
}

class _Fondo extends CustomPainter {
  const _Fondo(this.meta, this.c, this.specchio);
  final Meta meta;
  final Colori c;
  final bool specchio;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (forma, colore) in [(meta.mio, c.mio), (meta.altro, c.p2)]) {
      canvas.drawPath(specchio ? specchiata(forma, size.width) : forma,
          Paint()..color = colore);
    }
  }

  @override
  bool shouldRepaint(_Fondo prima) => prima.meta != meta || prima.c != c;
}

/// La riga sotto l'ID: come si entra in questo computer, e il pulsante per
/// mandare l'invito a chi aiuta.
class _RigaPassword {
  _RigaPassword(this.d, this.m) {
    final spento = d.rete == Rete.spento;
    final attesa =
        !spento && (senzaId(m) || (conMonouso(m) && senzaPassword(m)));
    if (spento) {
      frase = 'Nobody can access this computer';
      _taglio('Turn back on', 'Turn back on', d.riaccendi);
    } else if (m.approveMode == 'click') {
      frase = 'You accept each request';
      _taglio('Copy invite', 'Invite', d.invita,
          aiuto: 'Copy the invite with ID and link');
    } else if (attesa) {
      sopra = 'Password';
      testo = translate('Being prepared');
      _taglio('Copy ID', 'Copy ID',
          () => DueMeta._copia(m.serverId.text, 'ID copied'));
    } else if (conMonouso(m)) {
      sopra = 'Password';
      testo = m.serverPasswd.text;
      mono = true;
      nuova = true;
      matita = d.scegliPassword == null ? null : 'Choose your own password';
      _taglio('Copy invite', 'Invite', d.invita,
          aiuto: 'Copy the invite with ID and password');
    } else {
      sopra = 'Permanent password';
      testo = d.fissa ? '••••••••' : translate('Not chosen yet');
      mono = d.fissa;
      matita = d.scegliPassword == null
          ? null
          : d.fissa
              ? 'Change Password'
              : 'Choose your own password';
      _taglio('Copy invite', 'Invite', d.invita,
          aiuto: 'Copy the invite with ID and link');
    }
  }

  final DueMeta d;
  final ServerModel m;

  /// Una frase al posto della password, oppure etichetta e testo.
  String? frase, sopra, matita, aiuto;
  String testo = '', lungo = '', corto = '';
  bool mono = false, nuova = false;
  late final VoidCallback? vai;

  void _taglio(String lungo, String corto, VoidCallback vai, {String? aiuto}) {
    this.lungo = translate(lungo);
    this.corto = translate(corto);
    this.aiuto = aiuto;
    // finché non c'è un ID non c'è niente da copiare
    this.vai = d.rete != Rete.spento && senzaId(m) ? null : vai;
  }

  static TextStyle get _scritta => inter(14, peso: w600);
  static double _largo(String t, double agio) =>
      (larghezza(t, _scritta) + agio).ceilToDouble();
  double get _lungo => _largo(lungo, 54);
  double get _corto => lungo == corto ? _lungo : _largo(corto, 44);

  static TextStyle _stileMono(double corpo) => MyTheme.mono.copyWith(
      fontSize: corpo,
      height: 1.25,
      fontWeight: w600,
      letterSpacing: corpo * .03,
      leadingDistribution: TextLeadingDistribution.even);

  PezziPassword get pezzi => PezziPassword(
      (corpo) => frase != null
          ? aMeta(translate(frase!), _scritta).$2
          : max(larghezza(translate(sopra!), inter(13, peso: w600)) * .9,
              larghezza(testo, mono ? _stileMono(corpo) : inter(15))),
      frase: frase != null,
      nuova: nuova ? _largo(translate('New'), 46) : 0,
      matita: matita != null,
      lungo: _lungo,
      corto: _corto);

  Widget costruisci(BuildContext context, Colori c, Meta meta) {
    final riga = meta.riga;
    final stretta = riga == RigaPassword.stretta;
    final aCapo = riga == RigaPassword.dueRighe;
    final accorcia = riga.index >= RigaPassword.invita.index;

    final Widget scritto;
    if (frase != null) {
      final stile = inter(14, peso: w600, alto: 1.3, colore: c.mt2);
      scritto = LayoutBuilder(
          builder: (_, spazio) => Text(
              inDueRighe(translate(frase!), stile, spazio.maxWidth),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: stile));
    } else {
      final t = Text(testo,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          textDirection: mono ? TextDirection.ltr : null,
          style: mono
              ? _stileMono(meta.corpoPassword).copyWith(color: c.mt)
              : inter(15, alto: 1.9, colore: c.mt.withOpacity(.62)));
      scritto = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(translate(sopra!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inter(meta.media ? 13 : 12.5,
                    peso: w600, alto: meta.media ? 1.4 : 1.3, colore: c.mt2)),
            nuova
                ? Tocco(
                    vai: () => DueMeta._copia(testo, 'Password copied'),
                    dire:
                        '${translate('Copy the password')}, ${testo.split('').join(' ')}',
                    aiuto: translate('Copy the password'),
                    raggio: 6,
                    coloreFuoco: c.mv,
                    figlio: (_, __, ___) => t)
                : mono
                    ? Semantics(
                        label: translate('hidden'),
                        excludeSemantics: true,
                        child: t)
                    : t
          ]);
    }

    final prima = [
      if (nuova)
        Pulsante(riga == RigaPassword.intera ? translate('New') : '',
            icona: 'giro',
            tono: Tono.testo,
            alto: 36,
            lati: EdgeInsets.symmetric(horizontal: stretta ? 7 : 9),
            raggio: 10,
            fondo: c.mp.withOpacity(0),
            sopra: c.mp,
            colore: c.mt,
            coloreFuoco: c.mv,
            dire: translate('New password'),
            aiuto: translate('New password'),
            vai: () => bind.mainUpdateTemporaryPassword()),
      if (matita != null)
        DefaultTextStyle.merge(
            style: TextStyle(color: c.mt),
            child: PulsanteIcona('matita',
                dire: translate(matita!),
                sopra: c.mp,
                coloreFuoco: c.mv,
                vai: d.scegliPassword))
    ];
    final taglio = Pulsante(accorcia ? corto : lungo,
        tono: Tono.scuro,
        alto: 42,
        largo: accorcia ? _corto : _lungo,
        lati: const EdgeInsetsDirectional.only(end: 14),
        taglio: taglioDestro,
        aiuto: aiuto == null ? null : translate(aiuto!),
        vai: vai);

    if (aCapo) {
      return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: scritto),
            const SizedBox(height: 5),
            Row(children: [
              // in riga con il testo sopra è l'icona, non il bordo del pulsante
              Transform.translate(
                  offset: Offset(daDestra(context) ? 9 : -9, 0),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final p in prima)
                      Padding(
                          padding: const EdgeInsetsDirectional.only(end: 4),
                          child: p)
                  ])),
              const Spacer(),
              taglio
            ])
          ]);
    }
    final tra = stretta ? 0.0 : 4.0;
    return Row(children: [
      Expanded(child: scritto),
      for (final p in prima)
        Padding(padding: EdgeInsetsDirectional.only(start: tra), child: p),
      SizedBox(width: stretta ? 4 : 12),
      taglio
    ]);
  }
}

/// L'ID a gruppi di tre mentre si scrive, come si vede ovunque. Nello stesso
/// campo si cercano i nomi: se era un nome («2024-pc»), gli spazi tornano via.
class AGruppi extends TextInputFormatter {
  static final _gruppi = RegExp(r'^\d{1,3}( \d{3})+ ?(?=\D)');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue prima, TextEditingValue dopo) {
    final t = dopo.text;
    final id = trimID(t);
    // lo spazio in fondo resta: può essere l'inizio di un'altra parola
    final nuovo = RegExp(r'^\d+$').hasMatch(id)
        ? formatID(id) + (t.endsWith(' ') ? ' ' : '')
        : t.replaceFirstMapped(
            _gruppi, (m) => trimID(m[0]!) + (m[0]!.endsWith(' ') ? ' ' : ''));
    if (nuovo == t) return dopo;
    return TextEditingValue(
        text: nuovo,
        selection: TextSelection.collapsed(
            offset:
                max(0, nuovo.length - t.length + dopo.selection.extentOffset)));
  }
}

/// Il campo in cui si scrive a chi collegarsi; senza account, l'invito a farlo.
class _Campo extends StatefulWidget {
  const _Campo(this.d);
  final DueMeta d;

  @override
  State<_Campo> createState() => _CampoState();
}

class _CampoState extends State<_Campo> {
  bool _dentro = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final c = Colori.di(context);
    // appena le due metà si affiancano il campo è corto: si stringe tutto un po'
    final stretto = d.finestra >= 700 && d.finestra < 760;
    double largo(String t, double agio) =>
        larghezza(t, inter(14, peso: w600)) + agio;

    // senza account c'è l'invito a farlo, ma scrivere si può: gli indirizzi non
    // passano dal nostro server
    final invito = d.fuori && d.campo.text.isEmpty;
    final cosa = translate('ID or name');
    final gratis = d.finestra >= 900 || (d.finestra >= 480 && d.finestra < 700);
    final prima = Expanded(
        child: MergeSemantics(
            child: Semantics(
                // da vuoto lo dice già l'esempio
                label: d.campo.text.isEmpty && !invito ? null : cosa,
                child: LayoutBuilder(builder: (context, spazio) {
                  final esempio = invito
                      ? inter(15, peso: w600, colore: c.t)
                      : inter(16, alto: 1.3, colore: c.t2);
                  // appena affiancate le due metà il campo è corto, e in certe
                  // lingue l'invito è lungo: si dice quello che ci sta
                  final scritta = invito
                      ? [
                          if (gratis) 'You need a free account',
                          'You need an account',
                          'Account'
                        ].firstWhere(
                          (t) =>
                              ciSta(translate(t), esempio, spazio.maxWidth, 2),
                          orElse: () => 'ID')
                      : larghezza(cosa, esempio) <= spazio.maxWidth
                          ? 'ID or name'
                          : 'ID';
                  return TextField(
                      controller: d.campo,
                      focusNode: d.fuoco,
                      autocorrect: false,
                      enableSuggestions: false,
                      maxLines: 1,
                      inputFormatters: [AGruppi()],
                      // un ID si legge da sinistra anche nelle lingue da destra
                      textDirection: RegExp(r'^[\d ]+$').hasMatch(d.campo.text)
                          ? TextDirection.ltr
                          : null,
                      cursorColor: c.vt,
                      style: inter(16, alto: 1.3, colore: c.t),
                      decoration: nudo(translate(scritta), esempio)
                          .copyWith(hintMaxLines: 2),
                      onSubmitted: (testo) {
                        d.fuoco.requestFocus();
                        d.fuori && testo.isEmpty ? d.accedi() : d.vai();
                      }).workaroundFreezeLinuxMint();
                }))));
    final Widget fine;
    if (invito) {
      final accedi = translate('Login');
      fine = Row(mainAxisSize: MainAxisSize.min, children: [
        Tocco(
            vai: d.crea,
            dentro: true,
            preme: false,
            figlio: (context, sopra, _) => Container(
                height: 54,
                alignment: Alignment.center,
                padding:
                    EdgeInsets.symmetric(horizontal: d.finestra < 760 ? 7 : 12),
                child: Text(translate('Create it'),
                    maxLines: 1,
                    style: inter(14, peso: w600, colore: c.t).copyWith(
                        decoration: sopra ? TextDecoration.underline : null)))),
        Pulsante(accedi,
            tono: Tono.verde,
            alto: 54,
            largo: max(112, largo(accedi, 66)),
            lati: const EdgeInsetsDirectional.only(start: 14),
            taglio: taglioSinistro,
            preme: false,
            vai: d.accedi)
      ]);
    } else {
      final connetti = translate('Connect');
      fine = Row(mainAxisSize: MainAxisSize.min, children: [
        Pulsante(connetti,
            tono: Tono.verde,
            alto: 54,
            largo: stretto
                ? max(126, largo(connetti, 60))
                : max(142, largo(connetti, 72)),
            lati: EdgeInsetsDirectional.only(start: stretto ? 13 : 16),
            taglio: taglioSinistro,
            preme: false,
            vai: d.vai),
        const SizedBox(width: 1),
        Builder(
            builder: (context) => Pulsante('',
                icona: 'giu',
                tono: Tono.verde,
                alto: 54,
                raggio: 0,
                dentro: true,
                coloreFuoco: Colori.sv,
                lati: EdgeInsets.symmetric(horizontal: stretto ? 11 : 13),
                preme: false,
                dire: translate('Other ways to connect'),
                aiuto: translate('Other ways to connect'),
                vai: () => d.modi(rettangolo(context))))
      ]);
    }
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): d.campo.clear
        },
        child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (v) => setState(() => _dentro = v),
            // il bordo sta sotto: il verde arriva fino in fondo
            child: DecoratedBox(
                decoration: BoxDecoration(
                    color: c.campo,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                        color: _dentro ? c.vt : c.orloCampo,
                        width: _dentro ? 2 : 1)),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Scrivibile(d.fuoco,
                        child: SizedBox(
                            height: 54,
                            child: Row(children: [
                              SizedBox(width: stretto ? 13 : 16),
                              if (!d.fuori) ...[
                                // il resto sono le forme estese, per esperti
                                Aiuto(
                                    translate('id_input_tip').split('\n').first,
                                    Icona('cerca', lato: 21, colore: c.t)),
                                SizedBox(width: stretto ? 8 : 10)
                              ],
                              prima,
                              SizedBox(width: stretto ? 8 : 10),
                              fine
                            ])))))));
  }
}
