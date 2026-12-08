import hashlib, json, os, pathlib, shutil, subprocess, tempfile
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'reports'/'windows'
out.mkdir(parents=True, exist_ok=True)
engine=pathlib.Path(os.environ['GODOT_BIN']).resolve()
def run(name, args, cwd=root, seconds=120, required=True):
    log=out/(name+'.log')
    print(name, subprocess.list2cmdline([str(x) for x in args]), flush=True)
    with log.open('w',encoding='utf-8') as stream:
        try:
            p=subprocess.run([str(x) for x in args],cwd=cwd,stdout=stream,stderr=subprocess.STDOUT,timeout=seconds)
            code=p.returncode
        except subprocess.TimeoutExpired:
            code=124
    content=log.read_text(encoding='utf-8',errors='replace')
    print(content,flush=True)
    print(name,'EXIT',code,flush=True)
    if required and code != 0: raise SystemExit(code or 1)
    return code,content
run('version',[engine,'--version'])
assert '4.5.2.stable' in (out/'version.log').read_text()
run('help',[engine,'--help'])
run('fixture',['python',root/'tools/make_fixture.py'])
_,import_log=run('import',[engine,'--headless','--path',root,'--editor','--import'])
assert not any(x in import_log for x in ('SCRIPT ERROR','Parse Error','Failed loading resource','ERROR:'))
_,green=run('green',[engine,'--headless','--path',root,'--script','res://tests/run_tests.gd'])
assert 'TEST_SUMMARY total=9 failed=0' in green
build=pathlib.Path(os.environ['RUNNER_TEMP'])/'godot-release'
build.mkdir(exist_ok=False)
exe=build/'MountainValleyLab.exe'
_,export_log=run('export',[engine,'--headless','--path',root,'--export-release','Windows Desktop',exe],seconds=240)
assert exe.is_file() and exe.stat().st_size>1000000
assert (build/'MountainValleyLab.pck').is_file()
assert not any(x in export_log for x in ('SCRIPT ERROR','Parse Error','Failed loading resource','ERROR:'))
# Package is copied to a new directory without source, .godot cache, or editor.
with tempfile.TemporaryDirectory(prefix='godot-package-smoke-') as tmp:
    clean=pathlib.Path(tmp)/'unpacked'
    shutil.copytree(build,clean)
    game=clean/exe.name
    _,log=run('release-smoke',[game,'--headless','--audio-driver','Dummy','--log-file',out/'release-engine.log','--','--release-smoke'],cwd=clean,seconds=45)
    assert 'RELEASE_SMOKE grounded=true blocked=true asset=true release=true graphical=false image_ok=true' in log or 'RELEASE_SMOKE grounded=true blocked=true asset=true release=true graphical=false image_ok=true' in (out/'release-engine.log').read_text(errors='replace')
    code,window=run('release-window',[game,'--audio-driver','Dummy','--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle','--log-file',out/'window-engine.log','--','--release-window',out/'viewport.png'],cwd=clean,seconds=60,required=False)
    englog=out/'window-engine.log'
    combined=window+(englog.read_text(errors='replace') if englog.exists() else '')
    graphical=code==0 and (out/'viewport.png').is_file() and 'RELEASE_SMOKE grounded=true blocked=true asset=true release=true graphical=true image_ok=true' in combined
    if not graphical:
        print('Windows graphical smoke not passed; headless release evidence remains separate.',flush=True)
manifest={p.name: {'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in build.iterdir() if p.is_file()}
(out/'result.json').write_text(json.dumps({'headless_release':'PASS','graphical_release':'PASS' if graphical else 'FAIL','files':manifest},indent=2))
shutil.make_archive(str(out/'windows-release'),'zip',build)
print('WINDOWS_RELEASE_RESULT headless=PASS graphical='+('PASS' if graphical else 'FAIL'),flush=True)
