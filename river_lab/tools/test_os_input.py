"""Drive a real Godot X11 window using xdotool. No Input.action_press or mock."""
import os,pathlib,subprocess,sys,time,json
root=pathlib.Path(__file__).resolve().parents[1];out=root/'reports';out.mkdir(exist_ok=True)
log=out/'os-input.log';report=out/'os-input.json'
def x(*args):return subprocess.check_output(['xdotool',*map(str,args)],text=True,timeout=10).strip()
def press(key,seconds=.12):
    x('keydown',key);time.sleep(seconds);x('keyup',key)
with log.open('w',encoding='utf8') as f:
    proc=subprocess.Popen([os.environ['GODOT_BIN'],'--path',str(root),'--rendering-method','gl_compatibility','--audio-driver','Dummy','--','--input-smoke','--report',str(report)],stdout=f,stderr=subprocess.STDOUT,env=dict(os.environ,LIBGL_ALWAYS_SOFTWARE='1'))
    try:
        for _ in range(200):
            if proc.poll() is not None:raise RuntimeError('engine ended early')
            if 'PLAYABLE_READY manual=true' in log.read_text(errors='replace'):break
            time.sleep(.1)
        else:raise RuntimeError('manual ready not reached')
        win=x('search','--sync','--onlyvisible','--pid',proc.pid).splitlines()[-1]
        x('windowfocus','--sync',win);time.sleep(1.0)
        press('a',.85);time.sleep(.2);press('d',.28);time.sleep(.3)
        press('j');time.sleep(2.2)
        x('mousemove','--window',win,'640','360');x('click','1');time.sleep(2.4)
        press('space');time.sleep(1.6)
        press('F10')
        code=proc.wait(timeout=25)
        assert code==0,(code,log.read_text(errors='replace')[-5000:])
        d=json.loads(report.read_text());assert all(d['checks'].values()),d
        print('REAL_OS_INPUT PASS',json.dumps(d))
    finally:
        if proc.poll() is None:proc.terminate();proc.wait(timeout=10)
        print(log.read_text(errors='replace')[-12000:])
