/*
 * ios_main.mm - SDL3 + iOS entry point for the ROTTR native runtime.
 *
 * The game/user directories are sandbox-local. Users must place an owned
 * PC copy under the app Documents directory (or import it through a future
 * UIDocumentPicker-based launcher).
 */
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <SDL3/SDL.h>

#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/stat.h>

extern "C" {
#include "w64.h"
extern __thread uint8_t *w64_teb;
CPU *w64_cpu(void);
const char *w64_current_hostfn(void);
void w64_shutdown(int code);
}

extern "C" void w64_shutdown(int code)
{
    fprintf(stderr, "[ios] runtime exit %d\n", code);
    fflush(stderr);
    exit(code);
}

static void on_fault(int sig, siginfo_t *si, void *uc)
{
    (void)uc;
    w64_log_set_force(1);
    w64_log("[CRASH] ios signal=%d si_code=%d addr=%p last_hostfn=%s",
            sig, si ? si->si_code : 0, si ? si->si_addr : NULL,
            w64_current_hostfn());
    if (w64_teb)
        w64_backtrace(w64_cpu());
    fflush(stderr);
    _exit(128 + sig);
}

static void install_crash_handlers(void)
{
    static uint8_t altstack[1 << 18];
    stack_t ss = {};
    ss.ss_sp = altstack;
    ss.ss_size = sizeof altstack;
    if (sigaltstack(&ss, NULL) != 0)
        fprintf(stderr, "[ios] unable to install alternate signal stack\n");

    struct sigaction sa = {};
    sa.sa_sigaction = on_fault;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    const int signals[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT };
    for (int sig : signals) {
        if (sigaction(sig, &sa, NULL) != 0)
            fprintf(stderr, "[ios] unable to install handler for signal %d\n", sig);
    }
}

static void *game_thread(void *)
{
    w64_g925_stage("ios-game-thread-start");
    if (w64_load(w64_gamedir)) {
        w64_g925_stage("ios-w64-load-failed");
        fprintf(stderr, "[ios] cannot load ROTTR from %s\n", w64_gamedir);
        w64_shutdown(2);
    }
    w64_g925_stage("ios-w64-load-returned");
    int rc = w64_run_entry();
    w64_shutdown(rc);
    return NULL;
}

static bool SDLCALL lifecycle_watch(void *, SDL_Event *event)
{
    if (!event)
        return true;
    if (event->type == SDL_EVENT_WILL_ENTER_BACKGROUND) {
        w64_set_backgrounded(1);
    } else if (event->type == SDL_EVENT_DID_ENTER_FOREGROUND) {
        w64_set_backgrounded(0);
    }
    return true;
}

extern "C" int SDL_main(int argc, char **argv)
{
    (void)argc;
    (void)argv;

    NSFileManager *files = [NSFileManager defaultManager];
    NSURL *documents = [files URLForDirectory:NSDocumentDirectory
                                    inDomain:NSUserDomainMask
                           appropriateForURL:nil
                                      create:YES
                                       error:nil];
    NSURL *library = [files URLForDirectory:NSLibraryDirectory
                                   inDomain:NSUserDomainMask
                          appropriateForURL:nil
                                     create:YES
                                      error:nil];
    if (!documents || !library) {
        fprintf(stderr, "[ios] unable to locate app Documents/Library directories\n");
        return 2;
    }
    NSString *gameDir = [documents URLByAppendingPathComponent:@"game"].path;
    NSString *userDir = [library URLByAppendingPathComponent:@"rottr"].path;

    NSError *error = nil;
    if (![files createDirectoryAtPath:gameDir
          withIntermediateDirectories:YES
                           attributes:nil
                                error:&error]) {
        fprintf(stderr, "[ios] cannot create game directory: %s\n",
                error.localizedDescription.UTF8String);
        return 2;
    }
    error = nil;
    if (![files createDirectoryAtPath:userDir
          withIntermediateDirectories:YES
                           attributes:nil
                                error:&error]) {
        fprintf(stderr, "[ios] cannot create runtime directory: %s\n",
                error.localizedDescription.UTF8String);
        return 2;
    }
    NSString *gameExe = [gameDir stringByAppendingPathComponent:@"ROTTR.exe"];
    if (![files fileExistsAtPath:gameExe]) {
        fprintf(stderr, "[ios] copy your legally owned PC game to Files > On My iPhone/iPad > Rise of the Tomb Raider/game\n");
        return 2;
    }

    strlcpy(w64_gamedir, gameDir.UTF8String, sizeof w64_gamedir);
    strlcpy(w64_userdir, userDir.UTF8String, sizeof w64_userdir);
    if (chdir(w64_gamedir) != 0) {
        fprintf(stderr, "[ios] game directory is missing: %s\n", w64_gamedir);
        return 2;
    }

    extern void rottr_reg_defaults(void);
    rottr_reg_defaults();

    install_crash_handlers();
    NSString *logPath = [userDir stringByAppendingPathComponent:@"runtime.log"];
    setenv("W64_LOGFILE", logPath.UTF8String, 1);
    setenv("DXVK_STATE_CACHE_PATH", w64_userdir, 0);
    setenv("DXVK_LOG_PATH", w64_userdir, 0);
    setenv("DXVK_SHADER_CACHE_PATH", w64_userdir, 0);

    if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_GAMEPAD)) {
        fprintf(stderr, "[ios] SDL_Init failed: %s\n", SDL_GetError());
        return 2;
    }
    SDL_AddEventWatch(lifecycle_watch, NULL);

    SDL_Window *window = SDL_CreateWindow("Rise of the Tomb Raider",
                                          1920, 1080,
                                          SDL_WINDOW_FULLSCREEN |
                                          SDL_WINDOW_HIGH_PIXEL_DENSITY |
                                          SDL_WINDOW_VULKAN);
    if (!window) {
        fprintf(stderr, "[ios] SDL_CreateWindow failed: %s\n", SDL_GetError());
        return 3;
    }

    pthread_attr_t attrs;
    if (pthread_attr_init(&attrs) != 0) {
        fprintf(stderr, "[ios] cannot initialize game thread attributes\n");
        return 4;
    }
    if (pthread_attr_setstacksize(&attrs, 512u << 20) != 0) {
        pthread_attr_destroy(&attrs);
        fprintf(stderr, "[ios] cannot allocate the required 512 MiB game stack\n");
        return 4;
    }
    pthread_t thread;
    int threadError = pthread_create(&thread, &attrs, game_thread, NULL);
    pthread_attr_destroy(&attrs);
    if (threadError != 0) {
        fprintf(stderr, "[ios] cannot start game thread: %d\n", threadError);
        return 4;
    }

    for (;;) {
        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_EVENT_QUIT)
                w64_shutdown(0);
        }
        SDL_Delay(16);
    }
}
