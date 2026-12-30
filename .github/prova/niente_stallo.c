/* Solo per la prova su Linux, caricata con LD_PRELOAD nel processo dell'app.
   Il motore di Flutter chiede a sé stesso, via D-Bus, dove sta la sua finestra e resta fermo 25 secondi ad aspettarsi:
   così nessuno può leggere i posti dei pulsanti. Qui quella sola domanda torna subito vuota. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <string.h>
extern const char *dbus_message_get_member(void *);
void *dbus_connection_send_with_reply_and_block(void *c, void *m, int t, void *e) {
  static void *(*vera)(void *, void *, int, void *);
  if (!vera) vera = dlsym(RTLD_NEXT, "dbus_connection_send_with_reply_and_block");
  const char *n = dbus_message_get_member(m);
  return n && !strcmp(n, "GetExtents") ? 0 : vera(c, m, t, e);
}
