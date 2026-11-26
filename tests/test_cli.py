import subprocess,sys,os
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def test_noninteractive_approval_denied(tmp_path):
    base=[sys.executable,'-m','gameops','--db',str(tmp_path/'db')]
    def run(*args): return subprocess.run(base+list(args),cwd=ROOT,input='CONFIRM\n',text=True,capture_output=True)
    assert run('ingest','fixtures/observation.json').returncode==0
    assert run('draft','fixtures/discussion.json').returncode==0
    assert run('approve','1').returncode==2
    assert '人工操作' in run('approve','1').stderr
    assert 'pending' in run('show','1').stdout
