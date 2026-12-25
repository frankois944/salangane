// For `funopen`.
#define _GNU_SOURCE
#include "CJNI.h"
#include <android/log.h>
#include <android/looper.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int drain(int descriptor, int events, void *context) {
    // The descriptor (an eventfd) stays raised until it is read: otherwise the main thread spins for nothing.
    // It is read before draining the queue, so as not to lose work added in between.
    uint64_t count;
    (void)!read(descriptor, &count, sizeof count);
    _dispatch_main_queue_callback_4CF(NULL);
    return 1;
}
static int log_text(void *context, const char *text, int count) {
    // One entry per line. Android cuts entries a little above 4000 characters.
    char line[4001];
    for (int start = 0; start < count;) {
        const char *end = memchr(text + start, '\n', count - start);
        int length = end ? (int)(end - text) - start : count - start;
        int kept = length < 4000 ? length : 4000;
        memcpy(line, text + start, kept);
        line[kept] = 0;
        __android_log_write(ANDROID_LOG_INFO, "Swift", line);
        start += kept + (end && kept == length);
    }
    return count;
}
void print_to_log(void) {
    // Without a thread nor a pipe: a line is in the log as soon as `print` returns, even if the app crashes or is paused right after.
    FILE *log = funopen(NULL, NULL, log_text, NULL, NULL);
    if (!log) return;
    setvbuf(log, NULL, _IOLBF, 4000);
    stdout = log;
}
void listen_to_main_queue(void) {
    ALooper_addFd(ALooper_forThread(), _dispatch_get_main_queue_handle_4CF(), ALOOPER_POLL_CALLBACK, ALOOPER_EVENT_INPUT, drain, NULL);
}
