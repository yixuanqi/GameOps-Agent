import argparse,json,sys
from pathlib import Path
from .core import Store,PolicyError

def main():
    p=argparse.ArgumentParser(description='GameOps: browser observations → drafts → human review')
    p.add_argument('--db',default='runtime/gameops.sqlite3'); p.add_argument('--config',default='config/studio.json')
    sub=p.add_subparsers(dest='cmd',required=True)
    for name in ('ingest','draft'):
        s=sub.add_parser(name); s.add_argument('file')
    for name in ('show','approve','reject','cancel','record_sent'):
        s=sub.add_parser(name); s.add_argument('id',type=int)
        if name=='record_sent': s.add_argument('--receipt',required=True)
    sub.add_parser('report'); sub.add_parser('plan'); sub.add_parser('resume')
    b=sub.add_parser('browse'); b.add_argument('platform'); b.add_argument('url')
    s=sub.add_parser('hold'); s.add_argument('reason')
    a=p.parse_args(); Path(a.db).parent.mkdir(parents=True,exist_ok=True)
    store=Store(a.db,json.loads(Path(a.config).read_text(encoding='utf-8')))
    try:
        if a.cmd in ('ingest','draft'):
            result={'id':getattr(store,a.cmd)(json.loads(Path(a.file).read_text(encoding='utf-8')))}
        elif a.cmd=='report': result=store.report()
        elif a.cmd=='plan': result=store.plan()
        elif a.cmd=='browse':
            from .browser import observe
            store.active(); result=observe(a.platform,a.url,store.cfg)
            if result['status']=='blocked': store.stop('浏览器检测到访问限制；需人工处理')
        elif a.cmd=='show': result=store.get(a.id)
        elif a.cmd=='hold': store.stop(a.reason); result={'hold':True}
        else:
            if not sys.stdin.isatty(): raise PolicyError('人工操作需要交互终端；Agent 不得代替用户审批或确认发送')
            if a.cmd!='resume': print(json.dumps(store.get(a.id),ensure_ascii=False,indent=2))
            if input(f'人工确认 {a.cmd}？输入 CONFIRM: ')!='CONFIRM': raise PolicyError('未确认')
            if a.cmd=='resume': store.resume(); result={'hold':False}
            else: result=store.transition(a.id,a.cmd,getattr(a,'receipt',None))
        print(json.dumps(result,ensure_ascii=False,indent=2)); return 0
    except (PolicyError,KeyError,ValueError,TypeError,OSError) as exc: print(str(exc),file=sys.stderr); return 2
    finally: store.close()
if __name__=='__main__': raise SystemExit(main())
