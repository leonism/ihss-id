#!/usr/bin/env python3
"""Create a private libpq password file without exposing the password in argv."""
import argparse
import os
import stat
from pathlib import Path

def escape_field(value):
    return value.replace("\\", "\\\\").replace(":", "\\:")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--password-file", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--host", required=True)
    parser.add_argument("--port", required=True)
    parser.add_argument("--database", required=True)
    parser.add_argument("--username", required=True)
    args = parser.parse_args()

    source = Path(args.password_file)
    if source.is_symlink() or not source.is_file():
        raise SystemExit("credential source must be a regular non-symlink file")
    info = source.stat(follow_symlinks=False)
    if not stat.S_ISREG(info.st_mode) or (info.st_mode & 0o777) != 0o600:
        raise SystemExit("credential source must have permissions 0600")
    if hasattr(os, "geteuid") and info.st_uid != os.geteuid():
        raise SystemExit("credential source must be owned by the current user")

    password = source.read_text(encoding="utf-8")
    if password.endswith("\n"):
        password = password[:-1]
    if not password or any(ord(ch) < 32 or ord(ch) == 127 for ch in password):
        raise SystemExit("credential content is empty or contains control characters")

    fields = (args.host, args.port, args.database, args.username)
    if any(not value or any(ord(ch) < 32 or ord(ch) == 127 or ch in "\r\n\x00:" for ch in value) for value in fields):
        raise SystemExit("invalid pgpass connection field")

    record = ":".join(escape_field(value) for value in (*fields, password)) + "\n"
    destination = Path(args.output)
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    descriptor = os.open(destination, flags, 0o600)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            os.fchmod(stream.fileno(), 0o600)
            stream.write(record)
            stream.flush()
            os.fsync(stream.fileno())
    except Exception:
        try:
            destination.unlink()
        except OSError:
            pass
        raise

if __name__ == "__main__":
    main()
