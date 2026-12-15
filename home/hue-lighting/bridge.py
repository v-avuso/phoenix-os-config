"""Find the paired Hue Bridge again after its LAN address changes.

Huenicorn reads a fixed `bridgeAddress` and only reports a timeout when the
bridge moves (new router, DHCP lease or subnet). The controller checks the
address before each start and, if the paired bridge no longer answers there,
scans directly connected IPv4 networks for it.
"""
from concurrent.futures import ThreadPoolExecutor
import ipaddress
import json
import socket
import ssl
import urllib.request

# Hue bridges use a self-signed certificate; Huenicorn also skips verification.
_TLS = ssl.create_default_context()
_TLS.check_hostname = False
_TLS.verify_mode = ssl.CERT_NONE
_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}),
                                      urllib.request.HTTPSHandler(context=_TLS))
# Wider networks would make one start probe thousands of hosts.
MIN_PREFIX = 22


def _get(address, path, timeout):
    try:
        with _OPENER.open("https://" + address + path, timeout=timeout) as reply:
            return json.load(reply)
    except (OSError, ValueError):
        return None


def public_id(address, timeout=1.0):
    """Bridge ID from the unauthenticated endpoint, or None if not a bridge."""
    reply = _get(address, "/api/0/config", timeout)
    return reply.get("bridgeid") if isinstance(reply, dict) else None


def paired(address, username, timeout=2.0):
    """True when the bridge at address accepts this app's paired username."""
    reply = _get(address, "/api/" + username + "/config", timeout)
    # A paired request returns full config; an unpaired one returns an error list.
    return isinstance(reply, dict) and "ipaddress" in reply


def connected_networks(route_table="/proc/net/route"):
    """Directly connected IPv4 networks no wider than MIN_PREFIX."""
    networks = []
    with open(route_table) as table:
        for line in table.readlines()[1:]:
            fields = line.split()
            destination, gateway, mask = (int(fields[i], 16) for i in (1, 2, 7))
            if gateway or not mask:
                continue
            to_ip = lambda value: socket.inet_ntoa(value.to_bytes(4, "little"))
            network = ipaddress.ip_network(to_ip(destination) + "/" + to_ip(mask))
            if network.prefixlen >= MIN_PREFIX and not network.is_loopback and network not in networks:
                networks.append(network)
    return networks


def discover(username, known_id=None, networks=None, timeout=0.5):
    """Return (address, bridge_id) of the paired bridge on a connected network."""
    hosts = [str(host) for network in (networks if networks is not None else connected_networks())
             for host in network.hosts()]
    with ThreadPoolExecutor(max_workers=64) as pool:
        found = [(host, bridge) for host, bridge in
                 zip(hosts, pool.map(lambda host: public_id(host, timeout), hosts)) if bridge]
    # Send the paired username only to the recorded bridge, when one is known.
    for host, bridge in found:
        if (known_id is None or bridge == known_id) and paired(host, username):
            return host, bridge
    return None
