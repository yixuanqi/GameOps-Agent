"""Wait for rendered grass and water before preserving the stationary X11 window."""
import pathlib
import subprocess
import sys
import time

def capture(path):
    for attempt in range(90):
        pixels = subprocess.check_output(["import","-window","root","-resize","80x45!","-depth","8","rgb:-"])
        colors = list(zip(pixels[::3], pixels[1::3], pixels[2::3]))
        green = sum(g > r * 1.13 and g > b * 1.2 for r,g,b in colors)
        water = sum(b > r * 1.6 and g > r * 1.4 for r,g,b in colors)
        if green > 500 and water > 70:
            subprocess.run(["import","-window","root",str(path)],check=True)
            print("SPAWN_CAPTURE", path, green, water,flush=True)
            return
        time.sleep(.4)
    raise RuntimeError("Scene did not replace the startup screen")

if __name__ == "__main__":
    capture(pathlib.Path(sys.argv[1]))
