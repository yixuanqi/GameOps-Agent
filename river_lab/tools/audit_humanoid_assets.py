"""Inventory real CC0 assets and separate geometry from source animation data.
No procedural clips, no automatic approval of a direction based on its name.
"""
import hashlib
import json
import pathlib
import struct
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "reports" / "humanoid-assets"
OUT.mkdir(parents=True, exist_ok=True)
REV = "672074b73ba276876a19e8816ecdc5241817ab47"
BASE = f"https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/{REV}/"
PATH = "addons/kaykit_character_pack_adventures/Characters/gltf/"
MODELS = {"Knight": "717b56ca2b5ff5392679774725201ba03a3eefab",
          "Rogue": "c8827661105eef7b2bfbef3bc676d41a47625733"}

def get(name):
    return subprocess.check_output(["curl", "-fsSL", "--retry", "2", "--max-time", "120", BASE + name])

def decode(raw):
    magic, version, size = struct.unpack_from("<4sII", raw)
    assert magic == b"glTF" and version == 2 and size == len(raw)
    n, tag = struct.unpack_from("<I4s", raw, 12)
    assert tag == b"JSON"
    return json.loads(raw[20:20+n]), raw[20+n:]

def encode(doc, tail):
    data = json.dumps(doc, separators=(",", ":")).encode()
    data += b" " * (-len(data) % 4)
    return struct.pack("<4sII", b"glTF", 2, 20+len(data)+len(tail)) + struct.pack("<I4s", len(data), b"JSON") + data + tail

license_data = get("LICENSE.txt")
assert b"CC0" in license_data
(OUT / "LICENSE.txt").write_bytes(license_data)
report = {}
for name, expected in MODELS.items():
    raw = get(PATH + name + ".glb")
    assert hashlib.sha1(("blob "+str(len(raw))+"\0").encode()+raw).hexdigest() == expected
    doc, tail = decode(raw)
    nodes = doc["nodes"]
    joints = sorted(set(i for skin in doc["skins"] for i in skin["joints"]))
    animations = []
    for anim in doc["animations"]:
        channels = [c for c in anim["channels"] if c["target"]["path"] == "rotation"]
        animations.append({"name": anim["name"], "rotation_joints": sorted({nodes[c["target"]["node"]].get("name","") for c in channels}), "channels": len(anim["channels"])})
    report[name] = {"sha256": hashlib.sha256(raw).hexdigest(), "source": BASE+PATH+name+".glb", "joints": [{"name":nodes[i].get("name"),"rotation":nodes[i].get("rotation",[0,0,0,1]),"translation":nodes[i].get("translation",[0,0,0])} for i in joints], "animations": animations}
    doc.pop("animations")
    (OUT / (name+"_model_only.glb")).write_bytes(encode(doc,tail))
    print("HUMANOID_CLIPS", name, [a["name"] for a in animations], flush=True)
(OUT / "inventory.json").write_text(json.dumps(report,indent=2))
print("HUMANOID_ASSET_AUDIT PASS", flush=True)
