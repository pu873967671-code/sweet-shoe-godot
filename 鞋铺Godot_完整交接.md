# 甜甜小鞋铺 · Godot 版 — 完整交接文档

更新：2026-12-14（交接给 GPT）。本文是总入口；系统细节、数值和每个功能的实现说明在同包的 `godot-shoeshop/README.md`（约 300 行，按功能分节），改版记录在 `work/boutique-ui/`。

---

## 0. 一句话现状
竖屏手机网页小游戏（Godot 4.7.2 Web 导出）：**工坊合成**（主玩法）+ **擦鞋抛光**（解压小玩法）+ **精品店**（等距 3D 小房间，用星星翻新 16 件家具、可自由摆放）。最新版本在线可玩，测试全过。代码已推送到 GitHub 公开仓库 https://github.com/pu873967671-code/sweet-shoe-godot （2026-12-14，用户批准公开）；**itch 未发布**（需用户批准）。云机仍是部署/测试的主副本，改完云机后要同步回仓库。

- 在线试玩（最新）：https://8092-agqyb7wek6juds2ylos4zue4zy.instabox.tech/
- 声音调试：链接加 `?audiodebug`；无头自测加 `?audiodebug&selftest`
- 原版（JS 网页版，只读参考，不要改）：云机 `/data/home/game/site`，端口 8080

---

## 1. 代码在哪
| 位置 | 说明 |
|---|---|
| 云机 Instabox `m_agqyb7wek6juds2ylos4zue4zy`：`/data/home/godot/shoeshop` | **主副本**（导出、测试都在这里跑） |
| GitHub `pu873967671-code/sweet-shoe-godot`（本包同内容） | 仓库根目录 = 本交接包：`godot-shoeshop/` 是 Godot 工程（在 Godot 里打开这个目录） |
| 本包 `godot-shoeshop/` | 与云机逐文件一致（12-14 校验 md5 相同），已去掉 `*.bak_*` 备份和 `_screenshots/` |
| Godot 可执行文件 | 云机 `/data/home/godot/godot`（4.7.2） |
| 等距家具源图 | `boutique-furniture/spec.json`（格 128×64，房间 8×8；四角 后(651,606) 左(139,862) 右(1163,862) 前(651,1118)；`_m` = 镜像版用于靠墙） |

### 主要文件
- `main.tscn` / `main.gd`（~174KB）：全部界面，即时绘制（`_draw`）+ 自建点击表 `hits`、弹窗、动画、存档读写。精品店在「等距房间」一节（`_bq_layout`、`_bq_draw_room`、`bq_*` 变量）。
- `logic.gd`：合成核心规则与数值（逐函数移植自原版 js：merge-core/orders/rewards/storage/bubbles、boutique、guided、save）。末尾「擦鞋抛光」一节。
- `bq_layout.gd`：精品店摆放规则（纯数据，main 与测试共用）。
- `polish.gd`：擦鞋全屏覆盖层（遮罩擦除、着色器光泽）。
- `audio.gd`：14 路音效池 + 2 首 BGM 轮播；iOS 处理。
- `font.ttf`：Noto Sans SC 子集。**新增中文字必须重建子集**，否则缺字。
- `assets/`：iso/（房间 room.webp + 家具，含落地灯 f_lamp1/2）、polish/、mentor_big/、items/、audio/ 等。
- `tests/*.gd`：见第 4 节。
- `export_presets.cfg`：Web 导出；含 `html/head_include` 的 AudioContext 包装脚本。
- `project.godot`：注意 `audio/general/default_playback_type.web=0`（Stream）。

---

