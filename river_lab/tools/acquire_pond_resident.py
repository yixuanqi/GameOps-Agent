"""Prepare the pinned Quaternius alpaca only for the mill slice."""
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
url = ("https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/"
       "e47a86cdc6a7c57ea8c8e515602953da2e24c50e/public/glb/animals_pack/Alpaca.glb")
with tempfile.TemporaryDirectory() as directory:
    source = Path(directory) / "Alpaca.glb"
    if len(sys.argv) == 2:
        source = Path(sys.argv[1])
    else:
        subprocess.run(["curl","-fL","--retry","2",url,"-o",str(source)],check=True)
    raw = source.read_bytes()
digest = hashlib.sha256(raw).hexdigest()
assert digest == "7af78b392e3ce2a03e1a6ed0cee090ab95fadfca55f05e2978c1a590b05f0796"
size = struct.unpack_from("<I",raw,12)[0]
doc = json.loads(raw[20:20+size])
tail = raw[20+size:]
clips = {"AnimalArmature|Idle_2":"Look","AnimalArmature|Walk":"Walk","AnimalArmature|Eating":"Graze"}
doc["animations"] = [a for a in doc["animations"] if a["name"] in clips]
assert len(doc["animations"]) == len(clips) and doc["skins"]
for a in doc["animations"]:
    a["name"] = clips[a["name"]]
# Preserve the source sculpt, skin and keys; warm wool reads against the green bank.
for m,color in zip(doc["materials"][:2],[[.71,.49,.27,1],[.87,.73,.53,1]]):
    m["pbrMetallicRoughness"]["baseColorFactor"] = color
chunk = json.dumps(doc,separators=(",",":")).encode()
chunk += b" " * (-len(chunk)%4)
out = root / "assets/quaternius/pond_alpaca.glb"
out.write_bytes(struct.pack("<4sIII4s",b"glTF",2,20+len(chunk)+len(tail),len(chunk),b"JSON")+chunk+tail)
licenses = root / "reports/licenses"
licenses.mkdir(parents=True,exist_ok=True)
(licenses/"PondAlpaca.txt").write_text(
    "Alpaca by Quaternius, Ultimate Animated Animal Pack. CC0 1.0 Universal.\n"
    "https://quaternius.com/packs/ultimateanimatedanimals.html\n"
    "https://creativecommons.org/publicdomain/zero/1.0/\n"
    f"Conversion: {url}\nSource SHA256: {digest}\n"
    "Wool palette adjusted. Original Idle_2, Walk, Eating animations retained and renamed.\n")
