import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:flutter_hbb/native/win32.dart'
    if (dart.library.html) 'package:flutter_hbb/web/win32.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;

import 'barra.dart';

// CondividOS: la finestra di chi riceve un collegamento, vista da fuori: quanto
// è grande, dove sta e quando si riduce a una striscia.

/// Ridotta a una striscia: si vede solo chi è collegato, e si può scollegare.
final cmStretta = false.obs;

/// Appena nessuno la usa si riduce da sola. Falso se l'ha ingrandita chi è
/// davanti al computer: allora la riduce lui.
bool cmRiposa = false;

/// La scheda che sta aprendo chi è davanti al computer: non compare da sola.
int? cmAperta;

/// Windows: chi ha la tastiera (0: questa finestra) e come la si dà. Nelle prove
/// sono finti.
var cmTastiera = finestraConTastiera_, cmDaiTastiera = daiTastiera_;

/// Dove si stava scrivendo prima che comparisse questa finestra.
int _prima = 0;

/// Segna dove si sta scrivendo, per ridargli la tastiera quando si riduce.
void cmRicorda() {
  if (!isWindows) return;
  final altra = cmTastiera();
  if (altra != 0) _prima = altra;
}

/// Dà alla finestra una [misura] senza spostarle l'angolo in alto a destra, e
/// senza farla uscire dallo schermo in cui sta. Nell'angolo dello schermo le
/// lascia sopra lo spazio di [libero].
Future<void> misuraCm(Size misura, {double libero = 0}) async {
  final m = await cheEntri(misura.width, misura.height);
  try {
    final ora = await window_size.getWindowInfo();
    final area = ora.screen!.visibleFrame;
    // finestra e schermo su Windows sono in pixel veri
    final scala = isWindows ? ora.scaleFactor : 1.0, s = m * scala;
    final alto = ora.frame.right > area.right - 150 * scala
        ? max(ora.frame.top, area.top + libero * scala)
        : ora.frame.top;
    // posto e misura insieme: in due volte la finestra passerebbe per un altro
    // schermo, che può avere un'altra scala
    window_size.setWindowFrame(Rect.fromLTWH(
        (ora.frame.right - s.width)
            .clamp(area.left, area.right - s.width)
            .toDouble(),
        alto.clamp(area.top, area.bottom - s.height).toDouble(),
        s.width,
        s.height));
  } catch (e) {
    debugPrint('Finestra di chi riceve: $e');
    await windowManager.setSizeAlignment(m, Alignment.topRight);
  }
}

/// Grande e in alto a destra, nello schermo in cui sta il puntatore.
Future<void> cmInAngolo() async {
  if (cmStretta.isTrue) {
    cmStretta.value = false;
    await _semafori(true);
  }
  await windowManager.setSizeAlignment(
      await cheEntri(kConnectionManagerWindowSize.width,
          kConnectionManagerWindowSize.height),
      Alignment.topRight);
}

Future<void> _semafori(bool visibili) async {
  if (!isMacOS) return;
  await windowManager.setTitleBarStyle(TitleBarStyle.hidden,
      windowButtonVisibility: visibili);
}

/// Con Wayland il posto lo decide il sistema: più larga di prima, la striscia
/// uscirebbe dallo schermo a destra.
Size get _striscia => Size(
    isLinux && bind.mainCurrentIsWayland()
        ? kConnectionManagerWindowSize.width
        : kConnectionManagerStripSize.width,
    kConnectionManagerStripSize.height);

bool _cambia = false;

/// Porta la finestra a [cmStretta], anche se intanto cambia ancora.
Future<void> _applica() async {
  if (_cambia) return;
  _cambia = true;
  try {
    bool fatta;
    do {
      fatta = cmStretta.value;
      // sulla striscia i semafori starebbero sopra al nome
      await _semafori(!fatta);
      // la striscia resta lì a lungo: a filo dell'angolo coprirebbe i pulsanti
      // di una finestra a tutto schermo, e chi è collegato non li premerebbe più
      await misuraCm(fatta ? _striscia : kConnectionManagerWindowSize,
          libero: fatta ? 44 : 0);
    } while (fatta != cmStretta.value);
  } catch (e) {
    debugPrint('Striscia: $e');
  } finally {
    _cambia = false;
  }
}

/// Torna grande. [daSola] quando lo chiede qualcosa che è successo (una
/// richiesta, un messaggio, una chiamata) e non chi è davanti al computer: poi
/// si riduce di nuovo.
Future<void> cmAllarga({bool daSola = false}) async {
  if (cmStretta.isFalse) return;
  cmStretta.value = false;
  cmRiposa = daSola;
  // ridotta a icona non prende la misura nuova
  if (stateGlobal.isMinimized) await windowManager.restore();
  await _applica();
}

/// Si riduce a una striscia in alto, che resta in vista. [daSola] se non l'ha
/// chiesto chi è davanti al computer.
Future<void> cmRiduci({bool daSola = false}) async {
  if (cmStretta.isTrue) return;
  // Con la barra del sistema (Windows 7) la striscia non ci sta. Su Linux
  // terrebbe la tastiera che la finestra si è presa comparendo: lì la ridà solo
  // il sistema, quando la finestra se ne va.
  if (kUseCompatibleUiMode || isLinux && daSola) {
    // se la riapre chi è davanti al computer, resta aperta
    cmRiposa = false;
    return windowManager.minimize();
  }
  cmStretta.value = true;
  if (gFFI.chatModel.isShowCMSidePage) gFFI.chatModel.toggleCMSidePage();
  await _applica();
  // Comparendo si è presa la tastiera. A una finestra ridotta a icona la toglie
  // Windows; la striscia resta in vista, e deve ridarla lei.
  if (isWindows && cmStretta.isTrue && cmTastiera() == 0) cmDaiTastiera(_prima);
}
