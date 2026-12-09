"""Drive normal Godot window input. Read collision and animation state after movement."""
import os
from pathlib import Path
import subprocess
import sys
import time
import test_mill_window as game

route = sys.argv[1]
game.log = game.out / ("shoal-" + route + ".log")

def rows():
    return [line.split() for line in game.log.read_text(errors="replace").splitlines()
            if line.startswith("SHOAL ")]

def expect(condition, message, timeout=7):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        if condition():
            return
        time.sleep(.1)
    raise AssertionError((message, rows()[-3:]))

def frame(name):
    subprocess.run(["import","-window","root",str(game.out / ("shoal-" + route + "-" + name + ".png"))],check=True)

def turn(target):
    import math
    for _ in range(14):
        yaw = float([l for l in game.log.read_text().splitlines() if l.startswith("MILL_TRACE ")][-1].split()[-1])
        diff = (target-yaw+math.pi)%(2*math.pi)-math.pi
        if abs(diff)<.008:
            return
        game.key("mousemove","400","225")
        game.key("mousedown","1")
        # Godot viewport is stretched to 800x450; observed device yaw is .008 per pixel.
        pixels=round(-diff/.008)
        if abs(pixels)<12:
            game.key("mousemove_relative","--","22","0")
            time.sleep(.16)
            pixels-=22
        game.key("mousemove_relative","--",str(pixels),"0")
        time.sleep(.3)
        game.key("mouseup","1")
        time.sleep(.65)
    raise AssertionError(("camera turn", target))

def cross(z, x, kind):
    settle_axis(1,z)
    first=len(rows())
    game.walk(0,x)
    middle=[r for r in rows()[first:] if abs(float(r[1]))<2.5]
    assert len(middle)>=2, middle
    if kind=="swim":
        assert any(r[3]=="swim" for r in middle), middle
        assert any(r[3]=="wade" for r in rows()[first:]), rows()[first:]
    else:
        assert all(r[3]=="land" and r[4]==kind for r in middle), middle
    expect(lambda: rows()[-1][3]=="land", "exit onto bank")
    print("CROSS", kind, x, flush=True)

def listen(label):
    path = game.out / ("shoal-listen-" + label + ".wav")
    subprocess.run(["ffmpeg","-nostdin","-y","-v","error","-f","pulse","-i","mill.monitor","-t","5","-c:a","pcm_s16le",str(path)],check=True)

def settle_axis(axis, target, other_target=None):
    game.walk(axis,target)
    time.sleep(.35)
    for attempt in range(30):
        actual=float(rows()[-1][axis+1])
        if abs(actual-target)<.22:
            return
        positive,negative=(("w","s"),("d","a"))[axis]
        button=positive if target>actual else negative
        # A cardinal tap can advance half a metre in a software-rendered frame.
        # Alternate the transverse key to reduce travel per tick without drifting.
        transverse=(("a","d"),("w","s"))[axis][attempt%2]
        if other_target is not None:
            other=float(rows()[-1][2-axis])
            transverse=(("d","a"),("w","s"))[axis][int(other>other_target)]
        game.key("keydown",button,"keydown",transverse,"sleep","0.045","keyup",button,"keyup",transverse)
        time.sleep(.5)
    raise AssertionError(("foot placement",target,rows()[-1]))

def foot(end):
    target_z=30.8+end*1.12
    settle_axis(1,target_z,9.45)
    # A forward correction can also move sideways. Confirm both coordinates
    # on the narrow trough before testing its unchanged tilt requirement.
    for _ in range(10):
        x,z=map(float,rows()[-1][1:3])
        if abs(x-9.45)<.22 and abs(z-target_z)<.22:
            break
        if abs(x-9.45)>=.22: settle_axis(0,9.45,target_z)
        else: settle_axis(1,target_z,9.45)
    else: raise AssertionError(("trough placement",rows()[-1]))
    expect(lambda: int(rows()[-1][5])==end and abs(float(rows()[-1][6])+end*.14)<.008,"tilt or level")
    time.sleep(1.5)
    time.sleep(1.2)
    frame({-1:"stone-cup",0:"center",1:"hollow-log"}[end])

