import hashlib, json, sqlite3, re
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit

class PolicyError(ValueError): pass

def now(): return datetime.now(timezone.utc).isoformat(timespec='seconds')
def norm(s): return ' '.join(s.split()).casefold()
def digest(s): return hashlib.sha256(norm(s).encode()).hexdigest()
def required(obj, key):
    v=obj.get(key)
    if not isinstance(v,str) or not v.strip(): raise PolicyError(f'缺少 {key}')
    return v.strip()
def checked(obj,key): return obj.get(key) is True

class Store:
    def __init__(self, db, config):
        self.cfg=config
        self.db=sqlite3.connect(db); self.db.row_factory=sqlite3.Row
        self.db.execute('PRAGMA foreign_keys=ON')
        self.db.executescript('''
        CREATE TABLE IF NOT EXISTS evidence(id INTEGER PRIMARY KEY, platform TEXT, url TEXT, scope TEXT, topic TEXT, excerpt TEXT, signal TEXT, observed TEXT, fingerprint TEXT UNIQUE);
        CREATE TABLE IF NOT EXISTS drafts(id INTEGER PRIMARY KEY, evidence_id INTEGER REFERENCES evidence(id), kind TEXT, body TEXT, reason TEXT, game TEXT, fingerprint TEXT UNIQUE, status TEXT DEFAULT 'pending', created TEXT, updated TEXT, receipt TEXT);
        CREATE TABLE IF NOT EXISTS audit(id INTEGER PRIMARY KEY, ts TEXT, action TEXT, detail TEXT);
        CREATE TABLE IF NOT EXISTS state(key TEXT PRIMARY KEY,value TEXT);
        ''')
    def close(self): self.db.close()
    def audit(self,action,detail): self.db.execute('INSERT INTO audit(ts,action,detail) VALUES(?,?,?)',(now(),action,json.dumps(detail,ensure_ascii=False)))
    def stop(self, reason):
        with self.db:
            self.db.execute("INSERT OR REPLACE INTO state VALUES('hold',?)",(reason,)); self.audit('hold',{'reason':reason})
    def resume(self):
        with self.db:
            self.db.execute("DELETE FROM state WHERE key='hold'"); self.audit('resume',{})
    def active(self):
        r=self.db.execute("SELECT value FROM state WHERE key='hold'").fetchone()
        if r: raise PolicyError('运营已暂停: '+r['value'])
    def ingest(self, obj):
        self.active()
        platform=required(obj,'platform'); p=self.cfg['platforms'].get(platform)
        if not p: raise PolicyError('未知平台')
        url=required(obj,'url'); u=urlsplit(url)
        if u.scheme!='https' or u.username or u.password or u.port not in (None,443) or not any(u.hostname==h or (u.hostname or '').endswith('.'+h) for h in p['hosts']): raise PolicyError('非允许的 HTTPS 来源')
        if u.query or u.fragment: raise PolicyError('请先移除查询参数和 fragment，避免保存令牌或个人信息')
        scope=required(obj,'scope')
        if scope not in ('public','own','authorized_group'): raise PolicyError('未知或未授权的社区范围')
        if platform=='feishu' and scope!='authorized_group': raise PolicyError('飞书只允许明确授权群')
        if scope=='authorized_group' and (not checked(obj,'group_permission') or not checked(obj,'redacted')): raise PolicyError('群授权和脱敏均须人工确认')
        if not checked(obj,'browser_observed') or not checked(obj,'redacted'): raise PolicyError('需要浏览器可见证据及脱敏确认')
        topic=required(obj,'topic'); excerpt=required(obj,'excerpt'); signal=required(obj,'signal')
        if signal not in ('feedback','question','showcase','invitation','trend','other'): raise PolicyError('无效信号')
        if len(topic)>200 or len(excerpt)>600: raise PolicyError('仅保存短摘要，不保存整段聊天或个人资料')
        if re.search(r'[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}|(?<!\d)1[3-9]\d{9}(?!\d)',topic+' '+excerpt): raise PolicyError('摘要疑似包含个人联系方式')
        fp=digest(platform+' '+url+' '+topic+' '+excerpt)
        with self.db:
            self.db.execute('INSERT OR IGNORE INTO evidence(platform,url,scope,topic,excerpt,signal,observed,fingerprint) VALUES(?,?,?,?,?,?,?,?)',(platform,url,scope,topic,excerpt,signal,now(),fp))
            eid=self.db.execute('SELECT id FROM evidence WHERE fingerprint=?',(fp,)).fetchone()['id']; self.audit('ingest',{'id':eid})
        return eid
    def evidence(self,id):
        r=self.db.execute('SELECT * FROM evidence WHERE id=?',(id,)).fetchone()
        if not r: raise PolicyError('证据不存在')
        return r
    def draft(self,obj):
        self.active(); e=self.evidence(obj['evidence_id']); kind=required(obj,'kind'); body=required(obj,'body'); reason=required(obj,'reason'); game=obj.get('game','')
        if kind not in ('discussion','promotion','own_post'): raise PolicyError('未知类型')
        if len(body)>3000: raise PolicyError('正文过长')
        if not checked(obj,'grounded') or not checked(obj,'rules_checked'): raise PolicyError('需要确认内容真实、社区规则已检查')
        if game and game not in self.cfg['games']: raise PolicyError('未登记的游戏')
        if kind=='own_post' and e['scope']!='own': raise PolicyError('自有帖只允许自有频道')
        if kind=='promotion':
            if not game or not checked(obj,'disclosed') or not checked(obj,'promotion_allowed'): raise PolicyError('推广须登记游戏、披露关系、确认允许推广')
            if e['scope']!='own' and (e['signal']!='invitation' or not checked(obj,'explicit_invitation')): raise PolicyError('他人社区仅接受明确征集/邀请中的相关推广')
            if not any(x in body for x in self.cfg['identity_markers']): raise PolicyError('推广正文必须明确开发者身份')
        if kind=='discussion':
            if game or any(alias.casefold() in body.casefold() for g in self.cfg['games'].values() for alias in g['aliases']): raise PolicyError('普通讨论不夹带自家游戏宣传，请单独按推广审核')
        if re.search(r'https?://|www\.|二维码|加我微信',body,re.I) and not (e['scope']=='own' and checked(obj,'link_allowed')): raise PolicyError('禁止在非自有渠道附带导流链接或联系方式')
        fp=digest(body)
        with self.db:
            if self.db.execute('SELECT 1 FROM drafts WHERE fingerprint=?',(fp,)).fetchone(): raise PolicyError('重复草稿：不得跨帖复用同一内容')
            if self.db.execute("SELECT 1 FROM drafts d JOIN evidence v ON d.evidence_id=v.id WHERE v.platform=? AND v.url=? AND d.status NOT IN ('rejected','cancelled')",(e['platform'],e['url'])).fetchone(): raise PolicyError('同一证据已有有效草稿')
            c=self.db.execute('INSERT INTO drafts(evidence_id,kind,body,reason,game,fingerprint,created,updated) VALUES(?,?,?,?,?,?,?,?)',(e['id'],kind,body,reason,game,fp,now(),now())); did=c.lastrowid; self.audit('draft',{'id':did})
        return did
    def get(self,id):
        r=self.db.execute('SELECT d.*,e.platform,e.url,e.topic,e.scope,e.excerpt FROM drafts d JOIN evidence e ON e.id=d.evidence_id WHERE d.id=?',(id,)).fetchone()
        if not r: raise PolicyError('草稿不存在')
        return dict(r)
    def transition(self,id,action,receipt=None):
        if action!='reject': self.active()
        d=self.get(id)
        states={'approve':('pending','approved'),'reject':('pending','rejected'),'cancel':('approved','cancelled'),'record_sent':('approved','sent')}
        before,after=states[action]
        if d['status']!=before: raise PolicyError('非法状态转换')
        if action=='record_sent' and not (isinstance(receipt,str) and receipt.strip()): raise PolicyError('需人工确认发送结果，填写回执摘要')
        with self.db:
            c=self.db.execute('UPDATE drafts SET status=?,updated=?,receipt=? WHERE id=? AND status=?',(after,now(),receipt,id,before))
            if c.rowcount!=1: raise PolicyError('状态冲突')
            self.audit(action,{'id':id})
        return self.get(id)
    def plan(self):
        self.active()
        result=[]
        for e in self.db.execute("SELECT * FROM evidence ORDER BY id DESC"):
            if self.db.execute("SELECT 1 FROM drafts d JOIN evidence v ON d.evidence_id=v.id WHERE v.platform=? AND v.url=? AND d.status NOT IN ('rejected','cancelled')",(e['platform'],e['url'])).fetchone(): continue
            signal=e['signal']
            if e['scope']=='own': action='review_own_post'; priority=2
            elif signal=='feedback': action='review_feedback'; priority=1
            elif signal=='question': action='review_discussion'; priority=2
            elif signal=='invitation': action='review_disclosed_promotion'; priority=3
            else: action='observe_only'; priority=4
            result.append(dict(evidence_id=e['id'],platform=e['platform'],url=e['url'],topic=e['topic'],signal=signal,action=action,priority=priority))
        return sorted(result,key=lambda x:(x['priority'],-x['evidence_id']))
    def report(self):
        return {'hold': [dict(r) for r in self.db.execute('SELECT value FROM state WHERE key="hold"')], 'evidence': [dict(r) for r in self.db.execute('SELECT platform,signal,COUNT(*) n FROM evidence GROUP BY platform,signal')], 'recent_signals':[dict(r) for r in self.db.execute('SELECT id,platform,topic,signal,excerpt,url FROM evidence ORDER BY id DESC LIMIT 20')], 'drafts':[dict(r) for r in self.db.execute('SELECT status,COUNT(*) n FROM drafts GROUP BY status')], 'pending':[dict(r) for r in self.db.execute("SELECT id,kind,body,reason,status FROM drafts WHERE status IN ('pending','approved') ORDER BY id") ]}
