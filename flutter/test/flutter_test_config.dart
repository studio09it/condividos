import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// CondividOS: rifà i conti del motore su quello che si manda al lettore di
/// schermo. Se anche un pezzo solo non è figlio di nessuno, su Mac e Windows il
/// motore butta via tutto il resto e la finestra resta senza parole.
class _Parole implements SemanticsUpdateBuilder {
  static final noti = <int, List<int>>{};
  static final errori = <String>[];
  final pezzi = <int, List<int>>{};
  final nomi = <int, String>{};

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName != #updateNode) return;
    final a = i.namedArguments, id = a[#id] as int;
    pezzi[id] = [...a[#childrenInTraversalOrder] as List<int>];
    nomi[id] = a[#label] as String;
  }

  @override
  SemanticsUpdate build() {
    final tutti = {...noti, ...pezzi}, visti = <int>{};
    void giu(int n) {
      if (visti.add(n)) (tutti[n] ?? const <int>[]).forEach(giu);
    }

    giu(0);
    final orfani = pezzi.keys.where((n) => !visti.contains(n));
    if (orfani.isNotEmpty) {
      errori.add([for (final n in orfani) '$n «${nomi[n]}»'].join(', '));
    }
    noti.clear();
    for (final n in visti) {
      if (tutti.containsKey(n)) noti[n] = tutti[n]!;
    }
    return SemanticsUpdateBuilder().build();
  }
}

class _Prove extends AutomatedTestWidgetsFlutterBinding {
  @override
  SemanticsUpdateBuilder createSemanticsUpdateBuilder() => _Parole();
}

Future<void> testExecutable(FutureOr<void> Function() prove) async {
  _Prove();
  setUp(() {
    _Parole.noti.clear();
    _Parole.errori.clear();
  });
  tearDown(() => expect(_Parole.errori, isEmpty,
      reason: 'il lettore di schermo resta senza parole'));
  await prove();
}
