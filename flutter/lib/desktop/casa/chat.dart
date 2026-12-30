import 'package:dash_chat_2/dash_chat_2.dart' show ChatMessage;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'file_testi.dart';
import 'menu.dart';
import 'stile.dart';

// CondividOS: la chat, uguale per chi si collega e per chi riceve: i messaggi e
// il campo per scrivere. Testata e chiamata a voce le mette chi la usa.

/// Riempie lo spazio che ha; con [alta] l'elenco cresce con i messaggi fin lì.
/// Il campo cresce con quello che si scrive, fino a [righe].
class Chat extends StatelessWidget {
  const Chat(this.chat, {Key? key, this.alta, this.righe = 4})
      : super(key: key);
  final ChatModel chat;
  final double? alta;
  final int righe;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([chat, gFFI.serverModel]),
      builder: (context, _) {
        final messaggi = _Messaggi(chat, key: ValueKey(chat.currentKey));
        // a chi se n'è andato non si può più scrivere
        final andato = gFFI.serverModel.clients
            .any((e) => e.id == chat.currentKey.connId && e.disconnected);
        return Column(
            mainAxisSize: alta == null ? MainAxisSize.max : MainAxisSize.min,
            children: [
              alta == null
                  ? Expanded(
                      child: Align(
                          alignment: Alignment.topCenter, child: messaggi))
                  : Flexible(
                      child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: alta! + 8),
                          child: messaggi)),
              if (!andato) _Scrivi(chat, righe)
            ]);
      });
}

class _Messaggi extends StatefulWidget {
  const _Messaggi(this.chat, {Key? key}) : super(key: key);
  final ChatModel chat;

  @override
  State<_Messaggi> createState() => _MessaggiState();
}

class _MessaggiState extends State<_Messaggi> {
  final _scorre = ScrollController();
  // con Tab ci si passa sopra: non si vedrebbe dov'è il fuoco
  final _fuoco = FocusNode(skipTraversal: true);
  ChatMessage? _ultimo;

  @override
  void dispose() {
    _scorre.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  bool _mio(ChatMessage m) => m.user.id == widget.chat.me.id;

  @override
  Widget build(BuildContext context) {
    // dal più nuovo al più vecchio
    final m = widget.chat.messages[widget.chat.currentKey]?.chatMessages ?? [];
    if (m.isEmpty) return const SizedBox();
    if (m.first != _ultimo) {
      _ultimo = m.first;
      if (_mio(m.first)) {
        // quello che si è appena scritto si vede sempre
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scorre.hasClients) _scorre.jumpTo(0);
        });
      }
    }
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SelectionArea(
            focusNode: _fuoco,
            child: ListView(
                controller: _scorre,
                reverse: true,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const _TieniIlSegno(),
                children: [
                  // ponytail: si disegnano tutti; con migliaia di messaggi
                  // servirebbe un elenco che fa solo quelli che si vedono
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = m.length - 1; i >= 0; i--)
                          _messaggio(context, m[i], i == 0 ? null : m[i - 1])
                      ])
                ])));
  }

  Widget _messaggio(BuildContext context, ChatMessage m, ChatMessage? dopo) {
    final c = Colori.di(context), mio = _mio(m), t = m.createdAt;
    const tondo = Radius.circular(14), punta = Radius.circular(4);
    // l'ora una volta sola, sotto i messaggi scritti nello stesso minuto
    final ora = dopo == null ||
        _mio(dopo) != mio ||
        dopo.createdAt.minute != t.minute ||
        dopo.createdAt.difference(t).inMinutes > 0;
    return Padding(
        padding: EdgeInsets.only(bottom: dopo == null ? 0 : 8),
        child: Semantics(
            container: true,
            liveRegion: dopo == null && !mio,
            label: mio ? translate('Me') : m.user.firstName ?? '',
            child: FractionallySizedBox(
                widthFactor: .82,
                alignment: mio
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: Column(
                    crossAxisAlignment:
                        mio ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                    children: [
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                              color: mio ? Colori.v : c.p3,
                              borderRadius: BorderRadiusDirectional.only(
                                  topStart: tondo,
                                  topEnd: tondo,
                                  bottomStart: mio ? tondo : punta,
                                  bottomEnd: mio ? punta : tondo)),
                          child: _Testo(m.text, mio)),
                      if (ora)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(4, 3, 4, 0),
                            child: Text(
                                [
                                  if (!DateUtils.isSameDay(t, DateTime.now()))
                                    giornoDi(t, linguaDi(context)),
                                  '${t.hour}:${'${t.minute}'.padLeft(2, '0')}'
                                ].join(', '),
                                textDirection: TextDirection.ltr,
                                style: inter(12, colore: c.t2)))
                    ]))));
  }
}

