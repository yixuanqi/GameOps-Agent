"""Play from spawn. Left-button drag is exploration orbit; RMB is bow aim."""
import csv
import json
import math
import os
import pathlib
import subprocess
import sys
import time

sys.path.insert(0,"river_lab/tools")
import test_mill_window as game

out=pathlib.Path(os.environ["CAMERA_DIR"]).resolve()
out.mkdir(exist_ok=True,parents=True)
sectors=["trees","pier","rock"]
def key(*args):
    game.key(*args)
def segment(site,repeat):
    name=f"{site}-{repeat}"
    game.log=out/(name+".log")
    csvpath=out/(name+".csv")
    env=dict(os.environ,CAMERA_CSV=str(csvpath))
    def sample():
        with csvpath.open() as src:
            return list(csv.DictReader(src))[-1]
    with game.log.open("w") as dest:
        game_process=subprocess.Popen([env["GODOT_BIN"],"--path","river_lab","--resolution","800x450","--position","0,0","--script",str(pathlib.Path("tools/river_camera/observe.gd").resolve()),"--","--mill-trace"],env=env,stdout=dest,stderr=subprocess.STDOUT)
        capture=None
        try:
            for _ in range(800):
                if game_process.poll() is not None: raise RuntimeError(game.log.read_text()[-4000:])
                if game.trace() and csvpath.exists() and csvpath.stat().st_size>600:break
                time.sleep(.1)
            assert abs(game.trace()[0]+9.1)<.3
            if site=="trees":
                game.walk(0,-8.5)
                game.walk(1,15.4)
            elif site=="pier":
                game.walk(1,12)
                game.walk(0,-5.4)
            else:
                game.walk(0,-8.5)
                game.walk(1,29)
                game.walk(0,8.3,"wet")
                game.walk(1,33.6)
            time.sleep(.7)
            capture=subprocess.Popen(["ffmpeg","-nostdin","-y","-v","error","-f","x11grab","-video_size","800x450","-framerate","15","-i",env["DISPLAY"],"-c:v","libx264","-preset","ultrafast","-pix_fmt","yuv420p",str(out/(name+".mkv"))])
            time.sleep(.6)
            start=int(sample()["tick"])
            key("mousemove","400","225","mousedown","1")
            for i in range(50):
                if i in (2,26): key("keydown","d")
                if i in (8,32): key("keyup","d")
                key("mousemove_relative","--","16","0")
                time.sleep(.14)
            key("mouseup","1")
            stop=int(sample()["tick"])
            time.sleep(2)
            end=int(sample()["tick"])
            with csvpath.open() as src:
                data=[r for r in csv.DictReader(src) if start<=int(r["tick"])<=end]
            turn=sum(abs(math.remainder(float(b["yaw"])-float(a["yaw"]),2*math.pi)) for a,b in zip(data,data[1:]))
            travel=sum(math.hypot(float(b["x"])-float(a["x"]),float(b["z"])-float(a["z"])) for a,b in zip(data,data[1:]))
            assert turn>4.8 and travel>.4,(name,turn,travel)
            stat=dict(site=name,first=start,release=stop,last=end,turn=turn,travel=travel,
                      opaque_pear=sum(int(r["opaque_pear"]) for r in data),pear=sum(int(r["pear_los"]) for r in data),
                      trunk=sum(int(r["trunk_los"]) for r in data),hard_los=sum(int(r["hard_los"]) for r in data),
                      overlap=sum(int(r["lens_overlap"]) for r in data),max_step=max(float(r["step"]) for r in data),
                      min_distance=min(float(r["dist"]) for r in data),end_distance=float(data[-1]["dist"]),
                      transit_blocks=int(data[-1]["transit_blocks"])-int(data[0]["transit_blocks"]))
            if site == "rock" and repeat == 1:
                # Leave the rock down the same bank with no further mouse events.
                game.walk(1,26.5,"dry")
                time.sleep(2)
                with csvpath.open() as src:
                    exit_rows = [r for r in csv.DictReader(src) if int(r["tick"]) >= end]
                assert max(abs(float(r["yaw"])-float(exit_rows[0]["yaw"])) for r in exit_rows) < .001
                assert all(int(r["hard_los"]) == 0 and int(r["lens_overlap"]) == 0 for r in exit_rows)
                assert float(exit_rows[0]["dist"]) < 2 and float(exit_rows[-1]["clearance"]) > 7.39
                assert int(exit_rows[-1]["grounded"]) and float(exit_rows[-1]["dist"]) > 7.35
                clear_idx = 1 + max((i for i,r in enumerate(exit_rows) if float(r["clearance"]) < 7.39), default=-1)
                clear = exit_rows[clear_idx]
                recovered = next(r for r in exit_rows[clear_idx:] if float(r["dist"]) > 7.35)
                stat["walk_clear"] = {k: {f: row[f] for f in ("tick","time","x","z","dist","yaw","clearance")}
                                      for k,row in (("start",exit_rows[0]),("open",clear),("recovered",recovered),("rest",exit_rows[-1]))}
            print(json.dumps(stat),flush=True)
            (out/(name+".json")).write_text(json.dumps(stat,indent=2))
        finally:
            key("keyup","d","mouseup","1")
            if capture:
                capture.send_signal(2)
                capture.wait(timeout=15)
            game_process.terminate()
            game_process.wait(timeout=15)
        assert stat["hard_los"] == 0 and stat["overlap"] == 0, stat
        assert stat["max_step"] < 1.5, stat
        assert stat["opaque_pear"] < 12, stat
        assert "SCRIPT ERROR" not in game.log.read_text()
for site in sectors:
    for repeat in (1,2):
        segment(site,repeat)
