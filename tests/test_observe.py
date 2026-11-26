import json
from pathlib import Path
import pytest
from gameops.browser import observe
from gameops.core import PolicyError
ROOT=Path(__file__).resolve().parents[1]
CFG=json.loads((ROOT/'config/studio.json').read_text(encoding='utf8'))
URL='https://www.taptap.cn/moment/mock'

def test_browser_read_only():
    r=observe('taptap',URL,CFG,fixture_html=(ROOT/'fixtures/mock-community.html').read_text(encoding='utf8'))
    assert r['status']=='observed' and r['fixture'] and '弹反反馈' in r['headings']

def test_browser_block():
    assert observe('taptap',URL,CFG,fixture_html='<title>安全验证</title><h1>验证码</h1>')['status']=='blocked'

@pytest.mark.parametrize('platform,url',[('feishu','https://www.feishu.cn/chat/1'),('taptap','https://evil.example/'),('taptap',URL+'?token=abc')])
def test_browser_reject(platform,url):
    with pytest.raises(PolicyError): observe(platform,url,CFG,fixture_html='<h1>模拟</h1>')
