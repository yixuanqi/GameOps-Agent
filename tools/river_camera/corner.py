"""Run on a dedicated 960x540 X11 display. All player movement is ordinary XTest input."""
import argparse
import csv
import ctypes as C
import json
import math
import os
from pathlib import Path
import signal
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("--mode", choices=["baseline", "candidate", "trees", "transition_old", "transition_new", "bridge_round_trip", "woods_west", "woods_arc", "woods_control", "woods_east", "crescent_dry", "crescent_wet", "crescent_flour", "moon_original", "moon_dry", "moon_wet"], required=True)
parser.add_argument("--project", type=Path)
parser.add_argument("--pack", type=Path)
parser.add_argument("--out", type=Path, required=True)
args = parser.parse_args()
out = args.out.resolve()
out.mkdir(parents=True, exist_ok=False)
env = dict(os.environ, CORNER_DIR=str(out), CORNER_MODE=args.mode, LIBGL_ALWAYS_SOFTWARE="1")
game = subprocess.Popen([os.environ["GODOT_BIN"], *(["--main-pack", str(args.pack.resolve())] if args.pack else ["--path", str(args.project.resolve())]), *([] if args.mode.startswith(("crescent_","moon_")) else ["--fixed-fps","60"]),"--resolution","960x540","--position","0,0","--audio-driver","Dummy","--script",str(Path(__file__).with_name("corner.gd").resolve())], env=env, stdout=(out/"game.log").open("w"), stderr=subprocess.STDOUT)
x = C.CDLL("libX11.so.6")
xt = C.CDLL("libXtst.so.6")
x.XOpenDisplay.restype = C.c_void_p
display = C.c_void_p(x.XOpenDisplay(None))
assert display
x.XKeysymToKeycode.argtypes = [C.c_void_p,C.c_ulong]
held = set()
record = None

def key(k, down):
    xt.XTestFakeKeyEvent(display,x.XKeysymToKeycode(display,ord(k)),int(down),0)
    x.XSync(display,0)

def keys(wanted):
    for k in held-wanted: key(k,False)
    for k in wanted-held: key(k,True)
    held.clear()
    held.update(wanted)

def rows():
    with (out/"trace.csv").open() as f:
        return [r for r in csv.reader(f) if len(r)==16]

def last(): return rows()[-1]

def walk(x_goal,z_goal, tolerance=.27):
    deadline=time.monotonic()+300
    try:
        while time.monotonic()<deadline:
            r=last()
            yaw=float(r[2])
            dx,dz=x_goal-float(r[3]),z_goal-float(r[4])
            distance=math.hypot(dx,dz)
            if distance<tolerance: return
            forward=-math.sin(yaw)*dx-math.cos(yaw)*dz
            side=math.cos(yaw)*dx-math.sin(yaw)*dz
            wanted=set()
            if abs(forward)>.30*distance: wanted.add("w" if forward>0 else "s")
            if abs(side)>.30*distance: wanted.add("d" if side>0 else "a")
            keys(wanted)
            if tolerance<.1 and distance<.65:
                time.sleep(.045)
                keys(set())
                time.sleep(.11)
            else:
                time.sleep(.045)
        raise AssertionError(("walking stalled",x_goal,z_goal,last()))
    finally: keys(set())

def turn(goal):
    # Begin the drag with room for the requested arc in window coordinates.
    error=math.remainder(goal-float(last()[2]),math.tau)
    xt.XTestFakeMotionEvent(display,0,900 if error>0 else 60,270,0)
    x.XSync(display,0)
    time.sleep(.3)
    xt.XTestFakeButtonEvent(display,1,1,0)
    x.XSync(display,0)
    try:
        for _ in range(60):
            err=math.remainder(goal-float(last()[15]),math.tau)
            if abs(err)<.045: break
            xt.XTestFakeRelativeMotionEvent(display,max(-50,min(50,round(-err/.008))),0,0)
            x.XSync(display,0)
            # XSync only acknowledges X11. Wait for Godot to sample the drag
            # before using its yaw to calculate the next mouse movement.
            sent_yaw=goal-err
            deadline=time.monotonic()+3
            while time.monotonic()<deadline and abs(float(last()[15])-sent_yaw)<.0001:
                time.sleep(.035)
            observed=last()[0]
            while time.monotonic()<deadline and last()[0]==observed:
                time.sleep(.035)
    finally:
        xt.XTestFakeButtonEvent(display,1,0,0)
        x.XSync(display,0)
    deadline=time.monotonic()+8
    while time.monotonic()<deadline and abs(math.remainder(float(last()[15])-float(last()[2]),math.tau))>.005:
        time.sleep(.05)
    assert abs(math.remainder(goal-float(last()[2]),math.tau))<.14,last()

