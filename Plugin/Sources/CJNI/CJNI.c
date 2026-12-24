#include "CJNI.h"
#include <android/looper.h>
#include <stdint.h>
#include <unistd.h>

static int drain(int descriptor, int events, void *context) {
    // The descriptor (an eventfd) stays raised until it is read: otherwise the main thread spins for nothing.
    // It is read before draining the queue, so as not to lose work added in between.
    uint64_t count;
    (void)!read(descriptor, &count, sizeof count);
    _dispatch_main_queue_callback_4CF(NULL);
    return 1;
}
void listen_to_main_queue(void) {
    ALooper_addFd(ALooper_forThread(), _dispatch_get_main_queue_handle_4CF(), ALOOPER_POLL_CALLBACK, ALOOPER_EVENT_INPUT, drain, NULL);
}
