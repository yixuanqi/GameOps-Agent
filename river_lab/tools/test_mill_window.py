"""Drive a running mill window through OS keyboard input and read its physics trace."""
from capture_mill_spawn import capture
import os
import pathlib
import subprocess
import time

root = pathlib.Path("river_lab")
out = root / "reports"
log = out / "mill.log"
def key(*args):
    subprocess.run(["xdotool", *args], check=True)

def restart():
    key("key","Escape")
    time.sleep(.25)
    key("key","Tab")
    key("key","Return")

def state_frame(name):
    previous = log.read_text().count("MILL_REVIEW_FRAME_READY")
    key("key","F9")
    for _ in range(1500):
        if log.read_text().count("MILL_REVIEW_FRAME_READY") > previous:
            break
        time.sleep(.05)
    else:
        raise AssertionError("matched return camera did not reach its capture phase")
    time.sleep(.12)
    capture(out/name)
    key("key","F9")

def trace():
    rows = [line.split() for line in log.read_text(errors="replace").splitlines() if line.startswith("MILL_TRACE ")]
    if not rows:
        return None
    _, x, z, state, running, channel, yaw = rows[-1]
    return float(x), float(z), state, running == "true", channel == "true"

def walk(axis, target, expected=None):
    observed = set()
    positive, negative = ("w", "s") if axis == 0 else ("d", "a")
    pos = trace()[axis]
    sign = 1 if target > pos else -1
    button = positive if sign > 0 else negative
    key("keydown", button)
    try:
        for _ in range(800):
            x,z,state,running,channel = trace()
            observed.add(state)
            if sign * (target - (x,z)[axis]) < .15:
                break
            time.sleep(.05)
        else:
            raise AssertionError(("stuck", axis, target, trace()))
    finally:
        key("keyup", button)
    print("walk",axis,target,trace(),observed,flush=True)
    if expected == "dry":
        assert observed == {"land"}, observed
    if expected == "wet":
        assert {"swim", "wade"} <= observed, observed

if __name__ == "__main__":
    with log.open("w") as stream:
        game = subprocess.Popen([os.environ["GODOT_BIN"], "--path", str(root), "--resolution", "800x450", "--position","0,0","--","--mill-trace"],stdout=stream,stderr=subprocess.STDOUT)
        try:
            for _ in range(600):
                if trace(): break
                assert game.poll() is None
                time.sleep(.1)
            assert trace()
            time.sleep(.7)
            capture(out/"mill-after.png")
            key("key","e")
            time.sleep(.4)
            assert not trace()[3]
            walk(1,12)
            walk(0,8,"dry")
            walk(1,5.3)
            walk(0,-9,"wet")
            assert not trace()[3]
            walk(0,8,"wet")
            key("key","e")
            time.sleep(.6)
            assert trace()[3]
            walk(1,12)
            walk(0,-9,"dry")
            walk(1,4.9)
            walk(0,8,"wet")
            assert trace()[3]
            assert not trace()[4]
            walk(0,-9,"wet")
            walk(1,9)
            time.sleep(3.5)
            assert "MILL_FLOUR_DELIVERED" in log.read_text()
            state_frame("mill-only.png")
            key("key","e")
            time.sleep(.5)
            assert trace()[3:5] == (True, True)
            restart()
            for _ in range(200):
                time.sleep(.1)
                if trace()[3:5] == (False, False):
                    break
            assert trace()[3:5] == (False, False)
            start_segment = time.monotonic()
            walk(1,9)
            key("key","e")
            time.sleep(1)
            assert trace()[3:5] == (False, True)
            time.sleep(1.2)
            walk(1,5.3)
            walk(0,8,"wet")
            walk(1,12)
            walk(0,-9,"dry")
            walk(1,9)
            assert trace()[3:5] == (False, True)
            assert "MILL_FLOUR_DELIVERED" not in log.read_text().rsplit("MILL_WALK_READY",1)[-1]
            state_frame("mill-channel-only.png")
            walk(1,5.3)
            walk(0,8,"wet")
            key("key","m")
            key("key","e")
            time.sleep(4)
            assert trace()[3:5] == (True, True)
            walk(1,12)
            walk(0,-9,"dry")
            walk(1,9)
            time.sleep(2)
            capture(out/"mill-return.png")
            duration = time.monotonic() - start_segment
            (out/"mill-segment.txt").write_text(str(duration))
            print("MILL_WINDOW_ROUTES PASS",flush=True)
        finally:
            game.terminate()
            game.wait(timeout=15)
