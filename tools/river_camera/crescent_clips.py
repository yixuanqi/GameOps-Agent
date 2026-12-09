"""Cut the native window recording at the driver's wall-clock marks."""
import csv
import json
from pathlib import Path
import subprocess
import sys

folder=Path(sys.argv[1])
marks=json.loads((folder/"marks.json").read_text())
last=int(list(csv.DictReader((folder/"bank.csv").open()))[-1]["ms"])
video=folder/"route.mp4"
duration=float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",str(video)]))
offset=last/1000-duration
for name, first, end in [("trail","pond","wheel"),("village","bend","village")]:
    start=max(0.,marks[first]/1000-offset-1.0)
    length=min(duration-start,marks[end]/1000-offset-start+1.4)
    subprocess.run(["ffmpeg","-nostdin","-y","-v","error","-ss",str(start),"-i",str(video),
                    "-t",str(length),"-an","-c:v","libx264","-preset","veryfast","-crf","18",
                    "-pix_fmt","yuv420p",str(folder/(name+".mp4"))],check=True)
