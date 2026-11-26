"""Public, read-only browser observation. No login, posting or anti-detection."""
import os, shutil, re
from urllib.parse import urlsplit
from .core import PolicyError


def allowed(url, hosts):
    try:
        u = urlsplit(url)
        return u.scheme == 'https' and not u.username and not u.password and u.port in (None,443) and any(u.hostname==h or (u.hostname or '').endswith('.'+h) for h in hosts)
    except ValueError:
        return False


def observe(platform, url, config, *, fixture_html=None, timeout=15000):
    if platform not in ('taptap','xiaohongshu'):
        raise PolicyError('自动浏览仅支持公开 TapTap / 小红书；授权群使用人工脱敏摘要')
    hosts = config['platforms'][platform]['hosts']
    if not allowed(url, hosts) or urlsplit(url).query or urlsplit(url).fragment:
        raise PolicyError('只接受白名单公开 HTTPS URL，不包含查询参数或 fragment')
    from playwright.sync_api import sync_playwright, Error
    with sync_playwright() as p:
        path = os.environ.get('CHROMIUM_PATH') or shutil.which('chromium') or shutil.which('google-chrome')
        browser = p.chromium.launch(headless=True, executable_path=path)
        try:
            context = browser.new_context(accept_downloads=False, service_workers='block')
            page = context.new_page()
            def route(r):
                req = r.request
                if fixture_html is not None:
                    if req.is_navigation_request() and req.url==url: r.fulfill(status=200,content_type='text/html; charset=utf-8',body=fixture_html)
                    else: r.abort()
                elif req.method not in ('GET','HEAD') or not allowed(req.url,hosts): r.abort()
                else: r.continue_()
            context.route('**/*', route)
            try:
                if fixture_html is not None:
                    page.set_content(fixture_html,wait_until='domcontentloaded',timeout=timeout)
                else:
                    resp=page.goto(url,wait_until='domcontentloaded',timeout=timeout)
                    if not resp or not allowed(page.url,hosts): return {'status':'unavailable','reason':'无法验证来源或导航失败'}
                    if resp.status>=400: return {'status':'blocked' if resp.status in (401,403,429) else 'unavailable','http_status':resp.status}
                body=page.locator('body').inner_text(timeout=timeout)
                title=page.title()
                if re.search(r'验证码|安全验证|访问过于频繁|captcha|verify you are human|access denied|请先登录|登录后查看',title+'\n'+body[:5000],re.I):
                    return {'status':'blocked','reason':'发现登录/验证/访问限制；停止'}
                # Return small, visible candidate headings only; no full-page dump or credentials.
                headings=page.locator('h1,h2,h3').all_inner_texts()[:15]
                if not headings: return {'status':'needs_review','reason':'页面未呈现可读标题；不推测内容','title':title[:160]}
                clean=lambda s: re.sub(r'[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}|(?<!\d)1[3-9]\d{9}(?!\d)','[已脱敏]',' '.join(s.split()))[:160]
                return {'status':'observed','platform':platform,'url':url,'title':clean(title),'headings':[clean(s) for s in headings if s.strip()], 'fixture':fixture_html is not None,'note':'候选标题不是证据；人工打开原帖、确认规则及脱敏摘要后入库'}
            except Error as e:
                return {'status':'unavailable','reason':str(e).splitlines()[0][:250]}
        finally:
            browser.close()