## 2. 游戏内容（已完成）
细节全部在 README.md 对应小节，这里只列要点。
1. **工坊合成**（12-07 重做 UI）：720 宽基准竖屏；顶栏能量/星星/金币；顾客心愿大卡（左右滑切换）；大棋盘（格子约 100px 贴边，只按视口算）；底栏随状态切换（引导/求助/选中/工具栏）。**单击只选中，双击开详情卡**。
2. **合成特效**：吸附、闪光、粒子、6–7 级金色+震屏、开箱碎片、交付飞币。设置里可切「完整 / 柔和」（存档 `effects`）。
3. **新手引导**：米米大立绘 + 大对话框，5 步，自动避让目标格。
4. **擦鞋抛光**：每完成第 3/6/9… 份心愿送回一只脏鞋（每天≤6、同时≤1）；用 1 团毛线团（或 5 能量）开始；擦泥→抛光→「叮」→评分 1–3 星给金币/星星。随时可存进度退出。数值设计成净消耗、不能刷钱。
5. **精品店**：等距房间 + 16 件家具（8 种×2 档），星星翻新；家具有功能加成（心愿金币 +%、能量等）；「布置」模式：吸附、绿/红格、靠墙自动换镜像、拱门格不可放、转向、保存/放弃/复原。存档 `layout={id:{i,j,flip}, "v":2}`。鞋架陈列 = 离线营业（收银台存金币）。擦鞋台（刷子 ★4、鞋油 ★6）在工坊里。
6. **音效与音乐**：15 个音效 + 2 首 BGM；设置在「我的工坊」底部「声音」行。

---

## 3. 最近改动时间线
- 12-07：工坊 UI 全面放大重做；合成特效。
- 12-08：大棋盘；引导大立绘；擦鞋抛光；精品店等距房间 + 自由摆放；双击详情；音效音乐；经济第二轮调整（用户已批准）。
- 12-10/11：**iOS 没声音** → 真因是 Godot 4.7 Web 默认 Sample 播放模式不起播，改为 Stream 后 iPhone 实测有声（12-11 09:34 确认）。不要再排查这个。
- 12-11 上午：**精品店界面改版**（用户批准 1–4 条）：房间铺满屏、拖动平移；顶栏只剩 ×/星/金币；底部只剩「回工坊」「布置」两个圆按钮；重置进度挪进「我的工坊」设置；家具卡默认收起，点家具才滑出半屏卡（点外/下滑关闭）；地板上只显示**下一件**未翻新家具的半透明虚影 + ★N；两盏吊灯（id 6/14）换成落地灯「落地灯 / 华彩落地灯」（旧档这两件位置丢弃回默认）。详见 `work/boutique-ui/RESULT.md`、对比图 `contact.png`。
- 12-11 10:4x：默认镜头再放大 1.3 倍（`main.gd` 常量 `BQ_ZOOM_IN := 1.3`），去掉高屏上下空白；靠边家具需拖动可见，测试已改成「拖动可达」判定。对比图 `work/boutique-ui/zoom13.jpg`。已部署 8092。

---

## 4. 怎么跑、测、部署
### 访问云机
只能用 Instabox HTTPS API（不开 SSH 端口）：
```
POST https://api.instabox.sh/v1/machines/m_agqyb7wek6juds2ylos4zue4zy/wake
POST https://api.instabox.sh/v1/machines/m_agqyb7wek6juds2ylos4zue4zy/exec   body {"cmd":"..."}
```
- 需要用户的 Instabox API Key（Bearer）。**本包不含任何密钥**，向用户要。
- 单次 exec 约 110 秒超时、请求体 <64KB（上传要切 ~60KB 块）；长任务用 `setsid nohup`。
- 包里 `tools/remote.sh '<cmd>'`、`tools/push.sh <相对路径>`、`tools/pull.sh <远端> <本地>` 是封装（Hark 环境里密钥由代理注入；你那边需自己加 `Authorization: Bearer $KEY` 头）。
- 云机没有 PIL / ImageMagick / ffmpeg；截图拉回本地再处理。

### 导出部署
```
cd /data/home/godot/shoeshop
timeout 100 /data/home/godot/godot --headless --path . --import        # 新增资源后
timeout 100 /data/home/godot/godot --headless --path . --export-release Web build/index.html
# 8092 已在跑：build/ 目录下 setsid nohup python3 -m http.server 8092；instabox-port publish 8092
```
**不要动** `/data/home/game/site`、端口 8080/8090/8091（别的项目在用）。

