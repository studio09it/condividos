import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/android_documents.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'menu.dart';
import 'stile.dart';

// CondividOS: come si scrivono nomi, date, dimensioni ed errori nella finestra
// dei file.

/// L'ultimo pezzo di [percorso], cioè il nome della cartella o del file.
String nomeDi(String percorso, bool windows) => windows && percorso == '/'
    ? translate('This PC')
    : (windows ? PathUtil.windowsContext : PathUtil.posixContext)
        .basename(AndroidDocuments.displayPath(percorso));

/// Un nome dentro una frase: nelle lingue da destra non si mescola con il resto.
String chiuso(BuildContext context, String nome) =>
    daDestra(context) ? '\u2068$nome\u2069' : nome;

/// Un nome lunghissimo in un titolo: l'inizio e la fine, dove di solito c'è il
/// tipo di file.
String corto(String nome) {
  final c = nome.characters;
  return c.length <= 60 ? nome : '${c.take(36)}…${c.takeLast(20)}';
}

/// Come [traduci], con un secondo valore al posto di #.
String traduciDue(String chiave, Object primo, Object secondo) =>
    translate(chiave.replaceFirst('{}', '{\u0001}'))
        .replaceFirst('#', '\u0002')
        .replaceFirst('\u0001', '$primo')
        .replaceFirst('\u0002', '$secondo');

/// Una lingua come la chiama Flutter: [nome] è quello scelto per l'app (pt-br)
/// o quello che dà il sistema (fi_FI.UTF-8, zh-Hans-CN).
Locale linguaFlutter(String nome) {
  final pezzi = nome.split(RegExp('[-_.@]'));
  final codice =
      const {'kz': 'kk', 'ge': 'ka', 'nn': 'nb'}[pezzi.first] ?? pezzi.first;
  return codice == 'sr'
      // i nostri testi serbi sono in caratteri latini
      ? const Locale.fromSubtags(languageCode: 'sr', scriptCode: 'Latn')
      : Locale(codice,
          pezzi.skip(1).where((p) => p.length == 2).firstOrNull?.toUpperCase());
}

/// Date e numeri nella lingua dell'app: quella scelta oppure, come fanno i
/// testi, quella del sistema. MaterialApp ne conosce solo alcune.
MaterialLocalizations linguaDi(BuildContext context) {
  final di = MaterialLocalizations.of(context);
  var nome = bind.mainGetLocalOption(key: kCommConfKeyLang);
  if (nome.isEmpty) {
    nome = localeName;
    // l'app non ha la lingua del sistema ed è in inglese: anche le date
    if (!nome.startsWith('en') && translate('today') == 'today') return di;
  }
  final lingua = linguaFlutter(nome);
  MaterialLocalizations? sua;
  if (GlobalMaterialLocalizations.delegate.isSupported(lingua)) {
    // è già tutto qui: risponde subito
    GlobalMaterialLocalizations.delegate.load(lingua).then((l) => sua = l);
  }
  return sua ?? di;
}

/// oggi, ieri, 18 dic; con l'anno se non è questo.
String giornoDi(DateTime quando, MaterialLocalizations l, [DateTime? ora]) {
  final oggi = DateUtils.dateOnly(ora ?? DateTime.now());
  final giorno = DateUtils.dateOnly(quando);
  if (giorno == oggi) return translate('today');
  if (giorno == DateTime(oggi.year, oggi.month, oggi.day - 1)) {
    return translate('yesterday');
  }
  return giorno.year == oggi.year
      ? l.formatShortMonthDay(quando)
      : l.formatShortDate(quando);
}

/// 4 KB, 2,4 MB, 148 MB.
String quantoPesa(num byte, MaterialLocalizations l) {
  const unita = ['B', 'KB', 'MB', 'GB', 'TB'];
  var n = byte.toDouble(), i = 0;
  while (n.round() >= 1024 && i < unita.length - 1) {
    n /= 1024;
    i++;
  }
  // dove le migliaia si separano con la virgola, i decimali hanno il punto
  final virgola = l.formatDecimal(1000).contains(',') ? '.' : ',';
  final testo = (i > 0 && n < 10 ? n.toStringAsFixed(1) : '${n.round()}')
      .replaceFirst('.0', '')
      .replaceFirst('.', virgola);
  return '$testo\u{a0}${unita[i]}';
}

/// Perché qualcosa non è andato, in parole semplici quando si può: gli errori
/// arrivano dal sistema dell'uno o dell'altro computer, in inglese.
String motivo(String errore) {
  final sistema = RegExp(r'os error (\d+)').firstMatch(errore)?.group(1);
  // i numeri di Mac e Linux insieme a quelli di Windows: due vogliono dire
  // un'altra cosa, e si riconoscono dal testo
  final altro =
      errore.startsWith('Input/output') || errore.startsWith('Broken pipe');
  final nostro = switch (altro ? null : sistema) {
    '1' || '5' || '13' || '30' => 'You do not have permission',
    '2' || '3' => 'It is no longer there',
    '28' || '112' => 'There is no more space on the disk',
    '32' || '33' || '16' || '26' => 'It is open in another program',
    _ => null
  };
  if (nostro != null) return translate(nostro);
  // Invalid file name: x
  final (chiave, resto) = switch (errore.indexOf(': ')) {
    -1 => (errore, ''),
    final i => (errore.substring(0, i), errore.substring(i))
  };
  return errore == JobController.tempoScaduto || errore.isEmpty
      ? translate('It did not work: try again')
      : '${translate(chiave)}$resto';
}

/// Perché una cartella non si apre: spesso il sistema non lo dice.
String perche(String errore) => errore.contains('os error')
    ? motivo(errore)
    : translate('Maybe you do not have permission, or it is no longer there.');

/// Le cartelle che contengono [percorso], dalla più vicina; su Windows in cima
/// c'è «Questo PC», con i dischi.
List<String> cartelleSopra(String percorso, bool windows) {
  final sopra = <String>[];
  var p = percorso;
  while (!AndroidDocuments.isRoot(p)) {
    final su = PathUtil.dirname(p, windows);
    if (su == p || su == '.') break;
    sopra.add(p = su);
  }
  return [...sopra, if (windows && percorso != '/') '/'];
}
