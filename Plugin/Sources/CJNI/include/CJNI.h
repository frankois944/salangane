#pragma once
#include <jni.h>
#include <stdint.h>

/// On Linux, Swift's main thread waits for someone to drain its queue: the screen takes care of it (`Bridge.swift`).
int _dispatch_get_main_queue_handle_4CF(void);
void _dispatch_main_queue_callback_4CF(void *_Nullable msg);
/// Call once, on the main thread.
void listen_to_main_queue(void);
/// Android throws away what an app prints: `print` writes to its log instead, under the name "Swift". Call once.
void print_to_log(void);