with game.log.open("w") as output:
    proc=subprocess.Popen([os.environ["GODOT_BIN"],"--path",str(game.root),"--resolution","800x450","--position","0,0","--","--mill-trace"],stdout=output,stderr=subprocess.STDOUT)
    try:
        expect(lambda: rows() and game.trace(),"normal spawn",80)
        game.capture(game.out / ("shoal-" + route + "-spawn.png"))
        assert abs(game.trace()[0]+9.1)<.3 and abs(game.trace()[1]-5.3)<.3
        opened=route=="white-stones"
        if opened:
            game.walk(1,9)
            game.key("key","e")
            expect(lambda: game.trace()[3:5]==(False,True),"only canal repaired")
        game.walk(1,12)
        game.walk(0,-6.4)
        turn(-2.75)
        frame("bridge-view")
        turn(-1.5708)
        game.walk(0,-8.5)
        if route.startswith("entry-"):
            game.walk(1,22.4)
            enabled=route=="entry-on"
            assert rows()[-1][7:11]==["0","false","false","true"]
            if not enabled:
                game.key("key","m")
                expect(lambda: rows()[-1][10]=="false","music disabled before threshold")
            wav=game.out / ("shoal-"+route+".wav")
            recording=subprocess.Popen(["ffmpeg","-nostdin","-y","-v","error","-f","pulse","-i","mill.monitor","-c:a","pcm_s16le",str(wav)])
            try:
                expect(lambda: wav.exists() and wav.stat().st_size>44,"PCM capture started")
                time.sleep(1.5)
                game.walk(1,25.8)
                expect(lambda: rows()[-1][7]=="1","first entry crossed")
                time.sleep(5)
            finally:
                recording.send_signal(2)
                recording.wait(timeout=10)
            assert rows()[-1][10]==str(enabled).lower()
            print("SHOAL_ENTRY_AUDIO",route,"PASS",flush=True)
        elif route=="sound":
            game.walk(1,24.9)
            time.sleep(3)
            game.walk(1,29)
            game.walk(0,8.4)
            game.walk(1,30.8)
            settle_axis(0,9.45)
            foot(1)
            listen("A")
            frame("listen-A")
            game.key("key","m")
            expect(lambda: rows()[-1][10]=="false","music off")
            listen("B")
            frame("listen-B")
            print("SHOAL_FIXED_M_LISTEN PASS",flush=True)
        else:
            cross(37 if opened else 29,8.3,"walk" if opened else "swim")
            game.walk(1,30.8)
            settle_axis(0,9.45)
            if route=="swim":
                game.key("key","F8")
                expect(lambda: "SHOAL_FIXED_CAMERA true" in game.log.read_text(),"fixed observation camera")
                clip=game.out/"shoal-fixed-diversion.mkv"
                camera_recording=subprocess.Popen(["ffmpeg","-nostdin","-y","-v","error","-thread_queue_size","512","-f","x11grab","-video_size","800x450","-framerate","15","-i",os.environ["DISPLAY"],"-thread_queue_size","512","-f","pulse","-i","mill.monitor","-c:v","libx264","-preset","ultrafast","-pix_fmt","yuv420p","-c:a","aac",str(clip)])
                try:
                    time.sleep(1.5)
                    foot(-1)
                    foot(1)
                    foot(0)
                finally:
                    camera_recording.send_signal(2)
                    camera_recording.wait(timeout=15)
                game.key("key","F8")
                expect(lambda: "SHOAL_FIXED_CAMERA false" in game.log.read_text(),"return to walking camera")
            else:
                foot(-1)
                foot(1)
                foot(0)
            game.walk(1,35.3)
            expect(lambda: rows()[-1][5]=="0","release")
            assert rows()[-1][7]=="1"
            cross(29 if opened else 37,-8.5,"stone" if opened else "walk")
            turn(-.48)
            frame("return-mill")
            turn(-1.5708)
            game.walk(1,9)
            assert game.trace()[3:5]==(False,opened)
            if opened:
                state=[s for s in game.log.read_text().splitlines() if s.startswith("PEAR_RETURN ")][-1].split()
                assert state[1]=="52a49a" and abs(float(state[3]))<.0001, state
                assert "CRESCENT_DRINK " in game.log.read_text(), "repaired pond resident never drank"
            game.walk(1,5.3)
            print("SHOAL_ROUTE",route,"PASS",flush=True)
    finally:
        proc.terminate()
        proc.wait(timeout=15)
        assert 'SCRIPT ERROR:' not in game.log.read_text(errors='replace')
