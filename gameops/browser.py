"""Scoped, read-only browser sessions; no login, posting or anti-detection."""
import os, shutil, re
from urllib.parse import urlsplit, urljoin
from .core import PolicyError


POST_PATHS = {'taptap': r'/moment/[0-9]+/?', 'xiaohongshu': r'/explore/[A-Za-z0-9]+/?'}
BLOCK = re.compile(r'验证码|安全验证|访问过于频繁|captcha|verify you are human|access denied|请先登录|登录后查看', re.I)


def allowed(url, hosts):
    try:
        u = urlsplit(url)
        return u.scheme == 'https' and not u.username and not u.password and u.port in (None,443) and any(u.hostname==h or (u.hostname or '').endswith('.'+h) for h in hosts)
    except ValueError:
        return False


def public_url(url, hosts):
    return allowed(url, hosts) and not urlsplit(url).query and not urlsplit(url).fragment


def clean(text):
    return re.sub(r'[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}|(?<!\d)1[3-9]\d{9}(?!\d)', '[已脱敏]', ' '.join(text.split()))[:160]


class BrowserSession:
    def __init__(self, platform, config, *, fixture_mode=False, timeout=15000):
        if platform not in POST_PATHS:
            raise PolicyError('自动浏览仅支持公开 TapTap / 小红书；授权群使用人工脱敏摘要')
        self.platform = platform
        self.hosts = config['platforms'][platform]['hosts']
        self.fixture_mode = fixture_mode
        self.timeout = timeout
        self.blocked = False
        self.context = None

    def __enter__(self):
        from playwright.sync_api import sync_playwright
        self.playwright = sync_playwright().start()
        try:
            path = os.environ.get('CHROMIUM_PATH') or shutil.which('chromium') or shutil.which('google-chrome')
            self.browser = self.playwright.chromium.launch(headless=True, executable_path=path)
            self.context = self.browser.new_context(accept_downloads=False, service_workers='block')
            self.context.route('**/*', self._route)
            return self
        except BaseException:
            self.playwright.stop()
            raise

    def __exit__(self, *exc):
        try:
            self.browser.close()
        finally:
            self.context = None
            self.playwright.stop()

    def _route(self, route):
        req = route.request
        if (self.fixture_mode or self.blocked or req.method not in ('GET','HEAD')
                or not allowed(req.url,self.hosts)
                or (req.is_navigation_request() and not public_url(req.url,self.hosts))):
            route.abort()
        else:
            route.continue_()

    def _block(self, **details):
        self.blocked = True
        return {'status':'blocked', **details}

    def _candidates(self, page, base):
        seen = set()
        result = []
        for anchor in page.locator('a[href]:visible').all()[:100]:
            href = anchor.get_attribute('href') or ''
            url = urljoin(base, href)
            if not public_url(url, self.hosts) or not re.fullmatch(POST_PATHS[self.platform], urlsplit(url).path):
                continue
            url = url.rstrip('/')
            title = clean(anchor.inner_text())
            if title and url not in seen:
                result.append({'url':url,'title':title})
                seen.add(url)
            if len(result) == 15:
                break
        return result

    def read(self, url, *, fixture_html=None):
        if not public_url(url, self.hosts):
            raise PolicyError('只接受白名单公开 HTTPS URL，不包含查询参数或 fragment')
        if self.fixture_mode != (fixture_html is not None):
            raise PolicyError('模拟与真实浏览必须分离')
        if self.context is None:
            raise PolicyError('浏览器会话未打开')
        if self.blocked:
            return {'status':'blocked','reason':'会话已暂停；需人工检查'}
        from playwright.sync_api import Error
        page = self.context.new_page()
        page.set_default_timeout(self.timeout)
        try:
            if self.fixture_mode:
                page.set_content(fixture_html,wait_until='domcontentloaded',timeout=self.timeout)
                source = url
            else:
                resp = page.goto(url,wait_until='domcontentloaded',timeout=self.timeout)
                if not resp or not public_url(page.url,self.hosts):
                    return {'status':'unavailable','reason':'无法验证来源或导航失败'}
                if resp.status in (401,403,429):
                    return self._block(http_status=resp.status)
                if resp.status >= 400:
                    return {'status':'unavailable','http_status':resp.status}
                source = page.url
            title = page.title()
            body = page.locator('body').inner_text()
            if BLOCK.search(title+'\n'+body[:5000]):
                return self._block(reason='发现登录/验证/访问限制；停止')
            headings = [clean(s) for s in page.locator(':is(h1,h2,h3):visible').all_inner_texts()[:15] if s.strip()]
            candidates = self._candidates(page, source)
            if not headings and not candidates:
                return {'status':'needs_review','reason':'页面未呈现可读标题或候选链接；不推测内容','title':clean(title)}
            return {'status':'observed','platform':self.platform,'url':source,'title':clean(title),'headings':headings,'candidates':candidates,'fixture':self.fixture_mode,'note':'候选不是证据；人工核对原帖、规则及脱敏摘要后入库'}
        except Error as e:
            return {'status':'unavailable','reason':clean(str(e).splitlines()[0])}
        finally:
            page.close()


def observe(platform, url, config, *, fixture_html=None, timeout=15000):
    # Preserve the v0.1 public entrypoint.
    session = BrowserSession(platform,config,fixture_mode=fixture_html is not None,timeout=timeout)
    if not public_url(url,session.hosts):
        raise PolicyError('只接受白名单公开 HTTPS URL，不包含查询参数或 fragment')
    with session:
        return session.read(url,fixture_html=fixture_html)
