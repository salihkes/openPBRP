"""The administrator's command line: accounts, roles, bans, password resets and the audit log."""

import argparse
import time

from server.accounts.database import open_database
from server.accounts.moderation import CONSOLE, Moderation
from server.accounts.passwords import Passwords
from server.accounts.recovery import RecoveryCodes
from server.accounts.roles import ROLES
from server.accounts.session_store import Sessions
from server.accounts.store import Accounts
from server.core import config
from server.core.paths import Folders
from server.net.callers import caller_of

TIME_FORMAT = "%Y-%m-%d %H:%M"


def _when(seconds):
    return time.strftime(TIME_FORMAT, time.localtime(seconds))


def _ip(text):
    caller = caller_of(text)
    if caller is None:
        raise argparse.ArgumentTypeError(f"{text} is not an address")
    return caller


def _account(accounts, name):
    account = accounts.by_name(name)
    if account is None:
        raise SystemExit(f"no account named {name}")
    return account


def list_accounts(accounts, moderation, _args):
    for account in accounts.everyone():
        banned = "banned" if moderation.ban_of(account["id"]) else ""
        print(f"{account['id']:>6}  {account['name']:<20}  {account['role']:<6}  "
              f"{_when(account['created'])}  {account['last_ip']:<39}  {banned}")


def set_role(accounts, moderation, args):
    account = _account(accounts, args.name)
    accounts.set_role(account["id"], args.role)
    moderation.record(CONSOLE, "role", account["name"], args.role)
    print(f"{account['name']} is now {args.role}")


def ban(accounts, moderation, args):
    account = _account(accounts, args.name)
    moderation.ban(account["id"], args.hours, args.reason)
    moderation.record(CONSOLE, "ban", account["name"], args.reason)
    print(f"banned {account['name']}")


def unban(accounts, moderation, args):
    account = _account(accounts, args.name)
    if not moderation.unban(account["id"]):
        raise SystemExit(f"{account['name']} is not banned")
    moderation.record(CONSOLE, "unban", account["name"])
    print(f"unbanned {account['name']}")


def ban_ip(_accounts, moderation, args):
    moderation.ban_ip(args.ip, args.hours, args.reason)
    moderation.record(CONSOLE, "ban-ip", args.ip, args.reason)
    print(f"banned {args.ip}")


def unban_ip(_accounts, moderation, args):
    if not moderation.unban_ip(args.ip):
        raise SystemExit(f"{args.ip} is not banned")
    moderation.record(CONSOLE, "unban-ip", args.ip)
    print(f"unbanned {args.ip}")


def reset_password(accounts, moderation, args):
    """Makes the old password useless; the owner sets a new one with a recovery code."""
    account = _account(accounts, args.name)
    passwords = Passwords(config.load(args.folders.config)["argon2"])
    accounts.set_password(account["id"], passwords.unusable())
    Sessions(accounts.db).end_all(account["id"])
    moderation.record(CONSOLE, "reset-password", account["name"])
    print(f"new recovery codes for {account['name']}:")
    for code in RecoveryCodes(accounts.db).fresh(account["id"]):
        print(f"  {code}")


def show_audit(_accounts, moderation, args):
    for entry in reversed(moderation.log(args.limit)):
        print(f"{_when(entry['at'])}  {entry['actor']:<20}  {entry['action']:<14}  "
              f"{entry['target']:<20}  {entry['detail']}")


def _parser():
    parser = argparse.ArgumentParser(prog="server.admin", description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("accounts", help="list accounts").set_defaults(run=list_accounts)
    role = commands.add_parser("role", help="set an account's role")
    role.add_argument("name")
    role.add_argument("role", choices=ROLES)
    role.set_defaults(run=set_role)
    for name, target, action in (("ban", "name", ban), ("ban-ip", "ip", ban_ip)):
        banning = commands.add_parser(name, help=f"ban by {target}")
        banning.add_argument(target, type=_ip if target == "ip" else str)
        banning.add_argument("--hours", type=float, help="how long; forever when left out")
        banning.add_argument("--reason", default="")
        banning.set_defaults(run=action)
    for name, target, action in (("unban", "name", unban), ("unban-ip", "ip", unban_ip)):
        lifting = commands.add_parser(name, help=f"lift a ban by {target}")
        lifting.add_argument(target, type=_ip if target == "ip" else str)
        lifting.set_defaults(run=action)
    reset = commands.add_parser("password", help="reset a password and print recovery codes")
    reset.add_argument("name")
    reset.set_defaults(run=reset_password)
    audit = commands.add_parser("audit", help="show the audit log")
    audit.add_argument("--limit", type=int, default=50)
    audit.set_defaults(run=show_audit)
    return parser


def main(arguments=None, folders=None):
    args = _parser().parse_args(arguments)
    args.folders = folders or Folders()
    db = open_database(args.folders.data)
    try:
        args.run(Accounts(db), Moderation(db), args)
    finally:
        db.close()


if __name__ == "__main__":
    main()
