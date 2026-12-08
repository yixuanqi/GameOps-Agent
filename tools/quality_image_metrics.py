"""Analyze untouched Godot PNGs; alert thresholds are diagnostic, not art approval."""
from PIL import Image
from pathlib import Path
import json, statistics, hashlib, sys
root=Path(sys.argv[1]); rows=[]; hashes=set()
for path in sorted(root.glob('*.png')):
    image=Image.open(path).convert('RGB')
    w,h=image.size
    assert w>=640 and h>=360,(path,w,h)
    raw=hashlib.sha256(path.read_bytes()).hexdigest()
    assert raw not in hashes,'Duplicate capture '+path.name
    hashes.add(raw)
    roi=image.crop((int(w*.1),int(h*.4),int(w*.9),int(h*.95))).resize((320,180))
    rgb=list(roi.getdata());luma=sorted((.2126*r+.7152*g+.0722*b)/255 for r,g,b in rgb)
    sats=[(max(p)-min(p))/max(p) if max(p)>0 else 0 for p in rgb if 24<max(p)<250]
    clipped=sum(min(p)>=250 for p in rgb)/len(rgb)
    dark=sum(max(p)<12 for p in rgb)/len(rgb)
    interior='cave-interior' in path.stem
    sat=statistics.median(sats) if sats else 0
    row={'file':path.name,'size':[w,h],'sha256':raw,'roi':[.1,.4,.9,.95],'p05':luma[int(len(luma)*.05)],'p50':statistics.median(luma),'p95':luma[int(len(luma)*.95)],'white_clip_fraction':clipped,'dark_fraction':dark,'median_saturation':sat,'interior':interior,'alerts':[]}
    if clipped>.02:row['alerts'].append('high_clip')
    if sat<.10 and not interior:row['alerts'].append('low_saturation')
    if dark>.35 and not interior:row['alerts'].append('dark_exterior')
    assert luma[-1]-luma[0]>.10, 'Nearly flat image '+path.name
    rows.append(row);print(json.dumps(row),flush=True)
assert len(rows)==8,len(rows)
(root/'visual-metrics.json').write_text(json.dumps(rows,indent=2))
print('VISUAL_METRICS_COMPLETE',len(rows),'human review PENDING')
