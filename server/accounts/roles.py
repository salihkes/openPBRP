"""Roles in rising order: each may do everything the ones before it may."""

ROLES = ("player", "builder", "mod", "admin")
LOWEST = 0


def is_role(role):
    return role in ROLES


def rank(role):
    """Where a role stands; a role nobody defined ranks lowest."""
    return ROLES.index(role) if role in ROLES else LOWEST
