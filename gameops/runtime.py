"""Local diagnostics. No credentials, raw page text, screenshots or uploads."""
import argparse
import json
import os
import platform
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from importlib.metadata import version, PackageNotFoundError
from pathlib import Path

from . import __version__
from .browser import observe
from .core import Store, PolicyError

ROOT = Path(__file__).resolve().parents[1]
TARGETS = {
    'taptap': 'https://www.taptap.cn/',
    'xiaohongshu': 'https://www.xiaohongshu.com/',
}
SMOKE = '<!doctype html><title>GameOps smoke</title><h1>Local browser check</h1>'


def revision(root):
    try:
        r = subprocess.run(['git','rev-parse','HEAD'],cwd=root,capture_output=True,text=True,timeout=3,check=True)
        s = r.stdout.strip()
        return s if re.fullmatch(r'[0-9a-f]{40}|[0-9a-f]{64}',s) else None
    except (OSError,subprocess.SubprocessError,UnicodeError):
        return None


def dependency():
    try:
        return version('playwright')
    except PackageNotFoundError:
        return None


def normalize(platform_name, result):
    """Allowlist output fields; never export arbitrary strings from a page/error."""
    status = result.get('status')
    if status not in ('observed','blocked','unavailable','needs_review'):
        return {'platform':platform_name,'status':'unavailable','code':'invalid_result'}
    out = {'platform':platform_name,'status':status}
    if status == 'observed':
        out['code'] = 'visible_candidates_only'
        for key in ('headings','candidates'):
            values = result.get(key)
            out['heading_count' if key=='headings' else 'candidate_count'] = min(len(values),15) if isinstance(values,list) else 0
    elif status == 'blocked':
        out['code'] = 'access_restriction'
    elif status == 'needs_review':
        out['code'] = 'no_visible_candidates'
    else:
        reason = result.get('reason','')
        reason = reason if isinstance(reason,str) else ''
        if 'ERR_BLOCKED_BY_ADMINISTRATOR' in reason:
            out['code'] = 'environment_policy'
        elif 'ERR_NAME_NOT_RESOLVED' in reason:
            out['code'] = 'dns'
        elif 'timeout' in reason.lower() or 'ERR_TIMED_OUT' in reason:
            out['code'] = 'timeout'
        else:
            out['code'] = 'navigation_unavailable'
    http = result.get('http_status')
    if type(http) is int and 100 <= http <= 599:
        out['http_status'] = http
    return out


def run_doctor(root=ROOT, *, probe='none', observer=None):
    if probe not in ('none','all',*TARGETS):
        raise ValueError('invalid probe selection')
    root = Path(root)
    observer = observer or observe
    names = list(TARGETS) if probe == 'all' else [] if probe == 'none' else [probe]
    report = {
        'schema':1,
        'version':__version__,
        'revision':revision(root),
        'created_utc':datetime.now(timezone.utc).isoformat(timespec='seconds'),
        'environment':{'os':platform.system(),'python':platform.python_version(),'playwright':dependency()},
        'mode':'public_read_only' if names else 'offline_fixture',
        'local':{'config':'fail','browser':'skipped','storage':'skipped'},
        'probes':[],
    }
    local = report['local']
    try:
        cfg = json.loads((root/'config/studio.json').read_text(encoding='utf-8'))
        # Check fixed platform config, without allowing an altered config to widen probe hosts.
        expected = {'taptap':{'taptap.cn','taptap.com','taptap.io'},'xiaohongshu':{'xiaohongshu.com'}}
        for name, hosts in expected.items():
            configured = set(cfg['platforms'][name]['hosts'])
            if not configured or not configured <= hosts or not any(TARGETS[name].split('/')[2].endswith('.'+h) for h in configured):
                raise ValueError('bad config')
        local['config']='pass'
    except (OSError,ValueError,KeyError,TypeError,AttributeError):
        cfg = None
    if cfg is not None:
        try:
            r = observer('taptap',TARGETS['taptap'],cfg,fixture_html=SMOKE,timeout=15000)
            local['browser']='pass' if r.get('status')=='observed' and r.get('fixture') is True else 'fail'
        except Exception:
            local['browser']='fail'
    if all(local[k]=='pass' for k in ('config','browser')):
        try:
            (root/'runtime').mkdir(parents=True,exist_ok=True)
            # A disposable file validates write access without modifying the operational DB.
            with tempfile.TemporaryFile(dir=root/'runtime') as f:
                f.write(b'gameops'); f.seek(0)
                if f.read()!=b'gameops': raise OSError('storage check failed')
            local['storage']='pass'
        except OSError:
            local['storage']='fail'
    if not names:
        return report
    if any(v!='pass' for v in local.values()):
        report['probes']=[{'platform':n,'status':'skipped_local_failure','code':'local_not_ready'} for n in names]
        return report
    store = None
    try:
        store=Store(root/'runtime/gameops.sqlite3',cfg)
        for name in names:
            try:
                store.active()
            except PolicyError:
                report['probes'].append({'platform':name,'status':'skipped_hold','code':'persistent_hold'})
                continue
            try:
                raw=observer(name,TARGETS[name],cfg,timeout=15000)
                result=normalize(name,raw)
            except Exception:
                result={'platform':name,'status':'unavailable','code':'probe_exception'}
            if result['status']=='blocked':
                store.stop('Runtime doctor: public browser access restriction; manual review required')
            report['probes'].append(result)
    except Exception:
        local['storage']='fail'
        done={r['platform'] for r in report['probes']}
        report['probes'].extend({'platform':n,'status':'skipped_local_failure','code':'storage_failure'} for n in names if n not in done)
    finally:
        if store is not None:
            store.close()
    return report


def exit_code(report):
    if any(v!='pass' for v in report['local'].values()):
        return 2
    if any(r['status']!='observed' for r in report['probes']):
        return 3
    return 0


def write_report(root, report):
    directory=Path(root)/'runtime'
    directory.mkdir(parents=True,exist_ok=True)
    target=directory/'doctor.json'
    tmp=None
    try:
        with tempfile.NamedTemporaryFile(mode='w',encoding='utf-8',dir=directory,prefix='.doctor-',suffix='.tmp',delete=False) as f:
            tmp=Path(f.name)
            json.dump(report,f,ensure_ascii=False,indent=2)
            f.write('\n')
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp,target)
    finally:
        if tmp is not None:
            tmp.unlink(missing_ok=True)
    return target


def main(argv=None):
    p=argparse.ArgumentParser(description='GameOps local Runtime diagnostic; offline by default')
    p.add_argument('--probe',choices=('none','taptap','xiaohongshu','all'),default='none',help='explicit public read-only site check')
    a=p.parse_args(argv)
    report=run_doctor(probe=a.probe)
    try:
        write_report(ROOT,report)
    except OSError:
        print('Cannot write runtime/doctor.json. Check local directory permissions.',file=sys.stderr)
        return 2
    print(json.dumps(report,ensure_ascii=True,indent=2))
    print('Report: runtime/doctor.json')
    return exit_code(report)


if __name__=='__main__':
    raise SystemExit(main())