try:
    for _ in range(800):
        if game.poll() is not None: raise RuntimeError((out/"game.log").read_text()[-3000:])
        if (out/"trace.csv").exists() and len(rows())>12: break
        time.sleep(.1)
    assert abs(float(last()[3])+9.1)<.1
    xt.XTestFakeMotionEvent(display,0,480,270,0);x.XSync(display,0)
    record=subprocess.Popen(["ffmpeg","-nostdin","-y","-v","error","-f","x11grab","-video_size","960x540","-framerate","20","-i",env["DISPLAY"],"-c:v","libx264","-preset","ultrafast","-pix_fmt","yuv420p",str(out/"route.mp4")])
    if args.mode.startswith("moon_"):
        from moon_return import run_route
        run_route(args.mode,out,walk,turn,key,last,rows)
    elif args.mode.startswith("crescent_"):
        from crescent_window import run_route
        run_route(args.mode,out,walk,turn,key,last)
    elif args.mode.startswith("woods_"):
        from forest_routes import run_route
        run_route(args.mode,out,walk,turn,last,display,xt,x)
    elif args.mode=="bridge_round_trip":
        walk(-9.3,12.0)
        first=int(last()[0])
        walk(8.3,12.0)
        east=int(last()[0])
        turn(math.pi/2)
        walk(-8.6,12.0)
        end=int(last()[0])
        crossings={}
        for name,start,finish in [("eastbound",first,east),("westbound",east,end)]:
            route=[r for r in rows() if start<=int(r[0])<=finish]
            assert all(r[1]=="land" and abs(float(r[4])-12)<.65 for r in route)
            assert all(any(abs(float(r[3])-x)<.07 for r in route) for x in [-7,-6.85,0,6.50,6.70,6.90,7])
            crossings[name]={"frames":len(route),"start_x":route[0][3],"end_x":route[-1][3]}
        (out/"crossings.json").write_text(json.dumps(crossings,indent=2))
    elif args.mode=="trees":
        tx,tz=map(float,last()[7:9])
        walk(-10.7,-9)
        turn(.1)
        for a in [0,.4,.8,1.2,1.6,2.,2.4,2.8,3.14]: walk(tx+1.6*math.cos(a),tz+1.6*math.sin(a))
        turn(-math.pi/2)
        for k,duration in [("d",1.05),("a",1.45),("s",.85)]:
            keys({k});time.sleep(duration);keys(set())
        time.sleep(1)
        near_tree=[r for r in rows() if math.hypot(float(r[3])-tx,float(r[4])-tz)<4.0]
        assert near_tree and (out/"tree-low-view.png").is_file()
        r=max(near_tree,key=lambda row:float(row[6]))
        (out/"result.json").write_text(json.dumps(dict(worst_projected_height=float(r[6]),position=r[3:5],final=last())))
    else:
        for gx,gz in [(8,5.3),(6.65,4.7),(6.1,4.25),(6.15,3.25),(6.12,1.3),(6.35,.3)]: walk(gx,gz)
        walk(7.54,.25,.085)
        first=int(last()[0])
        turn(.815)
        time.sleep(.8)
        corner=last()
        (out/"inspect").touch()
        transition=args.mode.startswith("transition_")
        signal_file=out/("corner.png" if transition else "visible.txt")
        for _ in range(200):
            if signal_file.exists() and signal_file.stat().st_size: break
            time.sleep(.05)
        assert signal_file.stat().st_size>0
        visible=None if transition else int(signal_file.read_text())
        walk(9,-3)
        walk(11.2,-4.6)
        time.sleep(2)
        end=last()
        data=[r for r in rows() if int(r[0])>=first]
        max_step=max(math.dist(list(map(float,a[11:14])),list(map(float,b[11:14]))) for a,b in zip(data,data[1:]))
        result=dict(visible_patches=visible,corner=corner,end=end,max_step=max_step,near_hits=sum(int(r[9])+int(r[10]) for r in data),max_turn_deg=max(float(r[14]) for r in data))
        print(json.dumps(result),flush=True)
        (out/"result.json").write_text(json.dumps(result,indent=2))
        assert abs(float(end[2])-float(corner[2]))<.001 and float(end[5])>5.8
        assert math.hypot(float(corner[3])-7.54,float(corner[4])-.25)<.22
        if args.mode=="baseline":
            assert visible<3 and float(corner[6])>.8, "frozen failure did not reproduce"
        elif args.mode in ["candidate","transition_new"]:
            assert (transition or visible>=3) and float(corner[6])<.7,"next step obscured"
            assert result["near_hits"]==0 and max_step<1.5 and result["max_turn_deg"]<30,"hard crossing or abrupt movement"
        if args.mode.startswith("transition_"):
            with (out/"continuity.csv").open() as f:
                frames=list(csv.DictReader(f))
            def readable(row):
                support=int(row["ground_pixels"])
                if row["state"] in {"wade","swim","shore_exit"}:
                    support+=int(row["water_pixels"])
                return (int(row["hero_pixels"])>=20 and support>=20
                        and int(row["ground_or_wading_block"])==1 and int(row["chest_reference"])==1)
            bad=[r for r in frames if not readable(r)]
            summary=dict(frames=len(frames),bad=len(bad),first=bad[:1],last=bad[-1:])
            print("CONTINUITY",summary,flush=True)
            (out/"continuity.json").write_text(json.dumps(summary,indent=2))
            assert len(frames)>120 and float(frames[0]["x"])<5.8 and float(frames[-1]["x"])>10.5
            if args.mode=="transition_new":
                path=[r for r in rows() if float(r[3])>=5.5]
                assert all(int(r[9])==0 and int(r[10])==0 for r in path),"approach crosses hard geometry"
            corner_fail=[r for r in bad if math.hypot(float(r["x"])-7.54,float(r["z"])-.25)<.28]
            assert (len(corner_fail)>0 if args.mode=="transition_old" else len(bad)==0),summary
    assert "SCRIPT ERROR" not in (out/"game.log").read_text()
finally:
    keys(set())
    if record:
        record.send_signal(signal.SIGINT)
        record.wait(timeout=20)
    game.terminate()
    game.wait(timeout=20)
