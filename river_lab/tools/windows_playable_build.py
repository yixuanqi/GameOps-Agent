import hashlib,json,os,pathlib,shutil,subprocess,tempfile
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'reports';out.mkdir(exist_ok=True)
engine=pathlib.Path(os.environ['GODOT_BIN']).resolve()
def run(name,args,cwd=root,seconds=150):
    with (out/(name+'.log')).open('w',encoding='utf8') as stream:
        p=subprocess.run([str(x) for x in args],cwd=cwd,stdout=stream,stderr=subprocess.STDOUT,timeout=seconds)
    content=(out/(name+'.log')).read_text(encoding='utf8',errors='replace')
    print(content,flush=True);print(name,'EXIT',p.returncode,flush=True)
    assert p.returncode==0,(name,p.returncode)
    assert not any(x in content for x in ('SCRIPT ERROR','Parse Error','Failed loading resource','ERROR:')),(name,'engine errors')
    return content
run('version',[engine,'--version'])
assert '4.5.2.stable' in (out/'version.log').read_text()
run('acquire',['python',root/'tools/acquire_assets.py'])
run('import',[engine,'--headless','--path',root,'--editor','--import'])
run('test',[engine,'--headless','--path',root,'res://scenes/river_playable.tscn','--','--verify','--report',out/'battle-test.json'],seconds=85)
assert 'PASS=true' in (out/'test.log').read_text(errors='replace')
project=root/'project.godot'
config=project.read_text(encoding='utf8');assert 'run/main_scene="res://scenes/river_playable.tscn"' in config
project.write_text(config.replace('run/main_scene="res://scenes/river_playable.tscn"','run/main_scene="res://scenes/river_playable.tscn"'),encoding='utf8')
build=pathlib.Path(os.environ['RUNNER_TEMP'])/'battle-release';build.mkdir(exist_ok=False)
exe=build/'RiverPlayable.exe'
run('export',[engine,'--headless','--path',root,'--export-release','Windows Desktop',exe],seconds=240)
assert exe.is_file() and (build/'RiverPlayable.pck').is_file()
shutil.copytree(out/'licenses',build/'licenses')
(build/'README.txt').write_text('Lowpoly River Battle Lab. Run RiverPlayable.exe. Imported Quaternius slime/fox, painted bank foam and fish. Default interactive. WASD camera-relative move; hold SHIFT sprint or swim faster; J/LMB tap sword; LMB drag orbit camera; hold RMB and move mouse to aim center reticle, release to shoot; SPACE jump; F1 demo; R restart. CC0 source licenses included.\n')
if os.environ.get("RIVER_V094_PREVIEW")=="1":
    (build/'Try-Aim-V094.cmd').write_bytes(b'@echo off\r\nstart "" "%~dp0RiverPlayable.exe" -- --aim-v094\r\n')
    with (build/'README.txt').open('a') as readme:
        readme.write("V0.9.4 comparison only: use Try-Aim-V094.cmd for the opt-in aim preview. Open RiverPlayable.exe directly for the unchanged default.\n")
shutil.copyfile(out/'asset-manifest.json',build/'asset-manifest.json')
shutil.copyfile(out/'creature-assets.json',build/'creature-assets.json')
shutil.copyfile(out/'archery-assets.json',build/'archery-assets.json')
with tempfile.TemporaryDirectory() as td:
    clean=pathlib.Path(td)/'release';shutil.copytree(build,clean)
    log=run('release-smoke',[clean/exe.name,'--headless','--audio-driver','Dummy','--log-file',out/'release-engine.log','--','--verify','--report',out/'release-test.json'],cwd=clean,seconds=85)
    assert all(json.loads((out/'release-test.json').read_text())['checks'].values())
    run('release-abilities',[clean/exe.name,'--headless','--audio-driver','Dummy','--','--ability-test','--report',out/'release-abilities.json'],cwd=clean,seconds=50)
    assert all(json.loads((out/'release-abilities.json').read_text())['checks'].values())
    if os.environ.get("RIVER_V094_PREVIEW")=="1":
        run('release-aim-preview',[clean/exe.name,'--headless','--audio-driver','Dummy','--','--aim-v094','--ability-test','--report',out/'release-aim-preview.json'],cwd=clean,seconds=50)
        preview=json.loads((out/'release-aim-preview.json').read_text())
        assert all(preview['checks'].values()) and preview['abilities']['aim_v094_preview'] is True

shutil.make_archive(str(out/'RiverPlayable-Windows'),'zip',build)
(out/'release-manifest.json').write_text(json.dumps({p.relative_to(build).as_posix():{'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in build.rglob('*') if p.is_file()},indent=2))
print('PLAYABLE_WINDOWS_RELEASE PASS actual standalone EXE headless replay',flush=True)
