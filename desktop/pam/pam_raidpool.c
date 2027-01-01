/* Öffnet nach der Anmeldung den Schlüsselbund, auch wenn Gesicht oder Finger das Passwort ersetzt haben.
 * Entscheidet nie, ob jemand hineindarf: Jede Antwort ist PAM_IGNORE, die Anmeldung selbst bleibt unberührt.
 * Ein getipptes Passwort geht nur über eine Leitung an schluessel.py, nie auf eine Kommandozeile. */
#include <errno.h>
#include <security/pam_modules.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define HELFER "/usr/lib/raidpool-os/lib/schluessel.py"
#define FACH "raidpool-passwort"

static void weg(pam_handle_t *h, void *p, int e) {
    (void)h; (void)e;
    if (p) { explicit_bzero(p, strlen(p)); free(p); }
}

static int hier(pam_handle_t *h) {   /* nur am Anmeldebildschirm dieses Geräts */
    const void *s = NULL, *r = NULL;
    if (pam_get_item(h, PAM_SERVICE, &s) != PAM_SUCCESS || !s || strncmp(s, "gdm-", 4) || !strcmp(s, "gdm-launch-environment")) return 0;
    return pam_get_item(h, PAM_RHOST, &r) != PAM_SUCCESS || !r || !*(const char *)r;
}

static void ruf(pam_handle_t *h, const char *wann) {
    const void *pw = NULL;
    const char *wer = NULL;
    int l[2], st;
    if (!hier(h) || pam_get_user(h, &wer, NULL) != PAM_SUCCESS || !wer || *wer == '-') return;
    if (pam_get_data(h, FACH, &pw) != PAM_SUCCESS) pw = NULL;
    if (pipe(l)) return;
    struct sigaction neu = {.sa_handler = SIG_DFL}, alt, leise = {.sa_handler = SIG_IGN}, altp;
    sigaction(SIGCHLD, &neu, &alt);
    sigaction(SIGPIPE, &leise, &altp);
    pid_t k = fork();
    if (!k) {
        char *env[] = {"PATH=/usr/sbin:/usr/bin:/sbin:/bin", "LANG=C.UTF-8", NULL};
        dup2(l[0], 0);
        for (int i = 3; i < 256; i++) close(i);
        if (setgid(0) || setuid(0)) _exit(1);
        execle("/usr/bin/python3", "python3", "-I", HELFER, wann, wer, (char *)NULL, env);
        _exit(1);
    }
    close(l[0]);
    if (k > 0 && pw && write(l[1], pw, strlen(pw)) < 0) {}
    close(l[1]);
    while (k > 0 && waitpid(k, &st, 0) < 0 && errno == EINTR) {}
    sigaction(SIGCHLD, &alt, NULL);
    sigaction(SIGPIPE, &altp, NULL);
}

PAM_EXTERN int pam_sm_authenticate(pam_handle_t *h, int f, int c, const char **v) {
    const void *pw = NULL;
    (void)f; (void)c; (void)v;
    if (hier(h) && pam_get_item(h, PAM_AUTHTOK, &pw) == PAM_SUCCESS && pw && *(const char *)pw) {
        char *d = strdup(pw);
        if (d && pam_set_data(h, FACH, d, weg) != PAM_SUCCESS) weg(h, d, 0);
    }
    return PAM_IGNORE;
}
/* Beim Entsperren gibt es keine neue Sitzung, nur das hier */
PAM_EXTERN int pam_sm_setcred(pam_handle_t *h, int f, int c, const char **v) {
    const void *pw = NULL;
    (void)c; (void)v;
    if (!(f & PAM_DELETE_CRED) && pam_get_data(h, FACH, &pw) == PAM_SUCCESS && pw) ruf(h, "entsperrt");
    return PAM_IGNORE;
}
PAM_EXTERN int pam_sm_open_session(pam_handle_t *h, int f, int c, const char **v) {
    (void)f; (void)c; (void)v;
    ruf(h, "angemeldet");
    pam_set_data(h, FACH, NULL, NULL);   /* ab hier braucht es niemand mehr */
    return PAM_IGNORE;
}
PAM_EXTERN int pam_sm_close_session(pam_handle_t *h, int f, int c, const char **v) { (void)h; (void)f; (void)c; (void)v; return PAM_IGNORE; }
