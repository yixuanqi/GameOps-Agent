"""Real Chromium, local fixture only; no production platform requests."""
import json, shutil, os
from pathlib import Path
import pytest
from gameops.core import Store
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[1]

def test_browser_to_review(tmp_path):
    st=Store(tmp_path/'db',json.loads((ROOT/'config/studio.json').read_text(encoding='utf8')))
    with sync_playwright() as p:
        executable=os.environ.get('CHROMIUM_PATH') or shutil.which('chromium') or shutil.which('google-chrome')
        browser=p.chromium.launch(headless=True,executable_path=executable,args=['--no-sandbox'] if os.environ.get('CI') else [])
        page=browser.new_page(); page.route('**/*',lambda route: route.abort())
        page.set_content((ROOT/'fixtures/mock-community.html').read_text(encoding='utf-8')); topic=page.locator('h2').inner_text(); excerpt=page.locator('article p').inner_text()
        # Synthetic URL maps local fixture to an example platform identity; no network traffic.
        eid=st.ingest(dict(platform='taptap',url='https://www.taptap.cn/moment/mock',scope='public',topic=topic,excerpt=excerpt,signal='question',browser_observed=True,redacted=True))
        d=st.draft(dict(evidence_id=eid,kind='discussion',body='声音提示可以辅助动画节奏。',reason='回应原问题',grounded=True,rules_checked=True))
        assert page.get_by_role('textbox').input_value()==''
        st.transition(d,'approve') # simulated human decision in test only
        # The fixture test emulates the human's manual fill/send. Production workflow never sends.
        page.get_by_role('textbox').fill(st.get(d)['body']); page.get_by_role('button').click()
        receipt=page.locator('output').inner_text(); assert receipt.startswith('模拟已发送：')
        st.transition(d,'record_sent',receipt); assert st.get(d)['status']=='sent'
        browser.close()
    st.close()
