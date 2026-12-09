"""Native X11 from spawn to the shoal fork and the back of the village cart."""
import csv
import math
import time

def run_route(mode,out,walk,turn,key,last,rows):
    def read_plate():return (out/"bridge_state").read_text().strip().split()
    def settle():time.sleep(1.6)
    wet=mode=="moon_wet"
    if wet:
        walk(-9.,9.);key("e",True);time.sleep(.20);key("e",False)
    walk(-9.3,12.)
    walk(8.2,12.)
    if wet:
        walk(8.,5.3);key("e",True);time.sleep(.24);key("e",False)
        walk(8.2,12.)
    walk(11.65,13.6);walk(11.65,21.8);walk(10.8,25.8)
    walk(8.58,26.34,.14)
    turn(.93)
    start=int(last()[0]);print("FORK",last(),read_plate(),flush=True)
    if mode=="moon_original":
        walk(10.8,25.8);walk(11.65,21.8);walk(11.65,13.6)
        walk(8.2,12.);turn(-math.pi/2);walk(-8.25,12.)
    else:
        def point(i):
            t=i/18
            return (8.4-16.65*t,26.2-12.25*t-1.45*math.sin(math.pi*t))
        walk(*point(.83),.15);settle()
        print("HALF",read_plate(),last(),flush=True)
        assert .12<float(read_plate()[0])<.99 and read_plate()[2]=="false"
        walk(8.58,26.34,.14);settle()
        assert float(read_plate()[0])<.05
        print("FORK_AFTER_TRIAL",last(),flush=True)
        walk(*point(1.85),.18);settle()
        assert read_plate()[2]=="true"
        for i in range(2,19):
            walk(*point(i),.26)
            assert last()[1]=="land",last()
        walk(-8.25,12.)
    walk(-8.35,9.05)
    walk(-9.05,6.85,.27)
    end=int(last()[0]);legs=[r for r in rows() if start<=int(r[0])<=end]
    dist=sum(math.hypot(float(a[3])-float(b[3]),float(a[4])-float(b[4])) for a,b in zip(legs,legs[1:]))
    assert all(r[1]=="land" for r in legs)
    print("CART",last(),"length",dist,"seconds",(end-start)/1000,read_plate(),flush=True)
    if not wet:
        with (out/"bank.csv").open() as f: assert list(csv.DictReader(f))[-1]["meal"]=="0"
    if wet:
        def snapshot():
            with (out/"bank.csv").open() as f:return list(csv.DictReader(f))[-1]
        deadline=time.monotonic()+65
        while time.monotonic()<deadline and snapshot()["meal"]!="2":
            time.sleep(.12)
        result=snapshot()
        assert (result["meal"],result["mixes"],result["mill"],result["pond"])==("2","1","true","true"),result
        # Take the planted side back to the village landing. Cross the new deck in reverse.
        walk(-10.65,7.60);walk(-11.60,8.42);walk(-12.12,9.43);walk(-12.12,10.58)
        walk(-11.60,11.70);walk(-10.55,12.58);walk(-9.20,12.98);walk(-8.25,13.95)
        for i in range(17,-1,-1):
            walk(*point(i),.27)
            assert last()[1]=="land"
        for label,expected in [("raised","false"),("partial","false"),("locked","true")]:
            with (out/(label+".csv")).open() as f:probes=list(csv.reader(f))
            assert len(probes)==18 and all(v[-1]==expected for v in probes),(label,probes)
        print("REVERSE WATER STORY SECTIONS PASS",snapshot(),flush=True)
