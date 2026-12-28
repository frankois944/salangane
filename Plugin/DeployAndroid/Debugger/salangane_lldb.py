"""Lets Xcode run and debug the Android app, as if it were one of its own.

Xcode's debugger, LLDB, knows how to talk to an Android device, but Xcode does not know how to open an app there.
This file is read twice:
- by LLDB, before each run: it starts the relay below and connects LLDB to it;
- as a program, the relay: it sits between LLDB and `lldb-server`, on the device. Everything goes through unchanged,
  except "launch the program": it opens the app and answers with its process.

`swift package android --debug` writes `debugger.json`, which says which app, on which device.
"""
import json
import os
import socket
import subprocess
import sys
import threading
import time

try:
    import lldb
except ImportError:
    # The relay runs outside LLDB, and does not need it.
    lldb = None


# MARK: - In LLDB

STATE = r"^SwiftUI\\.State<.+>$"


class State:
    """What the debugger shows of a `@State`: its current value.

    LLDB has its own way for Apple's `State`, which fails on ours. And it does not open `StateBox`, where the value is, by itself.
    """

    def __init__(self, state, _):
        self.state, self.value = state, None

    def update(self):
        self.value = None
        initial, box = (self.state.GetChildMemberWithName(name) for name in ("initial", "box"))
        process, error, data = self.state.GetProcess(), lldb.SBError(), lldb.SBData()
        # LLDB gives no number for this optional: its content is read where it is.
        address = process.ReadPointerFromMemory(box.GetLoadAddress(), error)
        if error.Fail():
            return False
        # Before the first drawing, there is no box yet. In it, `value` comes first, after the 16 bytes every Swift object starts with.
        # Android writes a tag in the first byte of an address.
        address = (address & 0x00FF_FFFF_FFFF_FFFF) + 16 if address else initial.GetLoadAddress()
        content = process.ReadMemory(address, initial.GetByteSize(), error)
        # Never the initial value instead: it would pass for the current one.
        if error.Fail():
            return False
        data.SetDataWithOwnership(error, content, process.GetByteOrder(), process.GetAddressByteSize())
        # From the bytes and not from the address, which LLDB refuses for a Swift type.
        found = self.state.GetTarget().CreateValueFromData("wrappedValue", data, initial.GetType())
        if found.IsValid() and found.GetError().Success():
            self.value = found
        return False

    def num_children(self):
        return 1 if self.value else 0

    def get_child_index(self, name):
        return 0 if name == "wrappedValue" else -1

    def get_child_at_index(self, index):
        return self.value if index == 0 else None


def state_summary(state, _):
    provider = State(state.GetNonSyntheticValue(), None)
    provider.update()
    value = provider.value
    if not value:
        return "unreadable"
    # A number has a value, a text a summary; a structure has neither, and unfolds.
    return value.GetSummary() or value.GetValue() or ""


def __lldb_init_module(debugger, _):
    folder = os.environ["SALANGANE_DEBUGGER"]
    with open(os.path.join(folder, "debugger.json")) as file:
        settings = json.load(file)
    with open(os.path.join(folder, "relay.log"), "w") as log:
        relay = subprocess.Popen(["/usr/bin/python3", os.path.abspath(__file__), folder], stdin=subprocess.DEVNULL,
                                 stdout=subprocess.PIPE, stderr=log, start_new_session=True)
    port = relay.stdout.readline().decode().strip()
    if not port:
        print(f"Salangane: the relay did not start, see {folder}/relay.log")
        return
    for command in [
        # Java uses these signals for its own needs: stopping there would freeze the app for nothing.
        "process handle SIGSEGV SIGBUS SIGPIPE --notify false --pass true --stop false",
        # Both come from the way the relay enters the app (see `Link.ask`), not from the app: no reason to stop.
        "process handle SIGSTOP --notify false --pass false --stop false",
        "settings set target.process.stop-on-exec false",
        # LLDB would stop the app at each function Java compiles, thousands of times: the app slows down, and `lldb-server` can crash on Stop.
        "settings set plugin.jit-loader.gdb.enable off",
        f"settings set target.exec-search-paths \"{settings['symbols']}\"",
        f"type synthetic add --category salangane --regex \"{STATE}\" --python-class {__name__}.State",
        f"type summary add --category salangane --regex \"{STATE}\" --expand --python-function {__name__}.state_summary",
        "type category enable salangane",
        "platform select remote-linux",
        f"platform connect connect://127.0.0.1:{port}",
    ]:
        debugger.HandleCommand(command)


