"""Proves that an nftables rule redirects IPv6 connections in the guest.

A connection to a documentation address behind a dead TUN device must fail
without the rule and reach a local listener with it.
"""

import socket
import subprocess

TARGET, TARGET_PORT, LISTEN_PORT = "2001:db8::2", 80, 15001
SOL_IPV6, IP6T_SO_ORIGINAL_DST = 41, 80


def sh(command):
    subprocess.run(command.split(), check=True)


def connect():
    client = socket.socket(socket.AF_INET6, socket.SOCK_STREAM)
    client.settimeout(2)
    client.connect((TARGET, TARGET_PORT))
    return client


sh("ip link set lo up")
sh("ip tuntap add mode tun name test0")
sh("ip link set test0 up")
sh("ip -6 addr add 2001:db8::1/64 dev test0 nodad")

listener = socket.socket(socket.AF_INET6, socket.SOCK_STREAM)
listener.bind(("::1", LISTEN_PORT))
listener.listen()
listener.settimeout(5)

try:
    connect()
except OSError as error:
    print(f"without the rule: {error}")
else:
    raise SystemExit("the connection succeeded without a redirect rule")

sh("nft add table ip6 test")
sh("nft add chain ip6 test output { type nat hook output priority -100 ; }")
sh(f"nft add rule ip6 test output tcp dport {TARGET_PORT} redirect to :{LISTEN_PORT}")

client = connect()
server, _ = listener.accept()
original = server.getsockopt(SOL_IPV6, IP6T_SO_ORIGINAL_DST, 28)
address = socket.inet_ntop(socket.AF_INET6, original[8:24])
port = int.from_bytes(original[2:4], "big")
if (address, port) != (TARGET, TARGET_PORT):
    raise SystemExit(f"redirected connection reports [{address}]:{port}")
client.sendall(b"ping")
if server.recv(4) != b"ping":
    raise SystemExit("no data through the redirected connection")
print(f"with the rule: [{address}]:{port} reached the listener on port {LISTEN_PORT}")
