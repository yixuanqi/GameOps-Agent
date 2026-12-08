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
        time.sleep(1.4)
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
        game.key("key","r")
        for _ in range(400):
            time.sleep(.1)
            if game.trace() and not game.trace()[3] and fruit()=="AT_TREE":break
        assert not game.trace()[3] and fruit()=="AT_TREE"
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
    finally:
        proc.terminate()
        proc.wait(timeout=15)
