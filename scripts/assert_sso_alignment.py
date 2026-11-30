#!/usr/bin/env python3
"""Compare SourcePoint and CoinBack SSO secrets without printing either value."""
import json
import subprocess

def environment(container):
    raw = subprocess.run(["docker", "inspect", "-f", "{{json .Config.Env}}", container], check=True, text=True, capture_output=True).stdout
    return dict(item.split("=", 1) for item in json.loads(raw) if "=" in item)

app = environment("sourcepoint_app").get("COINBACK_SSO_SECRET")
api = environment("sourcepoint_coinback_api").get("COINBACK_SSO_SECRET")
if not app or not api or app != api:
    raise SystemExit("SourcePoint and CoinBack SSO secrets do not match.")
print("SourcePoint gateway and CoinBack API share the configured SSO secret.")
