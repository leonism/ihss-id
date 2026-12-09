#!/usr/bin/env python3
"""Validate owner-attested clone provenance without logging manifest contents."""
import argparse
import datetime as dt
import hashlib
import json
import re
from pathlib import Path

PROJECT_REF = re.compile(r"^[a-z0-9]{20}$")
REQUIRED = (
    "approved_clone_project_ref",
    "source_project_ref",
    "owner_approval_reference",
    "clone_created_at",
    "region",
    "backup_provenance_reference",
    "restore_rehearsal_reference",
    "responsible_operator",
)
SENSITIVE_KEY = re.compile(r"(password|secret|token|credential|connection.?string|database.?url|api.?key|jwt)", re.I)
SENSITIVE_VALUE = re.compile(r"(postgres(?:ql)?://|bearer\s+[A-Za-z0-9._~-]+|eyJ[A-Za-z0-9_-]{10,}\.)", re.I)

def reject_sensitive(value):
    if isinstance(value, dict):
        for key, child in value.items():
            if not isinstance(key, str) or SENSITIVE_KEY.search(key):
                raise ValueError("sensitive manifest key rejected")
            reject_sensitive(child)
    elif isinstance(value, list):
        for child in value:
            reject_sensitive(child)
    elif isinstance(value, str) and SENSITIVE_VALUE.search(value):
        raise ValueError("secret-like manifest value rejected")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", required=True)
    parser.add_argument("--expected-clone-ref", required=True)
    parser.add_argument("--source-project-ref", required=True)
    args = parser.parse_args()

    if not PROJECT_REF.fullmatch(args.expected_clone_ref):
        raise SystemExit("invalid expected clone project reference")
    if not PROJECT_REF.fullmatch(args.source_project_ref):
        raise SystemExit("invalid source project reference")

    path = Path(args.manifest)
    if path.is_symlink() or not path.is_file():
        raise SystemExit("manifest must be a regular non-symlink file")

    raw = path.read_bytes()
    if len(raw) > 65536:
        raise SystemExit("manifest exceeds size limit")

    try:
        document = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise SystemExit("manifest must be valid UTF-8 JSON")

    if not isinstance(document, dict):
        raise SystemExit("manifest root must be a JSON object")

    try:
        reject_sensitive(document)
    except ValueError as error:
        raise SystemExit(str(error))

    for key in REQUIRED:
        value = document.get(key)
        if not isinstance(value, str) or not value.strip() or len(value) > 512:
            raise SystemExit("manifest required field missing or invalid")
        if any(ord(ch) < 32 or ord(ch) == 127 for ch in value):
            raise SystemExit("manifest field contains control characters")

    if document["approved_clone_project_ref"] != args.expected_clone_ref:
        raise SystemExit("manifest clone reference mismatch")
    if document["source_project_ref"] != args.source_project_ref:
        raise SystemExit("manifest source reference mismatch")

    try:
        created = dt.datetime.fromisoformat(document["clone_created_at"].replace("Z", "+00:00"))
    except ValueError:
        raise SystemExit("manifest clone_created_at must be ISO-8601")
    if created.tzinfo is None:
        raise SystemExit("manifest clone_created_at must include a timezone")

    print(hashlib.sha256(raw).hexdigest())

if __name__ == "__main__":
    main()