# MARK: - The relay

def packet(body):
    return b"$" + body + b"#%02x" % (sum(body) & 255)


class Device:
    def __init__(self, settings):
        self.adb_path, self.name, self.app, self.page = (settings[key] for key in ("adb", "device", "app", "page"))
        self.ports, self.servers = [], []

    def adb(self, *arguments):
        return subprocess.run([self.adb_path, "-s", self.name, *arguments], stdin=subprocess.DEVNULL, capture_output=True, text=True).stdout.strip()

    def forward(self, remote):
        port = self.adb("forward", "tcp:0", remote)
        self.ports.append(port)
        return int(port)

    def serve(self, mode):
        """Starts `lldb-server` as the app itself, the only one allowed to look inside, and connects to it."""
        name = f"salangane-{os.getpid()}-{len(self.servers)}"
        address = f"unix-abstract:///{name}"
        arguments = f"platform --server --listen {address}" if mode == "platform" else f"gdbserver {address}"
        self.servers.append(subprocess.Popen([self.adb_path, "-s", self.name, "shell", f"run-as {self.app} ./lldb-server {arguments}"],
                                             stdin=subprocess.DEVNULL, stdout=sys.stderr, stderr=sys.stderr))
        for _ in range(100):
            if name in self.adb("shell", "cat /proc/net/unix"):
                return socket.create_connection(("127.0.0.1", self.forward(f"localabstract:/{name}")))
            time.sleep(0.05)
        raise RuntimeError("lldb-server did not start on the device")

    def open_app(self):
        """Opens the app, which waits before running any of its code, and returns its process."""
        print(self.adb("shell", "am", "start", "-S", "-D", "-n", f"'{self.page}'"), file=sys.stderr, flush=True)
        for _ in range(200):
            process = self.adb("shell", "pidof", self.app)
            if process:
                threading.Thread(target=self.release, args=(process,), daemon=True).start()
                self.process = int(process.split()[0])
                return self.process
            time.sleep(0.05)
        raise RuntimeError(f"{self.app} did not open")

    def release(self, process):
        """The app waits for a Java debugger: one that says hello and asks for the version is enough. It must stay connected."""
        port = self.forward(f"jdwp:{process}")
        for _ in range(200):
            try:
                # Only answers once LLDB has let the app go on, which can take a while.
                java = socket.create_connection(("127.0.0.1", port), timeout=600)
                java.sendall(b"JDWP-Handshake")
                if java.recv(14) == b"JDWP-Handshake":
                    java.sendall(bytes([0, 0, 0, 11, 0, 0, 0, 1, 0, 1, 1]))
                    java.settimeout(None)
                    while java.recv(4096):
                        pass
                    return
            except OSError:
                pass
            time.sleep(0.3)

    def printed(self):
        """What the app prints, line by line: `print` in Swift, `println` in Kotlin. Both are in Android's log."""
        log = subprocess.Popen([self.adb_path, "-s", self.name, "logcat", f"--pid={self.process}", "-v", "raw", "-s", "Swift", "System.out", "System.err"],
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=sys.stderr)
        self.servers.append(log)
        for line in log.stdout:
            if not line.startswith(b"--------- beginning of "):
                yield line

    def close(self):
        for port in self.ports:
            self.adb("forward", "--remove", f"tcp:{port}")
        for server in self.servers:
            server.kill()


