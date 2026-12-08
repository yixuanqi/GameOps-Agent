"""Drive the bowl story via the game window and inspect the scene after each visit."""
import json
import os
import subprocess
import sys
import time
import test_mill_window as game

route=sys.argv[1]
game.log=game.out/("morning-"+route+".log")

def log():
    return game.log.read_text(errors="replace")

def events():
    return [line.split()[1] for line in log().splitlines() if line.startswith("MORNING_EVENT ")]

def state():
    rows=[line.split()[1:] for line in log().splitlines() if line.startswith("MORNING_STATE ")]
    return rows[-1] if rows else []

def wait(check):
    for _ in range(350):
        if check(): return
        time.sleep(.075)
    raise AssertionError((route,events(),state(),game.trace()))

def snapshot(label):
    subprocess.run(["import","-window","root",str(game.out/("morning-"+route+"-"+label+".png"))],check=True)

def empty(label):
    wait(lambda: state()[:3]==["EMPTY","0","false"])
    assert "pour" not in events() and "ending" not in events() and "dough" not in events()
    snapshot(label)

def mill():
    game.walk(1,5.3)
    game.walk(0,8.0,"wet")
    game.key("key","e")
    wait(lambda: game.trace()[3] and "mill_output" in events())
    time.sleep(1.6)
    snapshot("mill-output")

def visit_shoal():
    game.walk(0,-8.5)
    game.walk(1,29)
    game.walk(0,9.45,"wet")
    game.walk(1,29.68)
    wait(lambda: any(r.startswith("SHOAL ") and r.split()[5]=="-1" for r in log().splitlines()))
    snapshot("on-trough")
    game.walk(1,37)
    game.walk(0,-8.5,"dry")
    game.walk(1,5.3)

def complete():
    wait(lambda: "pour" in events())
    time.sleep(.25)
    snapshot("pour")
    wait(lambda: state()[:3]==["DOUGH","1","true"])
    snapshot("dough")
    e=events()
    assert e.index("mill_output")<e.index("lift_from_cart")<e.index("pour")<e.index("ending")<e.index("dough")
    assert "MILL_FLOUR_DELIVERED" in log()

with game.log.open("w") as output:
    proc=subprocess.Popen([os.environ["GODOT_BIN"],"--path",str(game.root),"--resolution","800x450","--position","0,0","--","--mill-trace"],stdout=output,stderr=subprocess.STDOUT)
    try:
        wait(lambda: state() and game.trace())
        assert abs(game.trace()[0]+9.1)<.3 and abs(game.trace()[1]-5.3)<.3
        if route=="direct-muted":
            game.key("key","m")
            wait(lambda: any(r.startswith("SHOAL ") and r.split()[10]=="false" for r in log().splitlines()))
        wait(lambda: "opening" in events())
        empty("empty-bowl")
        time.sleep(2)
        if route=="shoal-first":
            visit_shoal()
            empty("empty-after-shoal")
            time.sleep(2)
        if route=="canal-pears":
            game.walk(1,9)
            game.key("key","e")
            wait(lambda: game.trace()[3:5]==(False,True))
            game.walk(0,-8.35)
            game.walk(1,16.4)
            game.key("key","e")
            wait(lambda: "PEAR_CHOICE CARRIED" in log())
            game.walk(1,7.3)
            game.key("key","e")
            wait(lambda: "PEAR_CHOICE ON_CART" in log())
            game.walk(1,5.3)
            time.sleep(3)
            empty("empty-after-pears")
            assert game.trace()[3:5]==(False,True)
        else:
            mill()
            if route=="mill-first":
                game.walk(1,12)
                game.walk(0,-8.5,"dry")
                game.walk(1,37)
                game.walk(0,9.45,"dry")
                game.walk(1,29.68)
                wait(lambda: any(r.startswith("SHOAL ") and r.split()[5]=="-1" for r in log().splitlines()))
                assert events().count("pour")==0 and state()[:3]==["EMPTY","0","false"]
                snapshot("upstream-with-mill-running")
                game.walk(1,29)
                game.walk(0,-8.6,"wet")
                game.walk(1,5.3)
            else:
                game.walk(0,-8.7,"wet")
            complete()
            game.walk(1,12)
            game.walk(1,5.3)
            time.sleep(2)
            assert state()[:3]==["DOUGH","1","true"]
            assert all(events().count(c)==1 for c in ["lift_from_cart","pour","ending","dough"])
            snapshot("revisit")
            if route=="mill-first":
                game.key("key","m")
                game.key("key","minus")
                time.sleep(.5)
                game.walk(1,9)
                game.key("key","e")
                wait(lambda: game.trace()[3:5]==(True,True))
                game.walk(0,-8.35)
                game.walk(1,16.4)
                game.key("key","e")
                wait(lambda: "PEAR_CHOICE CARRIED" in log())
                recorder=subprocess.Popen(["ffmpeg","-nostdin","-y","-loglevel","error","-f","x11grab","-video_size","800x450","-framerate","15","-i",os.environ["DISPLAY"],"-c:v","libx264","-preset","ultrafast","-pix_fmt","yuv420p",str(game.out/"pause-and-restart.mp4")])
                try:
                    time.sleep(.5)
                    ready_count=log().count("MILL_WALK_READY")
                    game.key("key","r","keydown","r")
                    time.sleep(1.2)
                    game.key("keyup","r")
                    assert log().count("MILL_WALK_READY")==ready_count and "PAUSE_OPEN" not in log()
                    game.key("mousedown","1","key","Escape","mouseup","1")
                    wait(lambda: "PAUSE_OPEN" in log())
                    game.key("keydown","w")
                    time.sleep(1.25)
                    game.key("keyup","w","key","Escape")
                    wait(lambda: "PAUSE_CONTINUE" in log())
                    def sample(action):
                        return json.loads(next(row.split(" ",1)[1] for row in reversed(log().splitlines()) if row.startswith("PAUSE_"+action+" ")))
                    frozen=sample("OPEN")
                    assert frozen==sample("CONTINUE"), (frozen,sample("CONTINUE"))
                    assert frozen[9:12]==[True,True,1] and frozen[-2:]==[False,-9], frozen
                    time.sleep(.5)
                    assert game.trace()[3:5]==(True,True)
                    game.restart()
                    wait(lambda: "MORNING_READY music=false volume=-9" in log())
                    time.sleep(1)
                finally:
                    recorder.send_signal(2)
                    recorder.wait(timeout=15)
                wait(lambda: state()[:3]==["EMPTY","0","false"] and game.trace()[3:5]==(False,False))
                wait(lambda: "MORNING_READY music=false volume=-9" in log())
                wait(lambda: "MORNING_EVENT opening" in log().rsplit("MORNING_READY",1)[-1])
                time.sleep(2.5)
                snapshot("reset-empty-muted")
        print("MORNING_ROUTE",route,"PASS",events(),flush=True)
    finally:
        proc.terminate()
        proc.wait(timeout=15)
        assert "SCRIPT ERROR:" not in log()
