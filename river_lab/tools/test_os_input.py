"""Drive a real Godot X11 window using xdotool. No Input.action_press or mock."""
import os,pathlib,subprocess,sys,time,json
root=pathlib.Path(__file__).resolve().parents[1];out=root/'reports';out.mkdir(exist_ok=True)
log=out/'os-input.log';report=out/'os-input.json';caps=out/'os-captures';caps.mkdir(exist_ok=True)
def x(*args):return subprocess.check_output(['xdotool',*map(str,args)],text=True,timeout=10).strip()
def wait_marker(marker,seconds=35):
    end=time.monotonic()+seconds
    while time.monotonic()<end:
        if marker in log.read_text(errors='replace'):return
        if proc.poll() is not None:raise RuntimeError('engine ended before '+marker)
        time.sleep(.15)
    raise RuntimeError('missing real simulation marker '+marker)
def press(key,seconds=.15):
    x('keydown',key);time.sleep(seconds);x('keyup',key)
with log.open('w',encoding='utf8') as f:
    proc=subprocess.Popen([os.environ['GODOT_BIN'],'--path',str(root),'--rendering-method','gl_compatibility','--audio-driver','Dummy','--','--input-smoke','--report',str(report),'--manual-captures',str(caps)],stdout=f,stderr=subprocess.STDOUT,env=dict(os.environ,LIBGL_ALWAYS_SOFTWARE='1'))
    try:
        for _ in range(200):
            if proc.poll() is not None:raise RuntimeError('engine ended early')
            if 'PLAYABLE_READY manual=true' in log.read_text(errors='replace'):break
            time.sleep(.1)
        else:raise RuntimeError('manual ready not reached')
        win=x('search','--sync','--onlyvisible','--pid',proc.pid).splitlines()[-1]
        x('windowfocus','--sync',win);time.sleep(1.0)
        x('keydown','a')
        wait_marker('OS_MOVE_PROGRESS')
        x('keydown','Shift_L')
        wait_marker('OS_SPRINT_PROGRESS')
        x('keyup','Shift_L')
        wait_marker('OS_SPRINT_RELEASED')
        x('keyup','a')
        press('d',.45)
        press('j')
        wait_marker('OS_ATTACK_STARTED keyboard_attack')
        wait_marker('OS_ATTACK_RECOVERED keyboard_attack')
        x('mousemove','--window',win,'640','360');x('click','1')
        wait_marker('OS_ATTACK_STARTED mouse_attack')
        wait_marker('OS_ATTACK_RECOVERED mouse_attack')
        press('space')
        wait_marker('OS_JUMP_STARTED')
        wait_marker('OS_JUMP_COMPLETED')
        x('mousemove','--window',win,'640','360');x('mousedown','1');time.sleep(.12)
        x('mousemove_relative','--','150','10');time.sleep(.22);x('mouseup','1')
        wait_marker('OS_CAMERA_DRAG_DONE')
        x('mousemove','--window',win,'640','360')
        x('mousedown','3')
        wait_marker('OS_BOW_AIM_STARTED')
        wait_marker('OS_BOW_HELD')
        # Simulate a pointer ownership loss while the actual RMB remains held.
        press('F9')
        wait_marker('OS_AIM_CAPTURE_RESTORED')
        x('mousemove_relative','--','100','-60')
        wait_marker('OS_AIM_CAMERA_MOVED_AFTER_RESTORE')
        x('mousemove_relative','--','-100','60')
        time.sleep(.55)
        # Real aiming locomotion, opposite directions return near the initial point.
        for key in ['a','d','w','s']:
            x('keydown',key)
            try:wait_marker('OS_AIM_WALK_'+key.upper())
            finally:x('keyup',key)
            time.sleep(.20)
        # Genuine held-RMB orbit crossing the wrap boundary, with small vertical variations.
        for i in range(8):
            x('mousemove_relative','--','280',str(25 if i%2==0 else -25))
            time.sleep(.55)
        wait_marker('OS_AIM_SWEEP_DONE',35)
        assert 'OS_BOW_FIRED' not in log.read_text(errors='replace'), 'shot before release'
        x('mouseup','3')
        wait_marker('OS_BOW_FIRED')
        time.sleep(.6)
        press('F10')
        code=proc.wait(timeout=25)
        assert code==0,(code,log.read_text(errors='replace')[-5000:])
        d=json.loads(report.read_text());assert all(d['checks'].values()),d
        assert d['events']['mouse_attack']==1 and d['actual_swings']['mouse_attack']==1,d
        assert all((caps/(name+'.png')).is_file() for name in ['camera-orbit','bow-nocked-aim','bow-release']),list(caps.glob('*.png'))
        assert len(list(caps.glob('bow-orbit-*.png')))>=6,d
        assert all((caps/('bow-walk-'+key+'.png')).is_file() for key in ['a','d','w','s']),d
        print('REAL_OS_INPUT PASS',json.dumps(d))
    finally:
        if proc.poll() is None:
            subprocess.run(['xdotool','keyup','a','d','w','s','j','space','Shift_L'],check=False)
            proc.terminate();proc.wait(timeout=10)
        print(log.read_text(errors='replace')[-12000:])
