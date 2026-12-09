"""Use native input on a clean start. The diagnostic viewport never controls the character."""
import csv
import json
import math
import time


def run_route(mode,out,walk,turn,last,display,xt,x):
    tx,tz=map(float,last()[7:9])
    walk(-10.7,-9)
    walk(tx+3,tz+2.5)

    def pitch(goal):
        def actual():
            return float((out/"continuity.csv").read_text().splitlines()[-1].split(",")[9])
        xt.XTestFakeButtonEvent(display,1,1,0)
        x.XSync(display,0)
        try:
            for _ in range(35):
                error=goal-actual()
                if abs(error)<.03:
                    break
                xt.XTestFakeRelativeMotionEvent(display,0,max(-18,min(18,round(error/.008))),0)
                x.XSync(display,0)
                time.sleep(.35)
        finally:
            xt.XTestFakeButtonEvent(display,1,0,0)
            x.XSync(display,0)
        time.sleep(.6)
        assert abs(actual()-goal)<.13,(actual(),goal)

    def set_control_pitch(goal):
        def angles():
            row=(out/"continuity.csv").read_text().splitlines()[-1].split(",")
            return float(row[9]),float(row[14])
        if abs(angles()[0]-goal)<.025:
            return
        xt.XTestFakeMotionEvent(display,0,480,270,0)
        x.XSync(display,0)
        time.sleep(.3)
        xt.XTestFakeButtonEvent(display,1,1,0)
        x.XSync(display,0)
        try:
            for _ in range(35):
                _,requested=angles()
                error=goal-requested
                if abs(error)<.025:
                    break
                dy=max(-20,min(20,round(error/.008)))
                xt.XTestFakeRelativeMotionEvent(display,0,dy,0)
                x.XSync(display,0)
                deadline=time.monotonic()+2
                while time.monotonic()<deadline and abs(angles()[1]-requested)<.001:
                    time.sleep(.04)
        finally:
            xt.XTestFakeButtonEvent(display,1,0,0)
            x.XSync(display,0)
        deadline=time.monotonic()+6
        while time.monotonic()<deadline and abs(angles()[0]-goal)>.035:
            time.sleep(.05)
        assert abs(angles()[0]-goal)<.06,(goal,angles())

    direct=mode=="woods_west"
    east=mode=="woods_east"
    control=mode=="woods_control" or east
    angles=[.32,.1,.7] if control else [.1 if direct else .18]
    stations=[]
    for angle in angles:
        if control:
            set_control_pitch(angle)
        else:
            pitch(angle)
        for side in ([-1] if direct else [1] if east else [1,-1]):
            if not east or not stations:
                walk(tx+side*2.1,tz+2.1)
                walk(tx+side*1.4,tz+.65)
            goal=-math.pi/2 if side==1 else math.pi/2
            if not control or abs(math.remainder(goal-float(last()[2]),math.tau))>.06:
                turn(goal)
            time.sleep(3.2 if direct else 1)
            stations.append([angle,side,last()])
            if not east:
                walk(tx+side*1.8,tz+2.2)
            if direct:
                time.sleep(1)
        if not east:
            walk(tx-2.4 if direct else tx,tz+2.6)
    if east:
        walk(tx+3.7,tz+.65)
    walk(tx+3.7,tz+3.3)
    with (out/"continuity.csv").open() as trace:
        frames=list(csv.DictReader(trace))
    near=[r for r in frames if math.hypot(float(r["x"])-tx,float(r["z"])-tz)<3]
    bad=[r for r in near if r["chest_reference"]=="0" and
         (int(r["ground_pixels"])<20 or r["ground_or_wading_block"]=="0")]
    assert len(near)>50 and len(stations)==(3 if east else 6 if control else 1 if direct else 2)
    with (out/"trace.csv").open() as f:
        poses=list(csv.reader(f))
    near_poses=[p for p in poses if math.hypot(float(p[3])-tx,float(p[4])-tz)<3]
    assert not any(int(p[9])+int(p[10]) for p in near_poses),"near-plane crossing"
    if (out/"detour.csv").is_file() and not control:
        with (out/"detour.csv").open() as f:
            shifts=list(csv.reader(f))
        assert any(float(r[2])>.0 for r in shifts),"no occupancy response recorded"
        assert float(shifts[-1][2])==0,"detour failed to release on exit"
        assert all(float(a[1])==float(b[1]) for a,b in zip(shifts,shifts[1:])
                   if float(a[2])>0 and float(b[2])>0),"switched sides during a detour"
    report=dict(stations=stations,frames=len(near),lost=len(bad),interval_samples=bad)
    (out/"forest.json").write_text(json.dumps(report,indent=2))
