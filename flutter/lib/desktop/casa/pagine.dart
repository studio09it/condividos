import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';

import 'impostazioni.dart';
import 'pagina_accesso.dart';
import 'pagina_avanzate.dart';
import 'pagina_collego.dart';
import 'pagina_generali.dart';
import 'pagina_info.dart';

/// CondividOS: le pagine delle impostazioni, senza quelle spente dalla
/// configurazione di fabbrica.
List<PaginaImp> pagineImpostazioni() => [
      for (final p in [
        PaginaGenerali(),
        PaginaAccesso(),
        PaginaCollego(),
        PaginaAvanzate(),
        PaginaInfo()
      ])
        if (p.per.any(DesktopSettingPage.tabKeys.contains)) p
    ];
