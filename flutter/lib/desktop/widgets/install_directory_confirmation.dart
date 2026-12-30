import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/casa/finestrelle.dart';
import 'package:flutter_hbb/desktop/casa/stile.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:path/path.dart' as path;

const _nonemptyDirectoryWarning = 'install-directory-not-empty-tip';

/// CondividOS: se nella cartella c'è già qualcosa, installare lo può cancellare:
/// si chiede prima.
Future<bool> confirmInstallDirectory(String targetPath) async {
  final dove = Align(
      alignment: AlignmentDirectional.centerStart,
      child: SelectableText(targetPath, textDirection: TextDirection.ltr));
  try {
    if (!await _needsDirectoryWarning(targetPath)) return true;
  } on FileSystemException catch (error) {
    debugPrint('Failed to inspect installation directory: $error');
    await modulo(
        titolo: translate('The folder cannot be read'),
        altro: (_, __) => [dove, Sbaglio(_motivo(error))],
        grigio: 'Close');
    return false;
  }
  var confirmed = false;
  await modulo(
      titolo: translate('Install in this folder?'),
      spiega: translate(_nonemptyDirectoryWarning),
      altro: (_, __) => [dove],
      rosso: true,
      pulsante: translate('Install here'),
      fai: (_) async {
        confirmed = true;
        return null;
      });
  return confirmed;
}

/// Il motivo come lo dice il sistema, che parla la lingua di chi lo usa.
String _motivo(Object? error) =>
    error is FileSystemException && error.osError != null
        ? error.osError!.message
        : '$error';

Future<bool> _needsDirectoryWarning(String directoryPath) async {
  // CondividOS: fino alla 1.5.6 il programma installato si chiamava ancora
  // rustdesk.exe, e l'app non lo riconosce. Il nome della cartella dice che è
  // il nostro: Windows può proporre anche quella di un vecchio RustDesk
  if (path.equals(directoryPath, bind.installInstallPath()) &&
      (bind.mainIsInstalled() ||
          path.equals(path.basename(directoryPath), appName) &&
              await File(path.join(directoryPath, 'rustdesk.exe')).exists())) {
    return false;
  }
  final directory = Directory(directoryPath);
  return await directory.exists() &&
      !await directory.list(followLinks: false).isEmpty;
}

/// La stessa cosa detta subito, sotto la cartella scelta.
class InstallDirectoryWarning extends StatefulWidget {
  InstallDirectoryWarning({required this.directoryPath})
      : super(key: ValueKey(directoryPath));

  final String directoryPath;

  @override
  State<InstallDirectoryWarning> createState() =>
      _InstallDirectoryWarningState();
}

class _InstallDirectoryWarningState extends State<InstallDirectoryWarning> {
  late final Future<bool> _needsWarning =
      _needsDirectoryWarning(widget.directoryPath);

  @override
  Widget build(BuildContext context) {
    final c = Colori.di(context);
    return FutureBuilder<bool>(
      future: _needsWarning,
      builder: (context, snapshot) {
        if (!snapshot.hasError && snapshot.data != true) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(
              liveRegion: true,
              child: Text(
                  snapshot.hasError
                      ? '${translate('The folder cannot be read')}. ${_motivo(snapshot.error)}'
                      : translate(_nonemptyDirectoryWarning),
                  style: inter(13,
                      colore: snapshot.hasError ? c.rosso : c.ambra))),
        );
      },
    );
  }
}
