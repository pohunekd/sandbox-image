"""PID 1 of the test machine: runs the commands the host sends over vsock.

Part of the boot test only, never of the image. usage: agent.py <vsock port>
"""

import ctypes
import json
import os
import socket
import subprocess
import sys

LINUX_REBOOT_CMD_RESTART = 0x01234567


def mount(source, target, kind):
    os.makedirs(target, exist_ok=True)
    subprocess.run(["mount", "-t", kind, source, target], check=True)


def main():
    mount("proc", "/proc", "proc")
    mount("sys", "/sys", "sysfs")
    mount("tmp", "/tmp", "tmpfs")
    mount("run", "/run", "tmpfs")
    server = socket.socket(socket.AF_VSOCK, socket.SOCK_STREAM)
    server.bind((socket.VMADDR_CID_ANY, int(sys.argv[1])))
    server.listen()
    while True:
        connection, _ = server.accept()
        with connection, connection.makefile("rwb") as stream:
            request = json.loads(stream.readline())
            if request.get("poweroff"):
                os.sync()
                ctypes.CDLL(None).reboot(LINUX_REBOOT_CMD_RESTART)
            done = subprocess.run(
                ["/bin/bash", "-euo", "pipefail", "-c", request["command"]],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                env={"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/tmp", "LANG": "C.UTF-8"},
            )
            reply = {"code": done.returncode, "output": done.stdout.decode(errors="replace")}
            stream.write(json.dumps(reply).encode() + b"\n")


main()