class Link:
    """One conversation between LLDB and `lldb-server`: the first for the device, then one for the app."""

    def __init__(self, lldb, device, mode):
        self.lldb, self.device, self.mode = lldb, device, mode
        self.acknowledges = True
        self.attaching, self.pauses = False, []
        # LLDB only accepts text from the app while it runs: the rest waits for the next "go on".
        self.running, self.texts, self.lock = False, [], threading.Lock()
        self.server = device.serve(mode)

    def run(self):
        threading.Thread(target=self.answers, daemon=True).start()
        waiting = b""
        while data := self.lldb.recv(1 << 16):
            waiting += data
            while waiting:
                # Outside a packet, single characters: "received", or "pause the app".
                if waiting[:1] != b"$":
                    self.server.sendall(waiting[:1])
                    waiting = waiting[1:]
                    continue
                end = waiting.find(b"#")
                if end < 0 or len(waiting) < end + 3:
                    break
                body, waiting = waiting[1:end], waiting[end + 3:]
                self.ask(body)

    def ask(self, body):
        if body.startswith(b"qLaunchGDBServer"):
            listener = socket.create_server(("127.0.0.1", 0))
            threading.Thread(target=lambda: guarded(lambda: Link(listener.accept()[0], self.device, "gdbserver").run()), daemon=True).start()
            return self.reply(b"pid:%d;port:%d;" % (os.getpid(), listener.getsockname()[1]))
        if self.mode == "gdbserver":
            if body.startswith((b"QEnvironment", b"QSetSTD", b"QSetWorkingDir", b"QSetDisableASLR", b"QLaunchArch", b"QSetDetachOnError", b"qLaunchSuccess")):
                # How to launch a program: Android decides for its apps.
                return self.reply(b"OK")
            if body.startswith(b"vRun"):
                body = b"vAttach;%x" % self.device.open_app()
                self.attaching = True
            elif self.pauses and body.startswith((b"c", b"vCont;c")):
                # LLDB goes on by itself after the pause of the attachment, then after the first one here. The app stays paused all along:
                # 1. "The program was replaced by another": LLDB, which believed in a program without libraries yet, looks at everything again.
                # 2. An ordinary pause: the launch is over, Xcode places its breakpoints, and the next "go on" is the real one.
                return self.reply(self.pauses.pop(0))
        if body.startswith(b"qSupported"):
            # Otherwise LLDB resumes "every process", which lldb-server refuses, and the session ends at once.
            body = body.replace(b"multiprocess+;", b"")
        self.server.sendall(packet(body))
        if self.mode == "gdbserver" and body.startswith((b"c", b"C", b"s", b"S", b"vCont;")):
            with self.lock:
                self.running = True
                self.show()
        if body == b"QStartNoAckMode":
            self.acknowledges = False

    def reply(self, body):
        with self.lock:
            self.lldb.sendall((b"+" if self.acknowledges else b"") + packet(body))

    def listen(self):
        for line in self.device.printed():
            with self.lock:
                self.texts.append(line)
                self.show()

    def show(self):
        if self.running:
            for text in self.texts:
                self.lldb.sendall(packet(b"O" + text.hex().encode()))
            self.texts = []

    def attached(self, answer):
        """The answer to the attachment describes the pause."""
        self.attaching = False
        if answer[1:2] != b"T":
            return answer
        threading.Thread(target=self.listen, daemon=True).start()
        # Without the details that say why: a launch pauses on 05, an attachment on 13, which would be sent back to the app.
        fields = [field for field in answer[4:-3].split(b";") if field and not field.startswith((b"reason:", b"jstopinfo:"))]
        pause = b"T05" + b";".join(fields) + b";"
        self.pauses = [pause + b"reason:exec;", pause]
        return packet(pause)

    def answers(self):
        try:
            waiting = b""
            while data := self.server.recv(1 << 16):
                waiting += data
                # Whole packets only: what the app prints goes between two of them.
                while waiting:
                    if waiting[:1] != b"$":
                        start = waiting.find(b"$")
                        whole, waiting = (waiting, b"") if start < 0 else (waiting[:start], waiting[start:])
                    else:
                        end = waiting.find(b"#")
                        if end < 0 or len(waiting) < end + 3:
                            break
                        whole, waiting = waiting[:end + 3], waiting[end + 3:]
                        if self.attaching:
                            whole = self.attached(whole)
                    with self.lock:
                        if self.running and whole[:2] in (b"$T", b"$S", b"$W", b"$X"):
                            self.running = False
                        self.lldb.sendall(whole)
            # The app is closed, or the device gone: LLDB must know.
            self.lldb.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass


def guarded(work):
    """An error must end the session: LLDB would otherwise wait forever for an answer."""
    try:
        work()
    except Exception as error:
        print(f"Salangane: {error}", file=sys.stderr, flush=True)
        finished.set()


finished = threading.Event()


def main(folder):
    with open(os.path.join(folder, "debugger.json")) as file:
        device = Device(json.load(file))
    listener = socket.create_server(("127.0.0.1", 0))
    print(listener.getsockname()[1], flush=True)
    listener.settimeout(30)

    def session():
        Link(listener.accept()[0], device, "platform").run()
        finished.set()

    threading.Thread(target=lambda: guarded(session), daemon=True).start()
    finished.wait()
    device.close()
    os._exit(0)


if __name__ == "__main__":
    main(sys.argv[1])
