"""How a caller is known: by address, with IPv6 callers grouped by the network each one holds."""

import ipaddress

IPV6_CALLER_BITS = 64


def address_of(text):
    """The address written in `text`, or None; an IPv4 address inside an IPv6 one is unwrapped."""
    try:
        address = ipaddress.ip_address(text.strip())
    except ValueError:
        return None
    return getattr(address, "ipv4_mapped", None) or address


def caller_name(address):
    """An IPv4 address as it is; an IPv6 address as its /64, which one caller holds whole."""
    if address.version == 4:
        return str(address)
    return str(ipaddress.ip_network((address, IPV6_CALLER_BITS), strict=False).network_address)


def caller_of(text):
    """The caller name for an address written as text, or None when it is not an address."""
    address = address_of(text)
    return None if address is None else caller_name(address)
