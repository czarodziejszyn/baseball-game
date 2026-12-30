"""Puts the generated sounds into the game: uploads them to Roblox and/or writes their asset IDs
into src/client/Sounds.luau. Standard-library Python only (3.8+), no pip installs needed.

1) Upload everything with an Open Cloud API key (IDs are written into Sounds.luau automatically):

    python upload.py --api-key YOUR_KEY --user-id YOUR_USER_ID
    python upload.py --api-key YOUR_KEY --group-id GROUP_ID      # if the GAME is owned by a group

   Create the key at https://create.roblox.com/dashboard/credentials -> API Keys:
   add the "Assets" API with Read + Write, and allow your IP (or 0.0.0.0/0).
   Upload with the same owner as the game (user or group), or the game can't play the sounds.
   Already uploaded sounds (listed in assets/sounds/ids.txt) are skipped, so re-running is safe.
   Add --only CrackPerfect,Click to upload just some sounds (e.g. after regenerating them).

2) Or upload by hand (Studio: View -> Asset Manager -> Bulk Import, or the Creator Dashboard),
   write the IDs into assets/sounds/ids.txt, one per line, like
        CrackPerfect = 1234567890
   and run:
    python upload.py --set-ids

Notes: uploaded audio is checked by Roblox moderation first (usually minutes). Roblox limits how many
audio files you can upload per month (more with a verified account).
"""

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SOUNDS_DIR = os.path.join(ROOT, "assets", "sounds")
IDS_FILE = os.path.join(SOUNDS_DIR, "ids.txt")
LUAU = os.path.join(ROOT, "src", "client", "Sounds.luau")
API = "https://apis.roblox.com/assets/v1"


def read_ids():
    ids = {}
    if os.path.exists(IDS_FILE):
        for line in open(IDS_FILE, encoding="utf-8"):
            m = re.match(r"\s*(\w+)\s*[=:,\s]\s*(?:rbxassetid://)?(\d+)", line)
            if m:
                ids[m.group(1)] = m.group(2)
    return ids


def write_ids(ids):
    # newline="\n": same bytes on Windows and Linux (CRLF here caused an add/add merge conflict)
    with open(IDS_FILE, "w", encoding="utf-8", newline="\n") as f:
        f.write("# Roblox asset IDs of the files in this folder (name = id). Applied by tools/sound-gen/upload.py\n")
        for name in sorted(ids):
            f.write(f"{name} = {ids[name]}\n")


def apply_ids(ids):
    """Writes the IDs into the LIBRARY table in Sounds.luau (replacing placeholders or old IDs)."""
    text = open(LUAU, encoding="utf-8").read()
    changed = 0
    for name, asset_id in ids.items():
        pattern = re.compile(r"^(\t" + re.escape(name) + r'\s*=\s*\{\s*Id\s*=\s*)(PLACEHOLDER|"[^"]*")', re.M)
        text, n = pattern.subn(lambda m: f'{m.group(1)}"rbxassetid://{asset_id}"', text)
        if n == 0:
            print(f"  ! {name}: not found in Sounds.luau")
        changed += n
    open(LUAU, "w", encoding="utf-8", newline="").write(text)
    print(f"Wrote {changed} IDs into {os.path.relpath(LUAU, ROOT)}")


def request(method, url, api_key, body=None, content_type=None):
    headers = {"x-api-key": api_key}
    if content_type:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(url, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            return json.loads(resp.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"HTTP {e.code}: {e.read().decode(errors='replace')[:500]}") from None


def upload_one(path, name, api_key, creator):
    boundary = uuid.uuid4().hex
    meta = {
        "assetType": "Audio",
        "displayName": f"BaseballSim {name}",
        "description": "Baseball Simulator sound effect / music (generated)",
        "creationContext": {"creator": creator},
    }
    data = open(path, "rb").read()
    body = (
        (
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n"
            f"Content-Type: application/json\r\n\r\n{json.dumps(meta)}\r\n"
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{name}.ogg\"\r\n"
            f"Content-Type: audio/ogg\r\n\r\n"
        ).encode()
        + data
        + f"\r\n--{boundary}--\r\n".encode()
    )
    op = request("POST", f"{API}/assets", api_key, body, f"multipart/form-data; boundary={boundary}")
    # The upload is an operation: poll until Roblox has created the asset.
    op_path = op.get("path") or f"operations/{op.get('operationId')}"
    for _ in range(60):
        if op.get("done") and op.get("response"):
            return str(op["response"]["assetId"])
        time.sleep(2)
        op = request("GET", f"{API}/{op_path}", api_key)
    raise RuntimeError("timed out waiting for the upload to finish")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--api-key")
    p.add_argument("--user-id")
    p.add_argument("--group-id")
    p.add_argument("--only", help="comma-separated sound names")
    p.add_argument("--set-ids", action="store_true", help="only write the IDs from ids.txt into Sounds.luau")
    a = p.parse_args()

    ids = read_ids()
    if a.set_ids:
        if not ids:
            sys.exit(f"No IDs found in {IDS_FILE}")
        apply_ids(ids)
        return
    if not a.api_key or not (a.user_id or a.group_id):
        p.error("give --api-key and --user-id (or --group-id), or use --set-ids")

    creator = {"groupId": str(a.group_id)} if a.group_id else {"userId": str(a.user_id)}
    only = set(a.only.split(",")) if a.only else None
    files = sorted(f[:-4] for f in os.listdir(SOUNDS_DIR) if f.endswith(".ogg"))
    for name in files:
        if only is not None and name not in only:
            continue
        if name in ids and only is None:
            print(f"  = {name}: already uploaded ({ids[name]})")
            continue
        try:
            asset_id = upload_one(os.path.join(SOUNDS_DIR, name + ".ogg"), name, a.api_key, creator)
        except RuntimeError as e:
            print(f"  ! {name}: {e}")
            write_ids(ids)
            sys.exit("Stopped. Fix the problem and run again; finished uploads are kept in ids.txt.")
        ids[name] = asset_id
        write_ids(ids)  # after every upload, so nothing is lost if it stops halfway
        print(f"  + {name}: {asset_id}")
    apply_ids(ids)


if __name__ == "__main__":
    main()
