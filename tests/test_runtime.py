import json
import shutil
from pathlib import Path
import pytest
from gameops.core import Store, PolicyError
from gameops.runtime import run_doctor, write_report, exit_code

ROOT = Path(__file__).resolve().parents[1]
@pytest.fixture
def root(tmp_path):
    (tmp_path/'config').mkdir()
    shutil.copy(ROOT/'config/studio.json',tmp_path/'config/studio.json')
    return tmp_path

def fake_observer(calls, **outcomes):
    def observe(platform,url,config,**kwargs):
        calls.append((platform,url,kwargs.get('fixture_html') is not None))
        if kwargs.get('fixture_html') is not None:
            return {'status':'observed','fixture':True}
        outcome=outcomes.get(platform, {'status':'observed','headings':['title'],'candidates':[{'url':'secret','title':'secret'}]})
        if isinstance(outcome,Exception): raise outcome
        return outcome
    return observe

def test_default_offline(root):
    calls=[]
    r=run_doctor(root,observer=fake_observer(calls))
    assert r['local']['browser']=='pass'
    assert r['probes']==[]
    assert len(calls)==1 and calls[0][2]
    assert not (root/'runtime/gameops.sqlite3').exists()
    assert exit_code(r)==0

def test_probe_counts_no_content_or_secrets(root):
    calls=[]
    r=run_doctor(root,probe='all',observer=fake_observer(calls,taptap={'status':'observed','title':'PRIVATE test@example.com','url':'https://www.taptap.cn/?token=SECRET','headings':['PRIVATE'],'candidates':[{'title':'SECRET','url':'SECRET'}]}))
    assert [c[0] for c in calls if not c[2]]==['taptap','xiaohongshu']
    assert r['probes'][0]['heading_count']==1 and r['probes'][0]['candidate_count']==1
    serialized=json.dumps(r)
    assert all(x not in serialized for x in ['PRIVATE','SECRET','test@example.com','token='])
    assert exit_code(r)==0

def test_block_persists_and_stops_batch(root):
    calls=[]
    r=run_doctor(root,probe='all',observer=fake_observer(calls,taptap={'status':'blocked','http_status':429,'reason':'PRIVATE'}))
    assert r['probes'][0]['status']=='blocked'
    assert r['probes'][1]['status']=='skipped_hold'
    assert len([c for c in calls if not c[2]])==1
    assert exit_code(r)==3
    calls.clear()
    r2=run_doctor(root,probe='all',observer=fake_observer(calls))
    assert all(x['status']=='skipped_hold' for x in r2['probes'])
    assert all(c[2] for c in calls)

def test_unavailable_not_mislabeled_as_platform_block(root):
    r=run_doctor(root,probe='taptap',observer=fake_observer([],taptap={'status':'unavailable','reason':'Page.goto: net::ERR_BLOCKED_BY_ADMINISTRATOR at PRIVATE'}))
    assert r['probes'][0]['code']=='environment_policy'
    assert r['probes'][0]['status']=='unavailable'
    assert 'PRIVATE' not in json.dumps(r)
    assert exit_code(r)==3
    st=Store(root/'runtime/gameops.sqlite3',json.loads((root/'config/studio.json').read_text()))
    st.active()
    st.close()

def test_exception_is_sanitized(root):
    r=run_doctor(root,probe='xiaohongshu',observer=fake_observer([],xiaohongshu=RuntimeError('password SECRET')))
    assert r['probes'][0]['code']=='probe_exception'
    assert 'SECRET' not in json.dumps(r)
    assert exit_code(r)==3

def test_local_failure_skips_network(root):
    calls=[]
    def bad(*args,**kwargs):
        calls.append(args)
        raise RuntimeError('SECRET')
    r=run_doctor(root,probe='all',observer=bad)
    assert r['local']['browser']=='fail'
    assert len(calls)==1
    assert all(x['status']=='skipped_local_failure' for x in r['probes'])
    assert exit_code(r)==2
    assert 'SECRET' not in json.dumps(r)

def test_missing_config(root):
    (root/'config/studio.json').unlink()
    r=run_doctor(root,probe='all',observer=lambda *a,**k: pytest.fail('should not launch'))
    assert r['local']['config']=='fail'
    assert exit_code(r)==2

def test_write_report_atomic_and_replaces(root):
    r=run_doctor(root,observer=fake_observer([]))
    p=write_report(root,r)
    assert p==root/'runtime/doctor.json'
    assert json.loads(p.read_text(encoding='utf8'))==r
    r['local']['browser']='fail'
    write_report(root,r)
    assert json.loads(p.read_text(encoding='utf8'))==r
    assert list(p.parent.iterdir())==[p]

def test_real_chromium_offline(root):
    r=run_doctor(root)
    assert r['local']['browser']=='pass'
    assert r['probes']==[]
    assert exit_code(r)==0

def test_invalid_probe_rejected(root):
    with pytest.raises(ValueError): run_doctor(root,probe='feishu')
