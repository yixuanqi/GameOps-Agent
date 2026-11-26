import json, pytest
from pathlib import Path
from gameops.core import Store,PolicyError
ROOT=Path(__file__).resolve().parents[1]
@pytest.fixture
def s(tmp_path):
    st=Store(tmp_path/'db',json.loads((ROOT/'config/studio.json').read_text(encoding='utf8'))); yield st; st.close()
def obs(**kw):
    return dict(platform='taptap',url='https://www.taptap.cn/moment/1',scope='public',topic='弹反反馈',excerpt='玩家询问声音提示设计。',signal='question',browser_observed=True,redacted=True,**{}) | kw
def draft(id=1,**kw):
    return dict(evidence_id=id,kind='discussion',body='声音提示可以辅助动画节奏。',reason='回应原问题',grounded=True,rules_checked=True) | kw

def test_lifecycle(s):
    i=s.ingest(obs()); d=s.draft(draft(i)); assert s.get(d)['status']=='pending'
    with pytest.raises(PolicyError): s.transition(d,'record_sent','x')
    s.transition(d,'approve'); s.transition(d,'record_sent','手动确认已显示'); assert s.get(d)['status']=='sent'
    with pytest.raises(PolicyError): s.transition(d,'record_sent','x')

def test_evidence_dedup(s): assert s.ingest(obs())==s.ingest(obs())
@pytest.mark.parametrize('kw',[{'url':'https://taptap.cn.evil.example/1'},{'url':'https://www.taptap.cn/moment/1?token=abc'},{'browser_observed':False},{'redacted':False},{'scope':'private'},{'excerpt':'联系 test@example.org'}])
def test_bad_observation(s,kw):
    with pytest.raises(PolicyError): s.ingest(obs(**kw))

def test_group(s):
    o=obs(platform='feishu',url='https://www.feishu.cn/chat/example',scope='authorized_group')
    with pytest.raises(PolicyError): s.ingest(o)
    assert s.ingest(o|{'group_permission':True})==1

def test_feishu_public_denied(s):
    with pytest.raises(PolicyError): s.ingest(obs(platform='feishu',url='https://www.feishu.cn/chat/example'))

@pytest.mark.parametrize('kw',[{'body':'试试灰钟残誓'},{'body':'https://example.com'},{'grounded':False},{'rules_checked':False},{'kind':'own_post'},{'kind':'promotion','game':'ashen-bell-vow','disclosed':True,'promotion_allowed':True,'explicit_invitation':True,'body':'我是开发者，推荐灰钟残誓'}])
def test_draft_restrictions(s,kw):
    i=s.ingest(obs());
    with pytest.raises(PolicyError): s.draft(draft(i,**kw))

def test_invited_promo(s):
    i=s.ingest(obs(signal='invitation')); d=s.draft(draft(i,kind='promotion',game='ashen-bell-vow',disclosed=True,promotion_allowed=True,explicit_invitation=True,body='我是开发者，我们的灰钟残誓包含弹反设计。')); assert s.get(d)['kind']=='promotion'

def test_promo_disclosure(s):
    i=s.ingest(obs(signal='invitation'))
    with pytest.raises(PolicyError): s.draft(draft(i,kind='promotion',game='ashen-bell-vow',disclosed=True,promotion_allowed=True,explicit_invitation=True,body='灰钟残誓真不错'))

def test_duplicate(s):
    i=s.ingest(obs()); s.draft(draft(i)); j=s.ingest(obs(url='https://www.taptap.cn/moment/2'))
    with pytest.raises(PolicyError): s.draft(draft(j))
    with pytest.raises(PolicyError): s.draft(draft(i,body='其他文字'))

def test_hold(s):
    i=s.ingest(obs()); d=s.draft(draft(i)); s.stop('出现验证码')
    with pytest.raises(PolicyError): s.transition(d,'approve')
    with pytest.raises(PolicyError): s.ingest(obs())
    s.resume(); assert s.transition(d,'approve')['status']=='approved'

def test_reject_cancel(s):
    i=s.ingest(obs()); d=s.draft(draft(i)); s.transition(d,'reject'); d=s.draft(draft(i,body='新的针对性回复')); s.transition(d,'approve'); s.transition(d,'cancel'); assert s.get(d)['status']=='cancelled'

def test_report(s):
    i=s.ingest(obs()); s.draft(draft(i)); assert s.report()['recent_signals'][0]['topic']=='弹反反馈'; assert s.report()['pending'][0]['status']=='pending'

def test_updated_observation_same_post_no_second_reply(s):
    a=s.ingest(obs()); s.draft(draft(a)); b=s.ingest(obs(excerpt='原帖内容补充。'))
    with pytest.raises(PolicyError): s.draft(draft(b,body='另一条评论'))
    assert not s.plan()

def test_plan_prioritizes_feedback_and_never_auto_posts(s):
    a=s.ingest(obs(signal='invitation')); b=s.ingest(obs(url='https://www.taptap.cn/moment/2',signal='feedback')); c=s.ingest(obs(url='https://www.taptap.cn/moment/3',signal='trend'))
    p=s.plan(); assert [x['evidence_id'] for x in p]==[b,a,c]
    assert p[1]['action']=='review_disclosed_promotion' and p[2]['action']=='observe_only'
    assert s.report()['drafts']==[]
