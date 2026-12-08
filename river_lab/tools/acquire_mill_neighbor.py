"""Prepare one unarmed KayKit resident from the same pinned pack as the hero."""
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
rev = "672074b73ba276876a19e8816ecdc5241817ab47"
url = ("https://raw.githubusercontent.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/"
       + rev + "/addons/kaykit_character_pack_adventures/Characters/gltf/Mage.glb")
with tempfile.TemporaryDirectory() as tmp:
    source = Path(tmp)/"Mage.glb"
    if len(sys.argv) == 2:
        source = Path(sys.argv[1])
    else:
        subprocess.run(["curl","-fL","--retry","2",url,"-o",str(source)],check=True)
    raw = source.read_bytes()
digest = hashlib.sha256(raw).hexdigest()
assert digest == "cf898585da33fab50c724d31605fb931eb2912e6d2280092141e98ca81ad507d"
size = struct.unpack_from("<I",raw,12)[0]
doc = json.loads(raw[20:20+size])
tail = raw[20+size:]
for node in doc["nodes"]:
    if node.get("name") in {"Spellbook","Spellbook_open","1H_Wand","2H_Staff","Mage_Hat","Mage_Cape"}:
        node.pop("mesh",None)
        node.pop("skin",None)
clips = {"Idle","PickUp","Walking_A"}
doc["animations"] = [a for a in doc["animations"] if a["name"] in clips]
assert {a["name"] for a in doc["animations"]} == clips
chunk = json.dumps(doc,separators=(",",":")).encode()
chunk += b" "*(-len(chunk)%4)
(root/"assets/mill_neighbor.glb").write_bytes(struct.pack("<4sIII4s",b"glTF",2,20+len(chunk)+len(tail),len(chunk),b"JSON")+chunk+tail)
(root/"reports/licenses/MillNeighbor.txt").write_text(
    f"KayKit Adventurers by Kay Lousberg, CC0. See KayKit.txt.\n{url}\nSHA256 {digest}\n"
    "Mage body and original Idle, PickUp, Walking_A. Hat, cape, wand, staff and books omitted.\n"
    "Flour sack and handcart geometry authored for River Lab.\n")
