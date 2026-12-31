#!/usr/bin/env python3
"""Owned synthetic VPN acceptance responder. No outbound sockets or arbitrary forwarding."""
import argparse
import base64
import datetime
import ipaddress
import json
import os
from pathlib import Path
import secrets
import socket
import socketserver
import ssl
import subprocess
import threading
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

TARGET = ipaddress.IPv4Address("192.0.2.42").packed
PORT = 443
HOST = "fixture.invalid"
BODY_SIZE = 65536

def exact(read, size):
    result = bytearray()
    while len(result) < size:
        part = read(size - len(result))
        if not part:
            raise EOFError
        result.extend(part)
    return bytes(result)

def accept_owned_destination(read, write):
    # The synthetic listener recognizes only SOCKS5 no-auth TCP CONNECT to one
    # reserved documentation address. It NEVER connects to that address.
    greeting = exact(read, 2)
    if greeting[0] != 5 or not 1 <= greeting[1] <= 16:
        return False
    methods = exact(read, greeting[1])
    if 0 not in methods:
        write(b"\x05\xff")
        return False
    write(b"\x05\x00")
    header = exact(read, 4)
    if header != b"\x05\x01\x00\x01":
        write(b"\x05\x07\x00\x01" + b"\x00" * 6)
        return False
    if exact(read, 6) != TARGET + PORT.to_bytes(2, "big"):
        write(b"\x05\x02\x00\x01" + b"\x00" * 6)
        return False
    write(b"\x05\x00\x00\x01" + b"\x00" * 6)
    return True

def expected_body(nonce):
    if len(nonce) != 64 or any(c not in "0123456789abcdef" for c in nonce):
        raise ValueError("Invalid synthetic nonce")
    prefix = nonce.encode("ascii") + b":"
    return prefix + b"x" * (BODY_SIZE - len(prefix))

def accept_nonce(read, write, nonce):
    header = bytearray()
    while not header.endswith(b"\r\n\r\n"):
        if len(header) >= 4096:
            return False
        header.extend(exact(read, 1))
    try:
        lines = header.decode("ascii").split("\r\n")
    except UnicodeDecodeError:
        return False
    if lines[0] != "POST /nonce HTTP/1.1":
        return False
    values = {}
    for line in lines[1:-2]:
        if ":" not in line:
            return False
        key, value = line.split(":", 1)
        key = key.lower()
        if key in values:
            return False
        values[key] = value.strip()
    if values != {"host": HOST, "content-length": str(BODY_SIZE), "connection": "close"}:
        return False
    body = exact(read, BODY_SIZE)
    if body != expected_body(nonce):
        return False
    write(b"HTTP/1.1 200 OK\r\nContent-Length: " + str(BODY_SIZE).encode("ascii") +
          b"\r\nConnection: close\r\n\r\n" + body)
    return True

def certificate():
    key = ec.generate_private_key(ec.SECP256R1())
    now = datetime.datetime.now(datetime.timezone.utc)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, HOST)])
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name)
            .public_key(key.public_key()).serial_number(x509.random_serial_number())
            .not_valid_before(now - datetime.timedelta(minutes=1))
            .not_valid_after(now + datetime.timedelta(hours=2))
            .add_extension(x509.BasicConstraints(ca=True, path_length=0), critical=True)
            .add_extension(x509.SubjectAlternativeName([x509.DNSName(HOST)]), critical=False)
            .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
            .sign(key, hashes.SHA256()))
    return key, cert

