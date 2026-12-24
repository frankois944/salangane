#include "CJNI.h"
#include <android/looper.h>
#include <stdint.h>
#include <unistd.h>

static int vider(int descripteur, int evenements, void *contexte) {
    // Le descripteur (un eventfd) reste levé tant qu'on ne l'a pas lu : sans cela, le fil de l'écran tourne à vide.
    // Il se lit avant de vider la file, pour ne pas perdre un travail ajouté entre les deux.
    uint64_t compte;
    (void)!read(descripteur, &compte, sizeof compte);
    _dispatch_main_queue_callback_4CF(NULL);
    return 1;
}
void ecouter_file_principale(void) {
    ALooper_addFd(ALooper_forThread(), _dispatch_get_main_queue_handle_4CF(), ALOOPER_POLL_CALLBACK, ALOOPER_EVENT_INPUT, vider, NULL);
}
