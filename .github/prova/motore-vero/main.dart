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

/// Una finestrella col suo campo proprio sopra un campo della pagina: comparendo da trasparente, il lettore la conosce solo un momento dopo.
final sopra = TextEditingController();
final fuocoSopra = FocusNode();
OverlayEntry coperchio(Rect r) => OverlayEntry(
    builder: (_) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        builder: (_, x, figlio) => Opacity(opacity: x, child: figlio),
        child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
                padding: EdgeInsets.only(left: r.left, top: r.top),
                child: SizedBox(width: r.width, height: r.height, child: Material(child: TextField(controller: sopra, focusNode: fuocoSopra, obscureText: true, onTapOutside: (_) {})))))));

/// Una lista lunga, per scorrerla mentre si scrive.
final lunga = ScrollController();
final inLista = [for (var i = 0; i < 14; i++) TextEditingController(text: 'riga$i')];
final fuocoLista = FocusNode();
final lista = OverlayEntry(
    builder: (_) => Material(
        child: ListView(controller: lunga, children: [
      for (var i = 0; i < 14; i++) SizedBox(height: 56, child: Semantics(label: 'lista $i', child: TextField(controller: inLista[i], focusNode: i == 5 ? fuocoLista : null, onTapOutside: (_) {})))
    ])));