/// Chi rilegge i messaggi di prima resta dov'è quando ne arriva uno. L'elenco
/// va dal basso in alto: il fondo è lo zero, e da lì segue i nuovi.
class _TieniIlSegno extends ScrollPhysics {
  const _TieniIlSegno({ScrollPhysics? parent}) : super(parent: parent);

  @override
  _TieniIlSegno applyTo(ScrollPhysics? ancestor) =>
      _TieniIlSegno(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions(
      {required ScrollMetrics oldPosition,
      required ScrollMetrics newPosition,
      required bool isScrolling,
      required double velocity}) {
    final p = super.adjustPositionForNewDimensions(
        oldPosition: oldPosition,
        newPosition: newPosition,
        isScrolling: isScrolling,
        velocity: velocity);
    if (newPosition.pixels < 1) return p;
    return (p + newPosition.extentTotal - oldPosition.extentTotal)
        .clamp(newPosition.minScrollExtent, newPosition.maxScrollExtent)
        .toDouble();
  }
}

/// Il testo di un messaggio, con i link che si aprono.
class _Testo extends StatelessWidget {
  const _Testo(this.testo, this.mio);
  final String testo;
  final bool mio;

  // un punto o una parentesi in fondo sono della frase, non del link
  static final _link = RegExp(
      r'''(https?://|www\.)[^\s<>"]*[^\s<>"'.,;:!?()\[\]{}«»“”’]''',
      caseSensitive: false);

  static Future<void> _apri(String link) async {
    try {
      if (await launchUrlString(
          link.toLowerCase().startsWith('http') ? link : 'https://$link')) {
        return;
      }
    } catch (_) {
      // su Windows la finestra di un collegamento non ha chi apre il browser
    }
    await Clipboard.setData(ClipboardData(text: link));
    dici(translate('Link copied'));
  }

  @override
  Widget build(BuildContext context) {
    final stile = inter(14, colore: mio ? Colori.sv : Colori.di(context).t);
    // sul verde la selezione, che è verde, non si vedrebbe
    final selezione = mio ? Colori.sv.withOpacity(.28) : null;
    final pezzi = <InlineSpan>[];
    testo.splitMapJoin(_link, onNonMatch: (t) {
      pezzi.add(TextSpan(text: t));
      return '';
    }, onMatch: (m) {
      pezzi.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Tocco(
              vai: () => _apri(m[0]!),
              raggio: 4,
              preme: false,
              coloreFuoco: mio ? Colori.sv : null,
              figlio: (context, _, __) => Text(m[0]!,
                  selectionColor: selezione,
                  style:
                      stile.copyWith(decoration: TextDecoration.underline)))));
      return '';
    });
    return Text.rich(TextSpan(children: pezzi),
        style: stile, selectionColor: selezione);
  }
}

class _Scrivi extends StatelessWidget {
  const _Scrivi(this.chat, this.righe);
  final ChatModel chat;
  final int righe;

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context), dire = translate('Write a message');
    TextStyle stile(Color colore) => inter(16, alto: 1.25, colore: colore);
    return ListenableBuilder(
        listenable: chat.inputNode,
        builder: (context, campo) {
          final dentro = chat.inputNode.hasFocus;
          return Container(
              decoration: BoxDecoration(
                  color: c.campo, borderRadius: BorderRadius.circular(13)),
              foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                      color: dentro ? c.vt : c.orloCampo,
                      width: dentro ? 2 : 1)),
              child: campo);
        },
        child: Material(
            type: MaterialType.transparency,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                  child: MergeSemantics(
                      child: Semantics(
                          label: dire,
                          child: TextField(
                                  controller: chat.textController,
                                  focusNode: chat.inputNode,
                                  minLines: 1,
                                  maxLines: righe,
                                  cursorColor: c.vt,
                                  style: stile(c.t),
                                  // lo spazio intorno è del campo: ci si clicca;
                                  // la densità dei computer ne toglie 4 per lato
                                  decoration: nudo(dire, stile(c.t2)).copyWith(
                                      contentPadding:
                                          const EdgeInsetsDirectional.fromSTEB(
                                              15, 15, 0, 15)))
                              .workaroundFreezeLinuxMint()))),
              Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 7, 4),
                  child: PulsanteIcona('freccia',
                      dire: translate('Send'),
                      grande: 19,
                      sopra: Color.lerp(c.campo, c.t, .12),
                      vai: chat.manda))
            ])));
  }
}
