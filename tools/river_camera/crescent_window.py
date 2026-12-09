"""Drive the exported scene with X11 keys. The observer only reads rendered frames."""
import csv
import json
import math
import time


def run_route(mode, out, walk, turn, key, last):
    def samples():
        with (out / "bank.csv").open() as f:
            return [r for r in csv.DictReader(f) if r.get("actor_px")]

    def frame():
        return samples()[-1]

    def wait_for(predicate, label, timeout=65):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if predicate(frame()):
                return
            time.sleep(.09)
        raise AssertionError((label, frame()))

    def interact():
        key("e", True)
        time.sleep(.22)
        key("e", False)

    marks = {}
    def mark(label):
        marks[label] = int(frame()["ms"])
        (out / "marks.json").write_text(json.dumps(marks, indent=2))

    flour = mode == "crescent_flour"
    wet = mode == "crescent_wet"
    if flour:
        walk(8., 5.3)
        interact()
        wait_for(lambda r: r["mill"] == "true", "open mill")
        walk(8., 12.)
        walk(-7., 12.)
    elif wet:
        walk(-9., 9.)
        interact()
        wait_for(lambda r: r["pond"] == "true", "open canal")

    turn(1.32)
    walk(-6.8, 11.95)
    mark("pond")
    if not flour:
        wait_for(lambda r: r["visit"] == "1", "pond animal leaves")
    route = [
        ((-9.2,12.98),(-7.5,12.65),1.67), ((-10.9,12.2),(-9.35,12.9),1.18),
        ((-12.1,10.6),(-10.7,12.3),.72), ((-12.1,9.43),(-11.75,11.30),.18),
        ((-11.45,8.3),(-12.,9.9),-.42), ((-10.65,7.6),(-11.5,8.4),-.88),
        ((-9.55,7.02),(-10.55,7.57),-1.12)]
    for (ax,az), (x,z), yaw in route:
        if not flour:
            # A player can lag. A later waypoint is still a valid cue to advance.
            index = route.index(((ax,az),(x,z),yaw))
            later = [entry[0] for entry in route[index:]]
            wait_for(lambda r: int(r["visit"]) in (2,3) or any(
                math.hypot(float(r["animal_x"])-px,float(r["animal_z"])-pz)<1.30
                for px,pz in later), "animal traverses bend")
        turn(yaw)
        walk(x,z)
        if x == -12. and z == 9.9:
            mark("bend")
    mark("wheel")
    time.sleep(1.2)
    walk(-9.8,7.45)
    mark("outside_bowl")
    time.sleep(1.)
    walk(-9.05,6.85)
    if flour:
        wait_for(lambda r:r["meal"]=="2", "dough after return")
    mark("village")
    turn(1.25)
    # Reverse, turn back in the hollow, then take the whole bank in reverse.
    for x,z in [(-10.6,7.6),(-11.6,8.42),(-12.12,9.43),(-11.60,8.42),(-12.12,9.43),
                (-12.12,10.58),(-11.60,11.70),(-10.55,12.58),(-9.2,12.98),(-7.9,12.72)]:
        walk(x,z)
    mark("reverse")
    # Return to the same village viewpoint by the original direct route.
    turn(-.25)
    walk(-8.35,9.05)
    walk(-9.05,6.85)
    mark("high_return")
    rows=samples()
    shortcut=[r for r in rows if marks["reverse"]<=int(r["ms"])<=marks["high_return"]]
    assert all(r["state"]=="land" for r in shortcut)
    assert shortcut[-1]["meal"] == ("2" if flour else "0")

    trip=[r for r in rows if marks["pond"]<=int(r["ms"])<=marks["reverse"]]
    assert all(r["state"]=="land" for r in trip)
    assert all((r["pond"]=="true")==wet and (r["mill"]=="true")==flour for r in trip)
    assert all(int(r["mixes"])==0 for r in rows) if not flour else int(trip[-1]["mixes"])==1
    assert "SCRIPT ERROR" not in (out/"game.log").read_text()
    if wet:
        assert any(r["clip"]=="Graze" and 3.20<=float(r["clip_time"])<4.25
                   and math.hypot(float(r["animal_x"])+6.95,float(r["animal_z"])-11.75)<.035 for r in rows)
    if not flour:
        animal_steps=[r for r in trip if r["clip"]=="Walk"]
        for gx,gz in [(-9.2,12.98),(-12.12,10.58),(-10.65,7.60)]:
            assert any(math.hypot(float(r["animal_x"])-gx,float(r["animal_z"])-gz)<.5 and int(r["alpaca_px"])>=8
                       for r in animal_steps), ("animal lost",gx,gz)
    reveal=[r for r in trip if marks["wheel"]-1600<=int(r["ms"])<=marks["outside_bowl"]+900
            and math.hypot(float(r["x"])+7.10,float(r["z"])-5.98)>2.7]
    assert any(int(r["wheel_px"])>=5 and int(r["bowl_px"])>=5 and r["meal"]=="0" for r in reveal), "wheel/empty bowl unreadable before trigger"
    bend = [r for r in trip if float(r["x"]) < -10 and 8 < float(r["z"]) < 11.1 and int(r["ms"]) < marks["wheel"]]
    hidden = next(i for i,r in enumerate(bend) if int(r["wheel_px"]) == int(r["bowl_px"]) == 0)
    assert any(int(r["wheel_px"]) >= 6 and int(r["bowl_px"]) < 3 for r in bend[hidden+1:]), "wheel never emerges first"
    if flour:
        assert any(r["meal"]=="1" for r in trip)
    with (out/"trace.csv").open() as f:
        path=[r for r in csv.reader(f) if len(r)==16 and marks["pond"]<=int(r[0])<=marks["reverse"]]
    assert all(int(r[9])==0 and int(r[10])==0 for r in path),"camera enters solid"
    assert all(int(r["actor_px"]) or int(r["ground_px"]) for r in trip),"lost character and next step"
    print("CRESCENT",mode,"PASS",marks,flush=True)
