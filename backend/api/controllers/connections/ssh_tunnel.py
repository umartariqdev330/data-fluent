"""SSH tunnels to databases that are only reachable through a bastion (jump) host.

`open_tunnel(config)` forwards a local port on 127.0.0.1 to the database host/port as seen from
the bastion, and yields a config that points at that local port. The bastion's host key is
checked against the fingerprint saved with the connection (remembered on the first successful
test, "trust on first use"), so a swapped server is refused.
"""

import base64
import hashlib
import io
import logging
import select
import socket
import threading
from contextlib import contextmanager
from dataclasses import replace

import paramiko

from .connectors import ConnectorError
from .security import ensure_host_allowed

logger = logging.getLogger(__name__)

KEY_TYPES = (paramiko.Ed25519Key, paramiko.ECDSAKey, paramiko.RSAKey)


@contextmanager
def open_tunnel(config):
    """Yield `config` unchanged, or a copy routed through the SSH tunnel when one is configured."""
    if not config.ssh_host:
        yield config
        return

    client = _connect(config)
    server = _ForwardServer(client.get_transport(), config.host, config.port)
    try:
        server.start()
        yield replace(config, host="127.0.0.1", port=server.port, tunneled=True)
    finally:
        server.stop()
        client.close()


def fetch_host_key_fingerprint(config):
    """The bastion's host key fingerprint (to remember on the first successful test)."""
    client = _connect(config, check_key=False)
    try:
        return fingerprint(client.get_transport().get_remote_server_key())
    finally:
        client.close()


def fingerprint(key):
    digest = hashlib.sha256(key.asbytes()).digest()
    return "SHA256:" + base64.b64encode(digest).decode().rstrip("=")


def _connect(config, check_key=True):
    ensure_host_allowed(config.ssh_host)
    client = paramiko.SSHClient()
    # Host keys are verified below against the saved fingerprint instead of a known_hosts file.
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    try:
        client.connect(
            config.ssh_host,
            port=config.ssh_port or 22,
            username=config.ssh_username,
            password=config.ssh_password or None,
            pkey=_private_key(config.ssh_private_key) if config.ssh_private_key else None,
            timeout=config.connect_timeout,
            banner_timeout=config.connect_timeout,
            auth_timeout=config.connect_timeout,
            allow_agent=False,
            look_for_keys=False,
        )
    except paramiko.AuthenticationException:
        raise ConnectorError("SSH login failed. Check the SSH username, password or key.") from None
    except (paramiko.SSHException, OSError) as exc:
        raise ConnectorError(f"Could not open the SSH tunnel: {str(exc)[:200]}") from None

    if check_key and config.ssh_host_key:
        seen = fingerprint(client.get_transport().get_remote_server_key())
        if seen != config.ssh_host_key:
            client.close()
            raise ConnectorError(
                "The SSH server's identity has changed since it was first used. If this is expected, "
                "clear the saved host key in the connection settings."
            )
    return client


def _private_key(text):
    for key_type in KEY_TYPES:
        try:
            return key_type.from_private_key(io.StringIO(text))
        except (paramiko.SSHException, ValueError):
            continue
    raise ConnectorError("The SSH private key could not be read (OpenSSH or PEM format, without a passphrase).")


class _ForwardServer:
    """Accepts local connections and relays each through an SSH "direct-tcpip" channel."""

    def __init__(self, transport, remote_host, remote_port):
        self.transport = transport
        self.remote = (remote_host, int(remote_port))
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.listen(8)
        self.port = self.sock.getsockname()[1]
        self._stopped = threading.Event()

    def start(self):
        threading.Thread(target=self._accept_loop, daemon=True, name="ssh-forward").start()

    def stop(self):
        self._stopped.set()
        try:
            self.sock.close()
        except OSError:
            pass

    def _accept_loop(self):
        while not self._stopped.is_set():
            try:
                local, peer = self.sock.accept()
            except OSError:
                return
            try:
                channel = self.transport.open_channel("direct-tcpip", self.remote, peer)
            except Exception as exc:  # the bastion refused the forward
                logger.warning("SSH forward to %s failed: %s", self.remote, exc)
                local.close()
                continue
            threading.Thread(target=_pump, args=(local, channel), daemon=True).start()


def _pump(local, channel):
    try:
        while True:
            readable, _, _ = select.select([local, channel], [], [], 1.0)
            if local in readable:
                data = local.recv(65536)
                if not data:
                    break
                channel.sendall(data)
            if channel in readable:
                data = channel.recv(65536)
                if not data:
                    break
                local.sendall(data)
    except OSError:
        pass
    finally:
        channel.close()
        local.close()