class Grezzo implements TextInputClient {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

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
                  TextButton(onPressed: () => occhio.value = !occhio.value, child: const Text('occhio')),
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
    final bene = r.any((x) => x.startsWith('campo $i ') && x.contains('valore «${attesi![i]}»') && x.contains('nome «campo $i»'));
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
  Future<List<String>> due() async => (await canale.invokeListMethod<String>('campi'))!;
  var r = <String>[];
  await vai(1);
  await vuoto('0 entrando in un campo vuoto il cursore è lì');
  await dice('0 appena aperta', lettore ? ['', '', '', 'gia pieno'] : null);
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
  final intera = testi[1].text;
  inFondo(1);
  await dopo(200);
  await canale.invokeMethod('incolla', 'dagliappunti');
  await dopo(400);
  r = await due();
  vale('12c «Incolla» dal menu non lascia niente in chiaro dove si legge', testi[1].text == intera && !r.any((x) => x.contains('dagliappunti')), ['arrivato davvero «${testi[1].text}»', ...r]);
  testi[1].text = intera;
  inFondo(1);
  await dopo(300);
  await vai(3);
  await dice('13 campo già pieno', lettore ? ['•••••••', '••••••••••', 'ciaoé', 'gia pieno'] : null);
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
  // clic e tasti veri, che passano dalla finestra; poi la finestra si nasconde e torna, come fa l'app con quella del tunnel
  Future<void> clic(int i) async {
    final b = fuochi[i].context!.findRenderObject()! as RenderBox, c = b.localToGlobal(b.size.center(Offset.zero));
    await canale.invokeMethod('clic', [c.dx, c.dy]);
    await dopo(500);
  }
  final erano = [for (final t in testi) t.text];
  for (final v in ['aperta', 'nascosta e riaperta']) {
    if (v != 'aperta') {
      fuochi[1].unfocus();
      await dopo(200);
      await canale.invokeMethod('via');
      await dopo(600);
      await canale.invokeMethod('torna');
      await dopo(600);
    }
    for (final i in [2, 1]) {
      await clic(i);
      inFondo(i);
      await dopo(100);
      await canale.invokeMethod('premi', 'tre');
      await dopo(500);
    }
    r = await due();
    vale('22 clic e tasti veri, finestra $v', testi[2].text == '${erano[2]}tre' && testi[1].text == '${erano[1]}tre' && !r.any((x) => x.contains('${erano[1]}tre')), ['arrivato davvero «${testi[2].text}» e «${testi[1].text}»', ...r]);
    testi[2].text = erano[2];
    testi[1].text = erano[1];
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
  // da qui i difetti trovati rileggendo il motore (2/1/2027)
  final finali = [for (final t in testi) t.text];
  var tasti = 0;
  HardwareKeyboard.instance.addHandler((e) { if (e is KeyDownEvent) tasti++; return false; });
  Future<void> viva(String cosa) async {
    final prima = tasti;
    await canale.invokeMethod('premi', 'k');
    await dopo(300);
    r = await due();
    vale('$cosa, la tastiera va ancora', tasti == prima + 1 && !r.any((x) => x.startsWith('chi riceve i tasti')), ['tasti arrivati: ${tasti - prima}', ...r]);
  }
  Rect posto(FocusNode f) { final b = f.context!.findRenderObject()! as RenderBox; return b.localToGlobal(Offset.zero) & b.size; }
  for (final f in fuochi) f.unfocus();
  await dopo(300);
  testi[3].text = 'cambiato da solo';
  await dopo(400);
  await viva('23 cambiato il testo di un campo dove non si scrive');
  if (lettore) {
    await vai(2);
    await canale.invokeMethod('vo', 'campo 3');
    await dopo(600);
    fuochi[3].unfocus();
    await dopo(300);
    testi[3].text = finali[3];
    await dopo(400);
    await viva('24 come prima, dove VoiceOver era stato');
    await canale.invokeMethod('vo', 'campo 2');
    await dopo(600);
    fuochi[1].requestFocus(); // il Tab
    await dopo(600);
    inFondo(1);
    await dopo(200);
    await scrivi('z');
    await dopo(500);
    r = await due();
    vale('25 con VoiceOver in un campo e poi il Tab si resta in quello nuovo', testi[1].text == '${finali[1]}z' && r.any((x) => x.startsWith('campo 1') && x.contains('FUOCO')) && !r.any((x) => x.startsWith('campo 2') && x.contains('•')), r);
    testi[1].text = finali[1];
    occhio.value = true;
    await vai(0);
    final aperta = (await due()).any((x) => x.startsWith('campo 0 valore «${finali[0]}»'));
    await canale.invokeMethod('vo', 'occhio');
    await dopo(400);
    await canale.invokeMethod('voPremi', 'occhio');
    await dopo(600);
    r = await due();
    vale("26 richiuso l'occhio da fuori la password non si legge", aperta && !occhio.value && !r.any((x) => x.contains(finali[0])) && r.any((x) => x.startsWith('campo 0') && x.contains('AXSecureTextField')), ['aperta si leggeva: $aperta', ...r]);
  }
  for (final f in fuochi) f.unfocus();
  await dopo(300);
  final coperto = coperchio(posto(fuochi[2]));
  radice.currentState!.overlay!.insert(coperto);
  await WidgetsBinding.instance.endOfFrame;
  fuocoSopra.requestFocus();
  await dopo(900);
  r = await due();
  if (lettore) vale('27 il campo di una finestrella sopra un campo della pagina', r.any((x) => x.contains('nome «»') && x.contains('FUOCO')) && r.any((x) => x.contains('nome «campo 2»') && x.contains('valore «${finali[2]}» | FlutterTextFieldCell AXTextField -')), r);
  await canale.invokeMethod('premi', 'qui');
  await dopo(400);
  r = await due();
  vale('27 e ci si scrive, coperto', sopra.text == 'qui' && !r.any((x) => x.contains('«qui»')), ['arrivato davvero «${sopra.text}»', ...r]);
  coperto.remove();
  await dopo(300);
  radice.currentState!.overlay!.insert(lista);
  await WidgetsBinding.instance.endOfFrame;
  fuocoLista.requestFocus();
  await dopo(700);
  final cambi = await canale.invokeMethod<int>('cambi');
  for (var i = 0; i < 4; i++) { lunga.jumpTo(lunga.offset + 56); await WidgetsBinding.instance.endOfFrame; }
  await dopo(500);
  await scrivi('!');
  await dopo(400);
  r = await due();
  final ora = await canale.invokeMethod<int>('cambi');
  vale('28 scorrendo la pagina mentre si scrive si resta nel campo', inLista[5].text.contains('!') && ora == cambi && (!lettore || (r.any((x) => x.contains('nome «lista 5»') && x.contains('FUOCO') && x.contains('!')) && [for (var i = 4; i < 9; i++) if (i != 5) i].every((i) => r.any((x) => x.contains('nome «lista $i»') && x.contains('valore «riga$i»'))))), ['passaggi da un campo a un altro: ${ora! - cambi!}', ...r]);
  lista.remove();
  await dopo(300);
  for (final v in [true, false]) {
    await vai(2);
    inFondo(2);
    await dopo(200);
    await canale.invokeMethod('segnato', '´');
    await dopo(200);
    gruppo.value = v;
    await dopo(400);
    await scrivi('è');
    await dopo(400);
    r = await due();
    vale('29 un accento a metà mentre il campo viene rifatto, ${v ? 'dentro' : 'fuori da'} un gruppo', testi[2].text == '${finali[2]}è', ['arrivato davvero «${testi[2].text}»', ...r]);
    testi[2].text = finali[2];
    await dopo(200);
  }
  // il terminale: prende la tastiera senza dire prima dove sta
  for (final f in fuochi) f.unfocus();
  await dopo(300);
  final presa = TextInput.attach(Grezzo(), const TextInputConfiguration())..show();
  await dopo(400);
  r = await due();
  vale('30 chi scrive senza dire dove sta non finisce nel campo di prima', r.any((x) => x.startsWith('chi riceve i tasti')) && !r.any((x) => x.startsWith('campo') && x.contains('FUOCO')), r);
  presa.close();
  await vai(2);
  await canale.invokeMethod('stacca');
  await dopo(200);
  await clic(2);
  inFondo(2);
  await dopo(200);
  await canale.invokeMethod('premi', 'k');
  await dopo(400);
  r = await due();
  vale('31 persa la vista che prende i tasti, al primo clic torna', testi[2].text == '${finali[2]}k' && (!lettore || r.any((x) => x.startsWith('campo 2') && x.contains('FUOCO'))), ['arrivato davvero «${testi[2].text}»', ...r]);
  for (var i = 0; i < 4; i++) testi[i].text = finali[i];
  final veri = [for (final t in testi) t.text];
  final bene = veri.join('|') == 'cortaxy|segreta|ciaoé|gia pieno';
  if (!bene) no++;
  stdout.writeln(bene ? 'scrittura giusta' : 'NO: scrittura sbagliata $veri');
  stdout.writeln(no == 0 ? 'TUTTO BENE' : 'NO IN TUTTO: $no');
  await stdout.flush();
  exit(0);
}
