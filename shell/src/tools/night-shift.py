"""Start hyprsunset without replacing another client's working IPC socket."""
import errno
import os
from pathlib import Path
import select
import signal
import socket
import sys


def listening_inodes(path):
    result = set()
    for line in Path("/proc/net/unix").read_text(errors="replace").splitlines():
        fields = line.split(maxsplit=7)
        if len(fields) == 8 and fields[7] == path and fields[3] == "00010000":
            result.add("socket:[" + fields[6] + "]")
    return result


def retire_orphan(pid, sockets):
    # A second hyprsunset can unlink the first listener before failing to
    # acquire CTM control. Only retire a detached Quickintosh instance.
    proc = Path("/proc") / str(pid)
    with os.fdopen(os.pidfd_open(pid), "rb", buffering=0) as handle:
        if proc.stat().st_uid != os.getuid() or (proc / "exe").resolve(strict=True).name != "hyprsunset":
            return
        parent = int((proc / "stat").read_text().split()[3])
        if parent != 1 and (Path("/proc") / str(parent) / "comm").read_text().strip() != "systemd":
            return
        if b"QUICKINTOSH_ISOLATED=1" not in (proc / "environ").read_bytes().split(b"\0"):
            return
        if not any(os.readlink(fd) in sockets for fd in (proc / "fd").iterdir()):
            return
        signal.pidfd_send_signal(handle.fileno(), signal.SIGTERM)
        select.select([handle], [], [], 2)


def main():
    path = f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.hyprsunset.sock"
    sockets = listening_inodes(path)
    if sockets:
        with socket.socket(socket.AF_UNIX) as client:
            client.settimeout(1)
            status = client.connect_ex(path)
        if status == 0:
            return 10  # Use the existing client via IPC.
        if status not in (errno.ECONNREFUSED, errno.ENOENT):
            return 1
        for proc in Path("/proc").glob("[0-9]*"):
            try:
                if (proc / "comm").read_text().strip() == "hyprsunset":
                    retire_orphan(int(proc.name), sockets)
            except (FileNotFoundError, ProcessLookupError, PermissionError):
                continue
        if listening_inodes(path):
            return 1
    os.execlp("hyprsunset", "hyprsunset", "--temperature", sys.argv[1])


if __name__ == "__main__":
    sys.exit(main())
