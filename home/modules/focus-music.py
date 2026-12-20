#!/usr/bin/env python3
"""Loop one track while the niri desktop is empty and nothing else makes sound.

Two conditions gate playback, and both must hold:

  * no window is focused in niri (an "empty desktop"), and
  * no other application is producing audio.

Focus comes from niri's event stream; audio activity from PipeWire's monitor
stream (a Stream/Output/Audio node in the "running" state that is not ours).
mpv is kept alive and only paused/unpaused over its JSON IPC socket, so the
track resumes where it left off instead of restarting.
"""

import codecs
import json
import os
import selectors
import signal
import socket
import subprocess
import sys
import time

MUSIC = os.environ.get("FOCUS_MUSIC_FILE", "")
VOLUME = os.environ.get("FOCUS_MUSIC_VOLUME", "100")
# Name our own audio stream carries in the PipeWire graph; it is how the
# snapshot tells our music apart from everything else that might be playing.
OUR_CLIENT = "focus-music"
SOCKET = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "focus-music-mpv.sock")

# PipeWire emits a burst of property changes for one logical event; wait until
# the burst has been quiet for this long before taking a snapshot.
SETTLE_SECONDS = 0.3


def audio_streams_in_use():
    """True when a stream other than ours is producing audio right now."""
    dump = subprocess.run(
        ["pw-dump", "-N"], capture_output=True, text=True, timeout=10, check=True
    ).stdout
    if not dump.strip():
        return False
    for obj in json.loads(dump):
        if obj.get("type") != "PipeWire:Interface:Node":
            continue
        info = obj.get("info") or {}
        props = info.get("props") or {}
        # Only playback streams count: capture streams (a mic, the bar's
        # visualizer) must not silence the music.
        if props.get("media.class") != "Stream/Output/Audio":
            continue
        if info.get("state") != "running":
            continue
        if props.get("application.name") == OUR_CLIENT:
            continue
        return True
    return False


def connect_mpv(path, timeout=10.0):
    """Wait for mpv to create its IPC socket, then connect to it."""
    deadline = time.monotonic() + timeout
    while True:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            sock.connect(path)
        except OSError:
            sock.close()
            if time.monotonic() >= deadline:
                raise
            time.sleep(0.1)
            continue
        sock.settimeout(2.0)
        return sock


def set_paused(sock, paused):
    command = {"command": ["set_property", "pause", paused]}
    sock.sendall((json.dumps(command) + "\n").encode())
    try:
        sock.recv(4096)  # drain the reply so the IPC buffer never fills up
    except socket.timeout:
        pass


def focus_from_event(event):
    """Empty-desktop state from a niri event, or None if it says nothing about focus."""
    change = event.get("WindowFocusChanged")
    if change is None:
        return None
    return change["id"] is None


class LineReader:
    """Split a raw fd's bytes into lines.

    os.read is used instead of readline because the fd is also watched by a
    selector: buffered IO would swallow lines that select would then never
    report again.
    """

    def __init__(self, fd):
        self.fd = fd
        self.buffer = b""

    def read(self):
        chunk = os.read(self.fd, 65536)
        if not chunk:
            raise EOFError
        self.buffer += chunk
        *lines, self.buffer = self.buffer.split(b"\n")
        return lines


class JsonStream:
    """Decode a stream of concatenated JSON values (pw-dump --monitor output)."""

    def __init__(self, fd):
        self.fd = fd
        self.decoder = codecs.getincrementaldecoder("utf-8")()
        self.buffer = ""
        self.json = json.JSONDecoder()

    def read(self):
        chunk = os.read(self.fd, 65536)
        if not chunk:
            raise EOFError
        self.buffer += self.decoder.decode(chunk)
        values = []
        while True:
            stripped = self.buffer.lstrip()
            if not stripped:
                self.buffer = ""
                break
            try:
                value, end = self.json.raw_decode(stripped)
            except json.JSONDecodeError:
                break  # incomplete value; wait for more bytes
            values.append(value)
            self.buffer = stripped[end:]
        return values


def main():
    if not MUSIC or not os.path.isfile(MUSIC):
        print(f"focus-music: music file not found: {MUSIC!r}", file=sys.stderr)
        return 1

    # Turn SIGTERM into SystemExit so the finally block below runs and mpv
    # does not survive the service.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    signal.signal(signal.SIGINT, lambda *_: sys.exit(0))

    try:
        os.unlink(SOCKET)
    except FileNotFoundError:
        pass

    mpv = subprocess.Popen(
        [
            "mpv",
            "--no-config",
            "--no-video",
            "--no-terminal",
            "--loop-file=inf",
            "--pause",
            f"--volume={VOLUME}",
            f"--audio-client-name={OUR_CLIENT}",
            f"--input-ipc-server={SOCKET}",
            MUSIC,
        ]
    )

    try:
        sock = connect_mpv(SOCKET)
        paused = True

        niri = subprocess.Popen(["niri", "msg", "--json", "event-stream"], stdout=subprocess.PIPE)
        pipewire = subprocess.Popen(["pw-dump", "--monitor", "-N"], stdout=subprocess.PIPE)

        niri_lines = LineReader(niri.stdout.fileno())
        pw_stream = JsonStream(pipewire.stdout.fileno())

        def focused_window():
            out = subprocess.run(
                ["niri", "msg", "--json", "focused-window"],
                capture_output=True,
                text=True,
                check=True,
            ).stdout.strip()
            return json.loads(out) if out else None

        focus_empty = focused_window() is None
        other_audio = audio_streams_in_use()

        def reconcile():
            nonlocal paused
            want_pause = not (focus_empty and not other_audio)
            if want_pause != paused:
                set_paused(sock, want_pause)
                paused = want_pause

        reconcile()

        selector = selectors.DefaultSelector()
        selector.register(niri.stdout, selectors.EVENT_READ, "niri")
        selector.register(pipewire.stdout, selectors.EVENT_READ, "pipewire")

        dirty = False
        dirty_at = 0.0

        while True:
            # mpv dying produces no event on either stream; a short select
            # timeout lets the service notice and let systemd restart it.
            if mpv.poll() is not None:
                print("focus-music: mpv exited", file=sys.stderr)
                return 1

            timeout = 5.0
            if dirty:
                timeout = min(timeout, max(0.0, dirty_at + SETTLE_SECONDS - time.monotonic()))

            for key, _ in selector.select(timeout):
                try:
                    if key.data == "niri":
                        for line in niri_lines.read():
                            event = json.loads(line)
                            empty = focus_from_event(event)
                            if empty is None:
                                # Workspace switches and window closes can move
                                # focus without a WindowFocusChanged we trust;
                                # one cheap query settles it.
                                if "WorkspaceActivated" in event or "WindowClosed" in event:
                                    empty = focused_window() is None
                                else:
                                    continue
                            focus_empty = empty
                            reconcile()
                    else:
                        pw_stream.read()
                        dirty = True
                        dirty_at = time.monotonic()
                except EOFError:
                    print(f"focus-music: {key.data} stream ended", file=sys.stderr)
                    return 1

            if dirty and time.monotonic() >= dirty_at + SETTLE_SECONDS:
                dirty = False
                other_audio = audio_streams_in_use()
                reconcile()
    finally:
        mpv.terminate()
        try:
            mpv.wait(timeout=3)
        except subprocess.TimeoutExpired:
            mpv.kill()
        try:
            os.unlink(SOCKET)
        except FileNotFoundError:
            pass


if __name__ == "__main__":
    sys.exit(main())
