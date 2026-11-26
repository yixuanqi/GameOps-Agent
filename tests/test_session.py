import json
from pathlib import Path
import pytest
from gameops.browser import BrowserSession
from gameops.core import PolicyError

CFG=json.loads((Path(__file__).resolve().parents[1]/'config/studio.json').read_text(encoding='utf8'))
TAP='https://www.taptap.cn/forum/g28'
XHS='https://www.xiaohongshu.com/explore'


def test_reuses_one_context_and_extracts_candidates():
    with BrowserSession('taptap', CFG, fixture_mode=True) as s:
        context=s.context
        r=s.read(TAP, fixture_html='''<h1>社区</h1><a href="/moment/123">弹反设计</a>
          <a href="/moment/123">重复</a><a hidden href="/moment/456">不可见</a>
          <a href="/moment/789?token=x">含查询</a><a href="https://evil.example/moment/9">外部</a>
          <a href="/forum/g28">论坛</a><h2 hidden>隐藏标题</h2>''')
        assert r['candidates']==[{'url':'https://www.taptap.cn/moment/123','title':'弹反设计'}]
        assert r['headings']==['社区']
        assert s.read(TAP, fixture_html='<h1>另一个页面</h1>')['headings']==['另一个页面']
        assert s.context is context


def test_block_latches_until_new_session():
    with BrowserSession('taptap', CFG, fixture_mode=True) as s:
        assert s.read(TAP, fixture_html='<h1>安全验证</h1>')['status']=='blocked'
        assert s.read(TAP, fixture_html='<h1>普通帖子</h1>')['status']=='blocked'


def test_fixture_mode_cannot_visit_network():
    with BrowserSession('taptap', CFG, fixture_mode=True) as s:
        with pytest.raises(PolicyError): s.read(TAP)


def test_production_cannot_inject_fixture():
    with BrowserSession('taptap', CFG) as s:
        with pytest.raises(PolicyError): s.read(TAP, fixture_html='<h1>假帖子</h1>')


def test_platform_scope_and_redaction():
    with BrowserSession('xiaohongshu', CFG, fixture_mode=True) as s:
        r=s.read(XHS, fixture_html='<h1>开发经验</h1><a href="/explore/abcd1234">test@example.com</a><a href="https://www.taptap.cn/moment/123">跨平台</a>')
        assert r['candidates']==[{'url':XHS+'/abcd1234','title':'[已脱敏]'}]
        with pytest.raises(PolicyError): s.read(TAP, fixture_html='<h1>跨平台</h1>')


def test_private_group_not_supported():
    with pytest.raises(PolicyError): BrowserSession('feishu', CFG)


def test_empty_visible_content_needs_review():
    with BrowserSession('taptap', CFG, fixture_mode=True) as s:
        assert s.read(TAP,fixture_html='<h1 hidden>不可见</h1>')['status']=='needs_review'
