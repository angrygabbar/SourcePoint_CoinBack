#!/usr/bin/env python3
"""Fail if a table or any pre-deployment CoinBack rows have disappeared."""
import sys

def read_counts(path):
    counts = {}
    with open(path, encoding="utf-8") as source:
        for line in source:
            table, separator, value = line.rstrip("\n").partition("|")
            if not separator or not value.isdecimal():
                raise SystemExit(f"Invalid row-count snapshot: {path}")
            counts[table] = int(value)
    return counts

before, after = map(read_counts, sys.argv[1:3])
missing = sorted(before.keys() - after.keys())
lost = sorted((name, count, after.get(name, -1)) for name, count in before.items() if after.get(name, -1) < count)
if missing or lost:
    if missing:
        print("Tables missing after deployment: " + ", ".join(missing), file=sys.stderr)
    for name, previous, current in lost:
        print(f"Row count decreased for {name}: {previous} -> {current}", file=sys.stderr)
    raise SystemExit("CoinBack data-preservation check failed.")
print(f"Verified {len(before)} pre-existing CoinBack tables retained all rows.")
new = sorted(after.keys() - before.keys())
if new:
    print("New tables: " + ", ".join(new))
