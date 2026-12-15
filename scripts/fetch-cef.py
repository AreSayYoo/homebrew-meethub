#!/usr/bin/env python3
"""Fetch the pinned official CEF standard ARM64 distribution and verify its published SHA-1."""
import hashlib
import json
import pathlib
import re
import sys
import urllib.parse
import urllib.request

ORIGIN = "https://cef-builds.spotifycdn.com/"
VERSION = "158.0.6+g23f1736+chromium-158.0.8127.89"
out = pathlib.Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
with urllib.request.urlopen(ORIGIN + "index.json", timeout=60) as response:
    index = json.load(response)
versions = index["macosarm64"]["versions"]
matches = [f for v in versions if v["cef_version"] == VERSION
           for f in v["files"] if f["type"] == "standard"]
if len(matches) != 1:
    raise SystemExit("Pinned official CEF ARM64 standard distribution unavailable; refusing to substitute.")
record = matches[0]
name = record["name"]
if not re.fullmatch(r"cef_binary_[A-Za-z0-9.+-]+_macosarm64\.tar\.bz2", name):
    raise SystemExit("Unexpected CEF archive name")
expected = record["sha1"].lower()
if not re.fullmatch(r"[0-9a-f]{40}", expected):
    raise SystemExit("Missing valid vendor checksum")
archive = out / name
digest = hashlib.sha1()
with urllib.request.urlopen(ORIGIN + urllib.parse.quote(name), timeout=180) as source, archive.open("wb") as target:
    while chunk := source.read(1024 * 1024):
        target.write(chunk)
        digest.update(chunk)
if digest.hexdigest() != expected or archive.stat().st_size != record["size"]:
    archive.unlink(missing_ok=True)
    raise SystemExit("CEF archive verification failed")
print(archive)
