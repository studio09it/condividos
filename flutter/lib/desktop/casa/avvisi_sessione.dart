import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/piano.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:get/get.dart';

import 'barra_sessione.dart' show barraInBasso;
import 'collegarsi.dart';
import 'menu.dart';
import 'pezzi.dart';

// CondividOS: gli avvisi sopra l'immagine. Il collegamento va avanti: si
// leggono, e se serve si fa qualcosa.

class Avviso {
  const Avviso(this.testo, {this.sotto = '', this.tasto});
  final String testo, sotto;
  final (String, VoidCallback)? tasto;
}

/// In una finestra bassa l'avviso, la foto e la chat insieme non ci stanno:
/// l'avviso aspetta che la foto sia salvata o chiusa.
bool avvisoAspetta(BuildContext context, FFI ffi) =>
    ffi.chatModel.chatAperta.value &&
    FfiModel.fotoPronta.value == ffi.sessionId &&
    MediaQuery.sizeOf(context).height < 650;

/// L'ultimo avviso di [ffi], o i minuti che stanno per finire. Uno alla volta,
/// sotto la barra; fuori dalla striscia i clic passano.
class AvvisiSessione extends StatelessWidget {
  const AvvisiSessione(this.ffi, {Key? key}) : super(key: key);
  final FFI ffi;

  /// Dice quanto è alta la [striscia]; null se non c'è.
  void _misura(BuildContext? striscia) =>
      WidgetsBinding.instance.addPostFrameCallback((_) =>
          ffi.collegarsi.altoAvviso.value = striscia != null && striscia.mounted
              ? striscia.size?.height ?? 0
              : 0);

  @override
  Widget build(BuildContext context) => Obx(() {
        final avvisi = ffi.collegarsi.avvisi, minuti = minutiInFine.value;
        final sopra = barraInBasso(ffi).value ? 12.0 : 60.0;
        if (avvisoAspetta(context, ffi)) return const SizedBox.shrink();
        final Avviso avviso;
        final VoidCallback chiudi;
        if (avvisi.isNotEmpty) {
          final etichetta = avvisi.keys.last;
          avviso = avvisi[etichetta]!;
          chiudi = () => avvisi.remove(etichetta);
        } else if (minuti > 0) {
          avviso = Avviso(
              minuti > 1
                  ? traduci('Minutes left for today: {}.', minuti)
                  : translate('Less than a minute of free time left today'),
              tasto: (translate('Upgrade to Pro'), passaAPro));
          chiudi = () => minutiInFine.value = minutiLetti;
        } else {
          _misura(null);
          return const SizedBox.shrink();
        }
        return LayoutBuilder(builder: (context, c) {
          final stretta = c.maxWidth < 600;
          return Align(
              alignment: Alignment.topCenter,
              child: Padding(
                  padding: EdgeInsets.fromLTRB(12, sopra, 12, 0),
                  child: Builder(builder: (context) {
                    _misura(context);
                    return Striscia(
                        icona: 'avviso',
                        ambra: true,
                        sopra: true,
                        largo: stretta ? c.maxWidth - 24 : null,
                        testo: avviso.testo,
                        sotto: avviso.sotto,
                        pulsante: avviso.tasto?.$1 ?? '',
                        vai: avviso.tasto?.$2,
                        chiudi: chiudi);
                  })));
        });
      });
}