### 测试（串行跑，只跑和改动相关的）
无头：`godot --headless --path . -s res://tests/<name>.gd`
截图类：`xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 780x1688 --fixed-fps 60 -s res://tests/<name>.gd -- /tmp/shots 780 1688`
- 通用：smoke（引导 + 4000 步随机 + 存档往返）
- 工坊：big_shot、guide_shot、fx_shot、dbltap、shot
- 擦鞋：polish_shot、polish_full_shot、polish_sim、loop_sim、loop_shot
- 精品店：boutique_sim、boutique_shot、layout_check、layout_shot
- 声音：audio_check
各测试输出 `xxx fails=N`，失败退出码 1。12-11 最后一轮：layout_check / layout_shot / boutique_shot / boutique_sim / smoke 全 0。

### 改中文文案后
重建字体子集（扫描所有 .gd 里的中文，Noto Sans SC 620 字重）：`pip install fonttools`，下载 NotoSansSC 可变字体（github notofonts/noto-cjk，Sans/Variable/TTF），运行 `python3 tools/mkfont.py <项目目录> <NotoSansSC.ttf>`，把输出的 `/tmp/font_new.ttf` 覆盖 `font.ttf`，再 `--import`。否则新字显示成方块。

---

## 5. 用户偏好（硬性）
- 手机竖屏为主。正文 ≥22px，主要文字 ≥28px，引导 ≥30px；可点元素 ≥88px。
- 单点只选中，双击开详情。
- 风格：清新、粉/薄荷/奶油/金；精品店是等距 3D 小房间，家具统一等距、可自由摆放。
- 玩法：解压优先；经济要有循环但不能变成刷钱。
- 改经济、改规则、发布到 itch、改仓库可见性：**先问用户**。仓库是公开的，绝不能提交任何密钥/令牌。
- 用户是游戏设计师，看图说话：每次改完给一张前后对比图。
- 省额度：小改直接做，不开一堆并行任务，只跑相关测试。

---

## 6. 已知问题 / 未验证
- 未真机测：后台切回后声音恢复、触屏拖动手感、落地灯光晕。
- 12-11 改版的 main.gd 由 Codex 写，只经测试与截图验证，未逐行审阅。
- 精品店：无双指缩放；地毯可叠家具；2×1 家具斜放深度可能错位；锚点是估算；sofa2 右侧略暗。
- 擦鞋：旧档擦一半会重置；390×844 留白多；灰尘层偏淡。
- 工坊：连击条压第一行礼盒；边缘礼盒 30 分钟后基本不开；第 3 章家具与背景架子重叠；平板/横屏棋盘比顶栏窄；粒子盖弹窗约 0.5 秒。
- 可清理：`sound.html`、`bgm_test.ogg`、音频调试叠层（可留）。

---

## 7. 等用户决定的问题
1. **寄售品经济（第 5 条，未批准）**：现在鞋架陈列（离线营业）只占心愿收入约 8%–22%，受「每天最多 6 只脏鞋」限制，不随游玩增长。提案：加随完成订单增长的「寄售品」货源 + 鞋架倒计时 + 金币飞行动画。
2. 星级角标是否只在选中时显示。
3. 礼盒下数（中间 1、边角 2）。
4. 顶栏要不要喇叭（声音）按钮。
5. 寄售物品的供给方式。
6. 是否提交 itch.io（Game Off 12-02 已过）。

---

## 8. 同步流程（新增）
1. 在云机 `/data/home/godot/shoeshop` 改代码 → 跑相关测试 → 导出部署 8092。
2. 把改过的文件拉回仓库的 `godot-shoeshop/` 对应位置（不要带 `*.bak_*`、`_screenshots/`、`build/`、`.godot/`，已写进 .gitignore）→ commit → push。
3. 交接文档有变化就同时改本文件。

## 9. 之前的协作方式（供参考，可按你的方式改）
- 写代码交给 Codex CLI（gpt-6.2-sol，reasoning high）；12-11 起试过「工头」模式：一个 Claude 拆任务派给 Codex / Gemini Neon，再由 Claude 做审美终审。用户觉得 Kilo（付费 Claude）花得偏多，所以小改动不走工头。
- 每次改动前给文件做备份 `*.bak_<名字>`（本包已去掉这些）。
- 简报、进度写在 `work/<任务>/BRIEF.md`、`PROGRESS.md`、`RESULT.md`，长任务分 17 分钟一段。
