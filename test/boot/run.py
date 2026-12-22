"""Boots the prepared run directory under Firecracker and checks the guest.

usage: run.py <run directory>   (made by scripts/boot-test.sh)
"""

import base64
import ctypes
import json
import os
import socket
import subprocess
import sys
import time

PR_SET_PDEATHSIG, SIGKILL = 1, 9


def setting(name):
    return int(os.environ[name])


def die_with_parent():
    ctypes.CDLL(None).prctl(PR_SET_PDEATHSIG, SIGKILL)


def write_config():
    agent = f"mount -o ro /dev/vdb /mnt && exec python3 -I /mnt/agent.py {setting('BOOT_VSOCK_PORT')}"
    config = {
        "boot-source": {
            "kernel_image_path": "kernel",
            "boot_args": "console=ttyS0 reboot=k panic=-1 root=/dev/vda ro "
            f'init=/bin/sh -- -c "{agent}"',
        },
        "drives": [
            {"drive_id": name, "path_on_host": path, "is_root_device": False, "is_read_only": True}
            for name, path in (("root", "rootfs.ext4"), ("test", "test.ext4"))
        ],
        "machine-config": {"vcpu_count": setting("BOOT_VCPUS"), "mem_size_mib": setting("BOOT_MEM_MIB")},
        "vsock": {"guest_cid": 3, "uds_path": "v.sock"},
    }
    with open("vm.json", "w") as out:
        json.dump(config, out, indent=1)


class Machine:
    def __init__(self):
        if os.path.exists("v.sock"):
            os.unlink("v.sock")
        self.console = open("console.log", "wb")
        self.process = subprocess.Popen(
            ["./firecracker", "--no-api", "--config-file", "vm.json"],
            stdin=subprocess.DEVNULL,
            stdout=self.console,
            stderr=subprocess.STDOUT,
            preexec_fn=die_with_parent,
        )

    def connect(self, timeout):
        """A stream to the guest agent, through Firecracker's host socket."""
        end = time.monotonic() + setting("BOOT_TIMEOUT_S")
        while time.monotonic() < end:
            if self.process.poll() is not None:
                raise SystemExit(f"Firecracker ended with {self.process.returncode}")
            connection = socket.socket(socket.AF_UNIX)
            connection.settimeout(timeout)
            try:
                connection.connect("v.sock")
                connection.sendall(f"CONNECT {setting('BOOT_VSOCK_PORT')}\n".encode())
                stream = connection.makefile("rwb")
                if stream.readline().startswith(b"OK "):
                    return connection, stream
            except (FileNotFoundError, ConnectionError):
                pass
            connection.close()
            time.sleep(0.05)
        raise SystemExit("the guest did not answer on vsock")

    def run(self, title, command, echo=True):
        print(f"== {title}", flush=True)
        connection, stream = self.connect(setting("BOOT_COMMAND_TIMEOUT_S"))
        with connection, stream:
            stream.write(json.dumps({"command": command}).encode() + b"\n")
            stream.flush()
            reply = json.loads(stream.readline())
        if echo or reply["code"] != 0:
            print(reply["output"], end="", flush=True)
        if reply["code"] != 0:
            raise SystemExit(f"{title}: exit code {reply['code']}")
        return reply["output"]

    def stop(self):
        if self.process.poll() is None:
            try:
                connection, stream = self.connect(5)
                with connection, stream:
                    stream.write(b'{"poweroff": true}\n')
                    stream.flush()
                self.process.wait(10)
            except (SystemExit, OSError, subprocess.TimeoutExpired):
                self.process.kill()
        self.process.wait()
        self.console.close()


def check(machine):
    release = machine.run("the guest answers on vsock", "uname -r").strip()
    with open("kernel-release") as expected:
        if release != expected.read().strip():
            raise SystemExit(f"the guest runs kernel {release}")

    encoded = machine.run("kernel options of the running guest", "base64 -w0 /proc/config.gz", echo=False)
    with open("running.config.gz", "wb") as out:
        out.write(base64.b64decode(encoded))
    with open("running.config", "wb") as out:
        subprocess.run(["gzip", "-dc", "running.config.gz"], stdout=out, check=True)
    if subprocess.run(["bash", "check-kernel-config.sh", "running.config", "required.config"]).returncode:
        raise SystemExit("the kernel lacks a required option")

    machine.run(
        "root is read-only and the guest has no KVM",
        "findmnt -no FSTYPE,OPTIONS / | grep -E '^ext4 +ro(,|$)'; test ! -e /dev/kvm",
    )
    machine.run("nftables redirects IPv6", "python3 -I /mnt/nft_ipv6.py")
    machine.run("Node, Rust, uv and Bun start", "bash /mnt/tools.sh")


def main():
    os.chdir(sys.argv[1])
    write_config()
    machine = Machine()
    try:
        check(machine)
    except BaseException:
        machine.stop()
        with open("console.log", errors="replace") as console:
            print("== console (last lines)", *console.read().splitlines()[-40:], sep="\n")
        raise
    machine.stop()
    print("boot test passed")


main()
