"""Server-side admin provisioning. There is no public admin registration: an operator with database access runs
    python -m app.cli create-admin --name "Full Name" --mobile 01XXXXXXXXX
and types the password at the prompt (never on the command line). The action is written to audit_logs."""
import argparse
import getpass
import sys

from sqlalchemy import select

from app.core import security
from app.core.errors import AppError
from app.core.validators import check_password, is_mobile, is_person_name
from app.database.session import get_session_factory
from app.models import User
from app.services.audit import audit


def create_admin(db, name: str, mobile: str, password: str) -> User:
    if not is_person_name(name.strip()) or not is_mobile(mobile.strip()):
        raise AppError("ERR-API-422")
    check_password(password)
    if db.scalar(select(User.id).where(User.mobile == mobile.strip())):
        raise AppError("ERR-AUTH-005", 409)
    user = User(full_name=name.strip(), mobile=mobile.strip(), role="admin",
                password_hash=security.hash_password(password))
    db.add(user)
    db.flush()
    audit(db, shop_id=None, user_id=None, action="admin.provision", entity_type="user", entity_id=user.id,
          via="cli")
    return user


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="python -m app.cli")
    sub = parser.add_subparsers(dest="command", required=True)
    create = sub.add_parser("create-admin")
    create.add_argument("--name", required=True)
    create.add_argument("--mobile", required=True)
    args = parser.parse_args(argv)
    password = getpass.getpass("Admin password: ")
    if password != getpass.getpass("Repeat password: "):
        print("Passwords do not match.", file=sys.stderr)
        return 1
    with get_session_factory()() as db:
        try:
            user = create_admin(db, args.name, args.mobile, password)
            db.commit()
        except AppError as error:
            print(f"{error.error_id}", file=sys.stderr)
            return 1
    print(f"Admin created: {user.id}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
