/* Solo per capire: scrive nel registro ogni evento del mouse che arriva alla finestra dell'app su Linux (LD_PRELOAD).
   Dichiarazioni a mano, per non installare i file di sviluppo di GTK. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>
#include <time.h>
typedef struct { int tipo; void *w; signed char mandato; unsigned t; double x, y; void *assi; unsigned stato, b; void *d; double X, Y; } Bottone;
typedef struct { int tipo; void *w; signed char mandato; unsigned t; double x, y; void *assi; unsigned stato; short h; void *d; double X, Y; } Mosso;
typedef struct { int tipo; void *w; signed char mandato; void *sotto; unsigned t; double x, y, X, Y; int modo, dettaglio, fuoco; unsigned stato; } Passa;
typedef struct { int tipo; void *w; signed char mandato; int x, y, l, h; } Misura;
#define F(t, n, ...) ((t(*)(__VA_ARGS__))dlsym(RTLD_DEFAULT, #n))
static int spia(void *h, unsigned n, const char *v, void *nome) {
  void *e = F(void *, g_value_get_boxed, const void *)(v + 24), *o = F(void *, g_value_get_object, const void *)(v);
  const char *chi = F(const char *, g_type_name_from_instance, void *)(o);
  struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
  fprintf(stderr, "SPIA %ld %s %s ", t.tv_sec * 1000 + t.tv_nsec / 1000000, (char *)nome, chi);
  int k = *(int *)e;
  if (k >= 4 && k <= 7) { Bottone *b = e; fprintf(stderr, "tipo %d tasto %u in %.0f,%.0f schermo %.0f,%.0f stato %x mandato %d", k, b->b, b->x, b->y, b->X, b->Y, b->stato, b->mandato); }
  else if (k == 3) { Mosso *m = e; fprintf(stderr, "in %.0f,%.0f schermo %.0f,%.0f stato %x", m->x, m->y, m->X, m->Y, m->stato); }
  else if (k == 10 || k == 11) { Passa *p = e; fprintf(stderr, "in %.0f,%.0f modo %d dettaglio %d fuoco %d stato %x mandato %d", p->x, p->y, p->modo, p->dettaglio, p->fuoco, p->stato, p->mandato); }
  else if (k == 13) { Misura *m = e; fprintf(stderr, "%d,%d %dx%d", m->x, m->y, m->l, m->h); }
  else fprintf(stderr, "tipo %d", k);
  fputc('\n', stderr); fflush(stderr);
  return 1;
}
void *gtk_application_window_new(void *app) {
  void *w = ((void *(*)(void *))dlsym(RTLD_NEXT, "gtk_application_window_new"))(app);
  static const char *segnali[] = {"button-press-event", "button-release-event", "motion-notify-event", "enter-notify-event", "leave-notify-event", "configure-event", "focus-in-event", "focus-out-event", "grab-broken-event", 0};
  static int fatto;
  if (!fatto++) for (const char **s = segnali; *s; s++)
    F(unsigned long, g_signal_add_emission_hook, unsigned, unsigned, void *, const void *, void *)(F(unsigned, g_signal_lookup, const char *, unsigned long)(*s, F(unsigned long, gtk_widget_get_type, void)()), 0, spia, *s, 0);
  return w;
}
