// CondividOS: blocco dell'app con Face ID o Touch ID, solo su iOS.
// Il lato nativo è un canale in ios/Runner/AppDelegate.swift (LocalAuthentication):
// niente plugin, così Android e desktop non cambiano.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../common.dart';
import '../../models/platform_model.dart';

const kOptionBloccoApp = 'condividos-blocco-app';
const _canale = MethodChannel('it.condividos/blocco');

// ponytail: un minuto fuori dall'app senza richiesta, così si può passare a
// WhatsApp a copiare la password e tornare; se serve, diventerà un'opzione
const _tolleranza = Duration(minutes: 1);

class BloccoApp {
  static bool get attivo =>
      isIOS && bind.mainGetLocalOption(key: kOptionBloccoApp) == 'Y';

  static Future<void> imposta(bool attivo) =>
      bind.mainSetLocalOption(key: kOptionBloccoApp, value: attivo ? 'Y' : '');

  /// "Face ID", "Touch ID" o null se il telefono non ha la biometria configurata
  static Future<String?> biometria() async {
    if (!isIOS) return null;
    try {
      return await _canale.invokeMethod<String>('biometria');
    } catch (_) {
      return null;
    }
  }

  /// Face ID o Touch ID, con il codice del telefono come riserva
  static Future<bool> sblocca() async {
    try {
      return await _canale.invokeMethod<bool>(
              'sblocca', translate('app-lock-unlock')) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

/// Copre tutta l'app all'avvio e quando si torna dopo [_tolleranza].
class SchermoBloccato extends StatefulWidget {
  final Widget child;
  const SchermoBloccato({super.key, required this.child});

  @override
  State<SchermoBloccato> createState() => _SchermoBloccatoState();
}

class _SchermoBloccatoState extends State<SchermoBloccato>
    with WidgetsBindingObserver {
  late bool _bloccato = BloccoApp.attivo;
  DateTime? _uscita;
  bool _inCorso = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_bloccato) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sblocca());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // La richiesta di Face ID porta l'app solo in "inactive": qui non si riblocca
    if (state == AppLifecycleState.paused) {
      _uscita = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _uscita != null) {
      final fuori = DateTime.now().difference(_uscita!);
      _uscita = null;
      if (BloccoApp.attivo && fuori >= _tolleranza) {
        setState(() => _bloccato = true);
        _sblocca();
      }
    }
  }

  Future<void> _sblocca() async {
    if (_inCorso) return;
    _inCorso = true;
    final ok = await BloccoApp.sblocca();
    _inCorso = false;
    if (ok && mounted) setState(() => _bloccato = false);
  }

  @override
  Widget build(BuildContext context) {
    // Sempre lo stesso Stack: l'app sotto resta montata e una sessione aperta non si chiude
    return Stack(fit: StackFit.expand, children: [
      ExcludeSemantics(excluding: _bloccato, child: widget.child),
      if (_bloccato)
        Positioned.fill(
        child: Material(
          color: MyTheme.nero,
          child: SafeArea(
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SvgPicture.asset('assets/simbolo-su-scuro.svg', height: 56),
                const SizedBox(height: 28),
                ElevatedButton.icon(
                  onPressed: _sblocca,
                  icon: const Icon(Icons.lock_open_rounded, size: 18),
                  label: Text(translate('app-lock-unlock')),
                ),
              ]),
            ),
          ),
        ),
        ),
    ]);
  }
}
