// Cosa arriva ai lettori di schermo mentre si scrive una password, col motore vero del Mac.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// La finestra è trasparente e sta dietro a tutto: i fotogrammi servono lo stesso.
class Sempre extends WidgetsFlutterBinding {
  @override
  void handleAppLifecycleStateChanged(ui.AppLifecycleState state) =>
      super.handleAppLifecycleStateChanged(ui.AppLifecycleState.resumed);
}

final testi = [for (var i = 0; i < 4; i++) TextEditingController()];
final fuochi = [for (var i = 0; i < 4; i++) FocusNode()];
final occhio = ValueNotifier(false); // vero: la prima password si vede
final gruppo = ValueNotifier(false); // vero: i campi stanno in un gruppo con un nome, e il motore li rifà da capo
final colonna = GlobalKey();
const canale = MethodChannel('nomi');
final radice = GlobalKey<NavigatorState>();

/// Come le finestrelle dell'app: compare in un quarto di secondo col cursore già dentro.
final pin = TextEditingController();
final fuocoPin = FocusNode();
final finestrella = OverlayEntry(
    builder: (_) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        builder: (_, x, figlio) => Stack(fit: StackFit.expand, children: [
              IgnorePointer(child: ColoredBox(color: Color.lerp(const Color(0x00000000), const Color(0x55000000), x)!)),
              Opacity(opacity: x, child: Transform.translate(offset: Offset(0, 16 * (1 - x)), child: Transform.scale(scale: .97 + .03 * x, child: figlio)))
            ]),
        child: AlertDialog(
            scrollable: true,
            title: const Text('Scrivi il PIN'),
            content: TextField(controller: pin, focusNode: fuocoPin, obscureText: true, onTapOutside: (_) {}),
            actions: [TextButton(onPressed: () {}, child: const Text('Sblocca'))])));

void main(List<String> a) {
  Sempre();
  testi[3].text = 'gia pieno';
  runApp(MaterialApp(
      navigatorKey: radice,
      home: Scaffold(
          body: ListenableBuilder(
              listenable: Listenable.merge([occhio, gruppo]),
              builder: (_, __) {
                final vedi = occhio.value;
                final campi = Column(key: colonna, children: [
                    for (var i = 0; i < 4; i++)
                      Semantics(
                          label: 'campo $i',
                          child: TextField(
                              controller: testi[i],
                              focusNode: fuochi[i],
                              onTapOutside: (_) {},
                              enableSuggestions: i > 1,
                              obscureText: i == 0 ? !vedi : i == 1)),
                  ]);
                return gruppo.value ? Semantics(container: true, explicitChildNodes: true, label: 'gruppo', child: campi) : campi;
              }))));
  if (a.isEmpty) prova();
  if (a.isNotEmpty) Timer(const Duration(milliseconds: 800), () => fuochi[1].requestFocus());
}

int no = 0;
Future<void> vai(int i, [int ms = 700]) async {
  fuochi[i].requestFocus();
  await dopo(ms);
}

void inFondo(int i) => testi[i].selection = TextSelection.collapsed(offset: testi[i].text.length);
Future<void> dopo(int ms) => Future.delayed(Duration(milliseconds: ms));
Future<void> scrivi(String s) => canale.invokeMethod('scrivi', s);
Future<void> tasto(String s) => canale.invokeMethod('tasto', s);

/// [attesi]: quello che i lettori devono sentire nei quattro campi.
Future<void> dice(String quando, [List<String>? attesi]) async {
  final r = (await canale.invokeListMethod<String>('campi'))!;
  final veri = [for (final t in testi) t.text];
  stdout.writeln('$quando\n    scritto davvero: $veri');
  for (final x in r) stdout.writeln('    $x');
  final qui = [for (var i = 0; i < 4; i++) if (fuochi[i].hasFocus) i];
  if (qui.isNotEmpty) {
    final protetto = r.last.contains('AXSecureTextField'), serve = qui.first == 1 || (qui.first == 0 && !occhio.value);
    if (protetto != serve) { no++; stdout.writeln('    NO: campo ${qui.first} protetto: $protetto, doveva $serve'); }
  }
  final chiaro = r.where((x) => x.contains('corta') || x.contains('segreta'));
  for (var i = 0; i < (attesi?.length ?? 0); i++) {
    final bene = r.any((x) => x.startsWith('campo $i ') && x.contains('valore «${attesi![i]}»'));
    if (!bene) no++;
    if (!bene) stdout.writeln('    NO: campo $i doveva dire «${attesi![i]}»');
  }
  final coperto = fuochi[1].hasFocus || (fuochi[0].hasFocus && !occhio.value);
  if (coperto && veri.any((v) => v.length > 2 && v != testi[3].text && v != testi[2].text && r.any((x) => x.contains(v)))) {
    no++; stdout.writeln('    NO: la password intera si legge');
  }
  if (chiaro.isNotEmpty && !occhio.value) { no++; stdout.writeln('    NO: la password si legge in chiaro'); }
}