def server_context(key, cert):
    # Anonymous in-memory TLS key, no persistent key file.
    cfd = os.memfd_create("fixture-cert", os.MFD_CLOEXEC)
    kfd = os.memfd_create("fixture-key", os.MFD_CLOEXEC)
    try:
        os.write(cfd, cert.public_bytes(serialization.Encoding.PEM))
        os.write(kfd, key.private_bytes(serialization.Encoding.PEM,
                  serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        os.lseek(cfd, 0, os.SEEK_SET)
        os.lseek(kfd, 0, os.SEEK_SET)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_2
        ctx.load_cert_chain(f"/proc/self/fd/{cfd}", f"/proc/self/fd/{kfd}")
        return ctx
    finally:
        os.close(cfd)
        os.close(kfd)

def isolated():
    if os.geteuid() == 0 or {name for _, name in socket.if_nameindex()} != {"lo"}:
        raise SystemExit("Refusing non-isolated fixture network")
    for family in ("-4", "-6"):
        route = subprocess.run(["ip", family, "route", "show", "default"],
                               check=True, capture_output=True, text=True)
        if route.stdout.strip():
            raise SystemExit("Refusing namespace with a default route")

def serve(folder):
    isolated()
    folder = Path(folder)
    assert folder.is_dir()
    key, cert = certificate()
    _, wrong_cert = certificate()
    ctx = server_context(key, cert)
    nonce = secrets.token_hex(32)
    counts = {"accepted": 0, "nonce": 0, "rejected": 0}
    lock = threading.Lock()
    def receipt():
        # Only counters, not TLS inputs, profile data or payloads.
        tmp = folder / "counts.tmp"
        tmp.write_text(json.dumps(counts, sort_keys=True))
        os.replace(tmp, folder / "counts.json")
    def bump(name):
        with lock:
            counts[name] += 1
            receipt()
    class Handler(socketserver.BaseRequestHandler):
        def handle(self):
            self.request.settimeout(8)
            try:
                if not accept_owned_destination(self.request.recv, self.request.sendall):
                    bump("rejected")
                    return
                bump("accepted")
                with ctx.wrap_socket(self.request, server_side=True) as wrapped:
                    if accept_nonce(wrapped.recv, wrapped.sendall, nonce):
                        bump("nonce")
            except (OSError, EOFError, ValueError):
                # All failures are represented solely by missing/unchanged receipts.
                return
    class Server(socketserver.TCPServer):
        allow_reuse_address = False
    # Single bounded listener, no network egress and no outbound connect calls.
    with Server(("127.0.0.1", 0), Handler) as server:
        server.timeout = 2
        receipt()
        (folder / "fixture.tmp").write_text(json.dumps({
            "port": server.server_address[1],
            "nonce": nonce,
            "cert": base64.b64encode(cert.public_bytes(serialization.Encoding.DER)).decode("ascii"),
            "wrong_cert": base64.b64encode(wrong_cert.public_bytes(serialization.Encoding.DER)).decode("ascii"),
        }))
        os.replace(folder / "fixture.tmp", folder / "fixture.json")
        # A bounded time and connection count prevent an open-ended service.
        import time
        deadline = time.monotonic() + 300
        while time.monotonic() < deadline:
            if counts["accepted"] + counts["rejected"] >= 12:
                break
            server.handle_request()

def self_test():
    import io
    def exchange(data):
        reader, output = io.BytesIO(data), io.BytesIO()
        try:
            ok = accept_owned_destination(reader.read, output.write)
        except EOFError:
            ok = False
        return ok, output.getvalue()
    greet = b"\x05\x01\x00"
    req = b"\x05\x01\x00\x01" + TARGET + PORT.to_bytes(2, "big")
    assert exchange(greet + req)[0]
    assert not exchange(greet + req[:-1])[0]
    assert not exchange(greet + req[:-2] + b"\x00\x50")[0]
    assert not exchange(greet + req[:4] + b"\x7f\x00\x00\x01" + req[-2:])[0]
    assert not exchange(greet + b"\x05\x03\x00\x01" + req[4:])[0]
    assert not exchange(b"\x05\x01\x02")[0]
    nonce = "a" * 64
    header = (f"POST /nonce HTTP/1.1\r\nHost: {HOST}\r\nContent-Length: {BODY_SIZE}\r\nConnection: close\r\n\r\n").encode("ascii")
    def nonce_exchange(data):
        r, w = io.BytesIO(data), io.BytesIO()
        return accept_nonce(r.read, w.write, nonce), w.getvalue()
    valid, reply = nonce_exchange(header + expected_body(nonce))
    assert valid and reply.endswith(expected_body(nonce))
    assert not nonce_exchange(header + expected_body("b" * 64))[0]
    assert not nonce_exchange(header.replace(b"/nonce", b"/other") + expected_body(nonce))[0]
    assert not nonce_exchange(header.replace(b"Connection: close", b"Connection: close\r\nHost: fixture.invalid") + expected_body(nonce))[0]
    print("PASS: ten synthetic gateway/nonce parser assertions (no sockets, no VPN)")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--serve")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test and not args.serve:
        self_test()
    elif args.serve and not args.self_test:
        serve(args.serve)
    else:
        parser.error("Select exactly one mode")
