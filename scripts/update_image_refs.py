#!/usr/bin/env python3
"""Atomically persist successful production image references without exposing secrets."""
import os
import sys
import tempfile
from pathlib import Path

path = Path(sys.argv[1])
updates = {"COINBACK_BACKEND_IMAGE": sys.argv[2], "COINBACK_FRONTEND_IMAGE": sys.argv[3]}
lines = path.read_text(encoding="utf-8").splitlines()
seen = set()
output = []
for line in lines:
    key, separator, _ = line.partition("=")
    if separator and key in updates:
        output.append(f"{key}={updates[key]}")
        seen.add(key)
    else:
        output.append(line)
for key, value in updates.items():
    if key not in seen:
        output.append(f"{key}={value}")
fd, temporary = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as destination:
        destination.write("\n".join(output) + "\n")
    os.chmod(temporary, 0o600)
    os.replace(temporary, path)
finally:
    if os.path.exists(temporary):
        os.unlink(temporary)