Future<void> prova() async {
  await dopo(3500);
  final lettore = Platform.environment['LETTORE'] != 'spento';
  void vale(String cosa, bool si, List<String> r) {
    if (!si) no++;
    stdout.writeln('${si ? 'SI' : 'NO'}: $cosa\n    ${r.join('\n    ')}');
  }
  Future<void> vuoto(String cosa) async {
    final f = '${await canale.invokeMethod<String>('fuoco')}';
    if (lettore) vale('$cosa, prima che qualcuno legga la finestra', f.contains('FlutterTextFieldCell AXSecureTextField'), [f]);
  }
  await vai(1);
  await vuoto('0 entrando in un campo vuoto il cursore è lì');
  await dice('0 appena aperta');
  await vai(0);
  for (final l in 'corta'.split('')) { await scrivi(l); await dopo(60); }
  await dopo(500);
  await dice('1 scritta «corta» nel campo 0', lettore ? ['•••••'] : null);
  await tasto('deleteBackward:');
  await dopo(300);
  await dice('2 cancellata una lettera', lettore ? ['••••'] : null);
  await scrivi('a');
  await dopo(60);
  fuochi[1].requestFocus();
  await dopo(20);
  for (final l in 'segreta'.split('')) await scrivi(l);
  await dopo(700);
  await dice('3 subito nel campo 1, in fretta', lettore ? ['•••••', '•••••••'] : null);
  await vai(0);
  inFondo(0);
  await dopo(200);
  await dice('4 di nuovo nel campo 0', lettore ? ['•••••', '•••••••'] : null);
  occhio.value = true;
  await dopo(500);
  await dice('5 occhio aperto col cursore dentro', lettore ? ['corta'] : null);
  await scrivi('x');
  await dopo(400);
  await dice('6 occhio aperto, una lettera in più', lettore ? ['cortax'] : null);
  occhio.value = false;
  await dopo(500);
  await dice('7 occhio chiuso, senza scrivere', lettore ? ['••••••'] : null);
  await scrivi('y');
  await dopo(400);
  await dice('8 occhio chiuso, una lettera in più', lettore ? ['•••••••'] : null);
  await vai(2);
  for (final l in 'ciao'.split('')) { await scrivi(l); await dopo(60); }
  await dopo(400);
  await dice('9 campo normale', lettore ? ['•••••••', '•••••••', 'ciao'] : null);
  await canale.invokeMethod('segnato', '´');
  await dopo(200);
  await scrivi('é');
  await dopo(300);
  await dice('10 accento composto nel campo normale', lettore ? ['•••••••', '•••••••', 'ciaoé'] : null);
  await vai(1);
  inFondo(1);
  await dopo(200);
  await canale.invokeMethod('segnato', '´');
  await dopo(200);
  await dice('11 accento a metà nella password');
  await scrivi('é');
  await scrivi('🙂');
  await dopo(300);
  await dice('12 accento e faccina nella password', lettore ? ['•••••••', '••••••••••', 'ciaoé'] : null);
  await tasto('selectAll:');
  await dopo(200);
  await dice('12b tutta la password selezionata');
  await vai(3);
  await dice('13 campo già pieno', lettore ? ['•••••••', '••••••••••', 'ciaoé', 'gia pieno'] : null);
  Future<List<String>> due() async => (await canale.invokeListMethod<String>('campi'))!;
  var r = <String>[];
  for (final presto in lettore ? [false, true] : [false]) {
    await canale.invokeMethod('seconda', presto);
    await dopo(3000);
    await vuoto('15 anche nella finestra nuova');
    r = await due();
    if (lettore) vale('15 una finestra nuova dice i suoi campi${presto ? ", con l'avviso arrivato prima che parta" : ''}', r.where((x) => x.startsWith('campo')).length == 4, r);
  }
  for (final l in 'nascosta'.split('')) { await scrivi(l); await dopo(40); }
  await dopo(500);
  r = await due();
  vale('16 la password della seconda finestra è coperta', r.any((x) => x.contains('••••••••')) && !r.any((x) => x.contains('nascosta')), r);
  await canale.invokeMethod('chiudi'); // col cursore ancora in un campo: se cade, qui sotto non si arriva
  await dopo(1000);
  stdout.writeln('SI: 16b chiusa la seconda finestra il programma è ancora in piedi');
  // Invio con il cursore che torna nello stesso campo, come dopo una password sbagliata
  await vai(1);
  testi[1].text = '';
  await dopo(300);
  for (final l in 'segreta'.split('')) { await scrivi(l); await dopo(40); }
  await tasto('insertNewline:');
  fuochi[1].requestFocus();
  await dopo(700);
  r = await due();
  vale('17 dopo Invio il cursore è ancora lì, coperto', r.last.contains('AXSecureTextField') && r.last.contains('•••••••') && (!lettore || r.any((x) => x.startsWith('campo 1') && x.contains('FUOCO'))), r);
  for (final v in [true, false]) {
    final prima = testi[1].text;
    inFondo(1);
    await dopo(200);
    gruppo.value = v;
    await dopo(400);
    for (final l in 'rifatto'.split('')) { await scrivi(l); await dopo(40); }
    await dopo(300);
    r = await due();
    vale('21 il campo rifatto mentre ci si scrive, ${v ? 'dentro' : 'fuori da'} un gruppo', testi[1].text == '${prima}rifatto' && r.last.contains('AXSecureTextField') && !r.any((x) => x.contains('rifatto')) && (!lettore || r.any((x) => x.startsWith('campo 1') && x.contains('FUOCO'))), ['arrivato davvero «${testi[1].text}»', ...r]);
    testi[1].text = prima;
  }
  fuochi[1].unfocus();
  await dopo(300);
  radice.currentState!.overlay!.insert(finestrella);
  await WidgetsBinding.instance.endOfFrame;
  fuocoPin.requestFocus();
  await dopo(1200);
  for (final l in '2468'.split('')) { await scrivi(l); await dopo(40); }
  await dopo(300);
  r = await due();
  vale('20 in una finestrella appena aperta si scrive, coperto', pin.text == '2468' && r.last.contains('AXSecureTextField') && r.last.contains('••••') && !r.any((x) => x.contains('2468')), ['arrivato davvero «${pin.text}»', ...r]);
  finestrella.remove();
  await vai(1);
  // col motore 3.24 spegnere il lettore fa cadere l'app (là lo impedisce keepSemantics)
  if (lettore && Platform.environment['MOTORE'] != '24') {
    inFondo(1);
    await dopo(200);
    await canale.invokeMethod('lettore', false);
    await dopo(600);
    await scrivi('1');
    await dopo(300);
    r = await due();
    vale('18 lettore spento scrivendo la password', r.last.contains('FlutterTextInputPlugin AXSecureTextField') && r.last.contains('••••••••'), r);
    await canale.invokeMethod('lettore', true);
    await dopo(1200);
    await scrivi('2');
    await dopo(600);
    r = await due();
    vale('19 lettore riacceso scrivendo la password', r.any((x) => x.startsWith('campo 1 valore «•••••••••»') && x.contains('FUOCO')), r);
    await tasto('deleteBackward:');
    await tasto('deleteBackward:');
    await dopo(300);
  }
  final veri = [for (final t in testi) t.text];
  final bene = veri.join('|') == 'cortaxy|segreta|ciaoé|gia pieno';
  if (!bene) no++;
  stdout.writeln(bene ? 'scrittura giusta' : 'NO: scrittura sbagliata $veri');
  stdout.writeln(no == 0 ? 'TUTTO BENE' : 'NO IN TUTTO: $no');
  await stdout.flush();
  exit(0);
}
