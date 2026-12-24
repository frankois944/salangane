#pragma once
#include <jni.h>
#include <stdint.h>

/// Le fil principal de Swift, sur Linux, attend qu'on vide sa file : l'écran s'en charge (`Pont.swift`).
int _dispatch_get_main_queue_handle_4CF(void);
void _dispatch_main_queue_callback_4CF(void *_Nullable msg);
/// À appeler une fois, sur le fil de l'écran.
void ecouter_file_principale(void);
