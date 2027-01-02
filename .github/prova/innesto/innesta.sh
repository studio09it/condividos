#!/bin/bash
# innesta.sh <MainFlutterWindow.swift> : le correzioni per VoiceOver dentro l'app già installata in /Applications, senza ricostruirla: un minuto invece di un'ora.
# SOLO su una macchina usa e getta: rifirma l'app. Le prove poi la lanciano con la libreria caricata (STALLO in base.py)
set -e
Q="$(cd "$(dirname "$0")" && pwd)"; T=$(mktemp -d)
cat > "$T/flutter.h" <<'H'
#import <AppKit/AppKit.h>
@interface FlutterEngine : NSObject
- (BOOL)runWithEntrypoint:(nullable NSString*)entrypoint;
@end
@interface FlutterViewController : NSViewController
@end
@interface FlutterMethodCall : NSObject
@property(readonly, nonatomic, nonnull) NSString* method;
@property(readonly, nonatomic, nullable) id arguments;
@end
H
printf 'import Cocoa\nclass MainFlutterWindow {\n//CORREZIONI\n}\n@_cdecl("correggi") public func correggi() { MainFlutterWindow.correzioni() }\n' > "$T/modello.swift"
python3 "$Q/correzioni.py" "$1" "$T/modello.swift" "$T/innesto.swift"
# i programmi che l'app lancia non devono ereditarla
printf '#include <stdlib.h>\nvoid correggi(void);\n__attribute__((constructor)) static void via(void) { unsetenv("DYLD_INSERT_LIBRARIES"); correggi(); }\n' > "$T/via.c"
clang -c "$T/via.c" -o "$T/via.o"
swiftc -O -emit-library -module-name innesto -import-objc-header "$T/flutter.h" -Xlinker -undefined -Xlinker dynamic_lookup "$T/innesto.swift" "$T/via.o" -o "${USCITA:-/tmp/innesto.dylib}"
[ -n "$USCITA" ] || codesign -f -s - /Applications/CondividOS.app
echo "innestate le correzioni di $1"
