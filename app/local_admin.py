"""Optional interactive creation of a new local administrator.

Run only from the isolated local Compose project. Existing users are never
changed, and passwords are entered with getpass rather than command arguments.
"""
from getpass import getpass

from app.data.database import SessionLocal
from app.data.models import User
from app.schemas.auth import UserRegister
from app.security.passwords import hash_password
from app.services.access import get_role_by_name
from app.services.auth import get_user_by_username


def main() -> None:
    username = input("New administrator username (3-50 characters): ").strip().lower()
    password = getpass("New administrator password (12+ characters): ")
    if password != getpass("Repeat password: "):
        raise SystemExit("Passwords do not match; no account created.")
    if not 12 <= len(password) <= 100:
        raise SystemExit("Password must have 12-100 characters.")
    try:
        data = UserRegister(username=username, password=password)
    except ValueError:
        raise SystemExit("Invalid username or password; no account created.") from None
    with SessionLocal() as db:
        if get_user_by_username(db, data.username):
            raise SystemExit("Username already exists; no account changed.")
        role = get_role_by_name(db, "administrator")
        if role is None:
            raise SystemExit("Administrator role missing; check migrations.")
        db.add(
            User(
                username=data.username,
                password_hash=hash_password(data.password),
                role_id=role.id,
            )
        )
        db.commit()
    print(f"Created administrator: {data.username}")


if __name__ == "__main__":
    main()
