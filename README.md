# GameOps Agent — V0.2.1.1 独立验证版

小轩游戏工作室：浏览器优先的运营工作流。当前是独立的 Python 工具，不依赖 TRAE、MCP 或任何大模型供应商。**不是已联通真实平台的自动运营机器人。**

## 目标

- TapTap：发现开发者讨论、玩家需求、明确允许的游戏展示机会。
- 小红书：原创内容策划、公开讨论、反馈收集。
- 飞书 TRAE 群：仅在明确授权的群内使用人工脱敏摘要，不收集成员档案或整段聊天记录。
- 记录游戏事实、帖子来源、回复理由、审批状态、人工发送结果；避免重复推广。

## 安装（Python 3.10+，Windows/Linux/macOS）

在项目根目录执行：

```sh
python -m venv .venv
# Windows PowerShell: .venv\Scripts\Activate.ps1
# Linux/macOS: source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m playwright install chromium
python -m pytest -q
```

也可通过 `CHROMIUM_PATH` 指向已安装的 Chromium。浏览器模块使用独立无登录上下文，不复制个人浏览器登录数据。

## 本地流程演示

以下使用模拟数据，不产生真实平台帖子。使用独立的 demo 数据库，勿混入真实运营记录。

```sh
python -m gameops --db runtime/demo.db ingest fixtures/observation.json
python -m gameops --db runtime/demo.db plan
python -m gameops --db runtime/demo.db draft fixtures/discussion.json
python -m gameops --db runtime/demo.db show 1
python -m gameops --db runtime/demo.db approve 1
python -m gameops --db runtime/demo.db report
```

审批必须从交互终端输入 CONFIRM。演示只运行一次或使用新的数据库。`record_sent ID --receipt "..."` 仅在用户实际确认真实发送后使用（模拟库可记录模拟结果）。审批不等于发送；当前没有生产自动发送器。TTY 确认只是一层交互保护，不是对拥有操作系统权限的程序的安全隔离。

## 公开浏览器入口

```sh
python -m gameops browse taptap https://www.taptap.cn/
python -m gameops browse xiaohongshu https://www.xiaohongshu.com/
```

真实浏览器仅执行只读 GET/HEAD、限定域名、提取有限可见标题；不尝试绕过登录、验证码、限流。跨域资源被拦截，可能使页面渲染不全；发现验证或 HTTP 401/403/429 时暂停。普通导航失败返回 unavailable，不自动重试。公开标题只是候选，不是完成取证。将人工核对后的短摘要按照 `fixtures/observation.json` 格式入库。`plan` 输出按反馈、讨论、明确邀请、仅观察排序的候选任务，Agent 或人工按原帖撰写差异化草稿。

`hold 原因` 暂停；`resume` 需要交互确认；`reject ID` 拒绝；`cancel ID` 取消已审批草稿。数据位于本机 SQLite `runtime/gameops.sqlite3`。不要提交 runtime、凭证、私人聊天数据。

## 当前边界

- 真实站点浏览在本次容器中被管理员网络策略阻止；未验证实际 DOM、登录、群聊或发帖。
- 浏览器模拟测试使用 Chromium 加载本地 HTML；不访问生产平台。
- 尚未集成大模型、自动发帖、媒体采集、登录会话、调度或 GUI；草稿由外部 Agent 或人工提供。
- 运营规则、群授权、真实性标志均是人工确认输入，不表示程序已经独立验证。去重是精确正文及同一规范 URL，不是语义相似度；URL 别名仍需人工核对。
- 不以逐字输入、随机行为、指纹伪装等方式绕过平台反自动化机制；不刷评论、不冒充玩家、不未经允许推销。发布由用户确认，合规能力需逐平台验证。

参见 `docs/ACCEPTANCE.md`：实测记录、下一阶段验收门槛。

## V0.2.1 更新

浏览器支持独立会话与公开候选链接发现；现有 browse 命令兼容。详见 `docs/V0.2.1.md`。

## V0.2.1.1 Windows Runtime

首次克隆仓库后双击 `install.cmd`；双击 `doctor.cmd`，选择 Y 执行公开平台只读探测，N 仅本地检查。将 `runtime/doctor.json` 单独发给开发者（先检查报告）。`test.cmd` 回归测试，`update.cmd` 仅安全快进更新。无需 TRAE。详见 [Runtime 使用说明](docs/V0.2.1.1.md)。真实平台仍待在允许访问的环境验收。
