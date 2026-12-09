"""Play both pear outcomes through OS inputs, including a detour with the basket."""
import math
import os
import pathlib
import subprocess
import time
import test_mill_window as game

out = game.out
game.log = out/"pear.log"
def lines():
    return game.log.read_text(errors="replace").splitlines()

def fruit():
    return [l.split()[1] for l in lines() if l.startswith("PEAR_STATE ")][-1]

def use(expected):
    game.key("key","e")
    time.sleep(.65)
    assert fruit()==expected,(fruit(),expected,game.trace())

def photo(name):
    subprocess.run(["import","-window","root",str(out/("pear-"+name+".png"))],check=True)
    print("PEAR_PHOTO",name,game.trace(),fruit(),flush=True)

def yaw():
    return float([l for l in lines() if l.startswith("MILL_TRACE ")][-1].split()[-1])

def look(target):
    for _ in range(8):
        error = (target-yaw()+math.pi)%(2*math.pi)-math.pi
        if abs(error)<.025:return
        game.key("mousemove","400","225")
        game.key("mousedown","1")
        game.key("mousemove_relative","--",str(round(-error/.005)),"0")
        time.sleep(.2)
        game.key("mouseup","1")
        time.sleep(.7)
    assert abs((target-yaw()+math.pi)%(2*math.pi)-math.pi)<.04,(target,yaw())

def ready():
    for _ in range(600):
        if game.trace() and any(l.startswith("PEAR_STATE") for l in lines()):return
        time.sleep(.1)
    raise RuntimeError("pear scene did not start")

def tree():
    game.walk(1,16.4)
def nest():
    game.walk(1,20.25)
def cart():
    game.walk(1,7.3)

with game.log.open("w") as stream:
    proc=subprocess.Popen([os.environ["GODOT_BIN"],"--path",str(game.root),"--resolution","800x450","--position","0,0","--","--mill-trace"],stdout=stream,stderr=subprocess.STDOUT)
    try:
        ready()
        game.capture(out/"pear-spawn.png")
        game.walk(0,8,"wet")
        use("AT_TREE")
        assert game.trace()[3]
        time.sleep(4)
        photo("mill-running")
        game.walk(0,-8.35,"wet")
        game.walk(1,10.2)
        photo("seen-from-pond")
        tree()
        game.walk(1,14.85)
        look(-.94)
        photo("look-back-mill")
        look(-math.pi/2)
        cart()
        assert fruit()=="AT_TREE"
        tree()
        use("CARRIED")
        # Turn back while carrying; visiting the tree again cannot duplicate it.
        game.walk(1,12)
        tree()
        use("CARRIED")
        nest()
        use("AT_NEST")
        use("AT_NEST")
        game.walk(1,18.4)
        look(-1.95)
        for _ in range(300):
            frames = [row.split() for row in lines() if row.startswith("PEAR_RETURN ")]
            if frames and frames[-1][-2]=="Graze" and 3.2 <= float(frames[-1][-1]) < 3.85:
                break
            time.sleep(.05)
        else:
            raise AssertionError("grass-nest grazing pose did not appear")
        photo("animal-fed")
        look(-math.pi/2)
        cart()
        use("AT_NEST")
        tree()
        use("AT_NEST")
        nest()
        assert fruit()=="AT_NEST"
        cart()
        assert lines().count("PEAR_CHOICE AT_NEST")==1
        print("PEAR_NEST_RETURN PASS",flush=True)
        game.restart()
        for _ in range(400):
            time.sleep(.1)
            if game.trace() and not game.trace()[3] and fruit()=="AT_TREE":break
        assert not game.trace()[3] and fruit()=="AT_TREE"
        game.walk(1,9)
        use("AT_TREE")
        assert game.trace()[3:5] == (False, True)
        game.walk(0,-8.35)
        tree()
        use("CARRIED")
        photo("carrying")
        game.walk(1,10.4)
        game.walk(1,14)
        cart()
        use("ON_CART")
        use("ON_CART")
        game.walk(1,20.25)
        use("ON_CART")
        cart()
        game.walk(1,5.65)
        look(-1.86)
        photo("cart-delivered")
        assert lines().count("PEAR_CHOICE ON_CART")==1
        print("PEAR_CART_RETURN PASS",flush=True)
        look(-math.pi/2)
        game.walk(1,9)
        time.sleep(1.5)
        after_reset = "\n".join(lines()).rsplit("MILL_WALK_READY",1)[-1].splitlines()
        frames = [row.split() for row in after_reset if row.startswith("PEAR_RETURN ")]
        assert len(frames) >= 4
        assert all(abs(float(row[3])) < .0001 and float(row[4]) < .14 and row[5]=="false" for row in frames)
        assert all(row[1] == "52a49a" for row in frames[-4:]), frames[-4:]
        assert any(line.startswith("CRESCENT_DRINK ") for line in after_reset), "missing head-down contact at the repaired pond"
        assert game.trace()[3:5] == (False, True) and fruit()=="ON_CART"
        assert after_reset.count("PEAR_CHOICE ON_CART")==1
        game.state_frame("pear-channel-cart-return.png")
        print("PEAR_CHANNEL_ONLY_CART_RETURN PASS",flush=True)
    finally:
        proc.terminate()
        proc.wait(timeout=15)
