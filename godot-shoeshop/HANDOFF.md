# 鞋铺 Godot 精品店线 交接（2026-12-10，从主聊天转来）

## 位置与部署
- 云机 m_agqyb7wek6juds2ylos4zue4zy 上的项目：/data/home/godot/shoeshop；本地镜像：本文件所在目录（两边 md5 一致，截至 12-08 18:08）。
- Godot 4.7.2：/data/home/godot/godot。
- 导出：`--headless --path . --import`，再 `--export-release Web build/index.html`；build 目录 `setsid nohup python3 -m http.server 8092`，`instabox-port publish 8092`。
- 线上：https://8092-agqyb7wek6juds2ylos4zue4zy.instabox.tech/
- 云机只用 HTTPS API：POST https://api.instabox.sh/v1/machines/m_agqyb7wek6juds2ylos4zue4zy/wake，再 POST .../exec，body {"cmd": "..."}（jq -n --rawfile 组装）。key 由平台注入（vault「Instabox API Key（最新）」），不打印。单条 exec ~110 秒、命令体 <64KB（上传切 60KB 块），长任务 setsid nohup。
- 不要动 /data/home/game/site（原版只读）、8080/8090/8091 端口。发布到 GitHub/itch 需用户批准。

## 测试（串行，12-08 全过）
smoke、big_shot、guide_shot、fx_shot、polish_shot、polish_full_shot、polish_sim、loop_sim、loop_shot、boutique_sim、boutique_shot、dbltap、audio_check(157)、layout_check(58)、layout_shot。只跑和改动相关的测试，不每次全量截图。
备份：*.bak_loop、*.bak_boutique、*.bak_tune、*.bak_dblbg、*.bak_audio、*.bak_iso、*.bak_ios（12-10 iOS 声音修复前）。

## 最近完成（12-08）
1. 等距家具 8 种×2 档（/workspace/work/boutique-furniture/，spec.json：格 128×64，房间 8×8，四角 后(651,606) 左(139,862) 右(1163,862) 前(651,1118)；_m 镜像版用于靠墙）。
2. 沙发/镜子光源 relight 修好（sofa2 右侧略暗未处理）。
3. 音效 15 个 + BGM 2 首轮播，audio.gd 14 路池；设置在「我的工坊」底部「声音」行；存档 audio={sfx,music}。
4. 精品店改等距房间 assets/iso/room.webp + 16 件家具；「布置」摆放模式（吸附、绿/红格、靠墙自动换 _m、拱门 j=3–5 不可放、转向、保存/放弃/复原）；「放大」1.8× 可拖动；存档 layout={件id:{i,j,flip}}；规则在 bq_layout.gd。logic.gd 与经济未动。

## 已知问题
- 未真机测：音频后台恢复、触屏拖动（iPhone 已确认能出声，12-11）。
- 未放大时格子约 42px，无双指缩放；地毯可叠家具；吊灯点击区可能误选；鞋架缩略图已移除；2×1 家具斜放深度可能错位；锚点估算。
- 擦鞋：旧档擦一半会重置、390×844 留白多、灰尘层偏淡。连击条压第一行礼盒；边缘礼盒 30 分钟后基本不开。第 3 章家具与背景架子重叠。平板/横屏棋盘比顶栏窄；粒子盖弹窗约 0.5 秒。

## 用户偏好
- 手机竖屏；正文 ≥22px（主要 ≥28px，引导 ≥30px）；可点 ≥88px；棋盘格固定 100px 贴边。
- 解压玩法优先；经济要循环但不能刷钱。单点只选中，双击开详情。
- 精品店：清新等距 3D 小房间风格，家具统一等距，可自由摆放。
- 代码工作方式（12-08 约定）：写代码交给用户自己的 Codex 中转（加载 codex-relay-coding 技能），Hark 只拆任务、审核、部署；小改动直接做；少开并行子任务；省用量。
- 不得再用 Claude 桥 claude2（账号已封）。

## 待用户反馈
真机试听与拖动手感；星级角标是否只选中时显示；礼盒下数（中间 1、边角 2）；顶栏喇叭按钮；「寄售物品」供给；itch.io 是否提交（Game Off 12-02 已过）。

## 12-10 iOS 没声音修复
- 用户 iPhone 上听不到声音。audio.gd：在真实触摸事件里设 navigator.audioSession.type="playback"（iOS 17+），并循环播无声 <audio>，让静音键不再静掉网页音频；网页上不再用焦点事件静音（只认 visibilitychange）。audio_check 通过，已导出到 8092。仍没声 → 用户测试页 sound.html 三种方式都有声，判断是 Godot 的 AudioContext 没在手势里恢复：export_presets.cfg 加 html/head_include 脚本（包装 AudioContext、去掉 sampleRate、触摸时 resume），备份 *.bak_ios。
- 12-11 真因：Godot 4.7 网页默认「Sample」播放模式下 ogg 根本没起播（无头 Chromium 测得 AudioBufferSource.start 次数 0，Godot 侧 bgm.playing=true）。改 project.godot `audio/general/default_playback_type.web=0`（Stream，走 AudioWorklet），实测有输出电平。调试：链接加 `?audiodebug` 显示 ctx 状态/电平/Godot 音频状态；`?audiodebug&selftest` 12 秒后自动点一下（无头测试用）。
- 12-11 09:34 用户 iPhone 真机确认有声音了。

## 12-11 精品店界面改版（进行中，工头流程）
- 用户批准：房间铺满屏、卡片默认收起点家具才弹、UI 精简（顶栏只留×/星/金币，底部只剩回工坊+布置，重置进度挪到设置）、只显示下一件虚影、两盏吊灯换落地灯（新图 boutique-furniture/lamp/）。经济（寄售品）之后单独做。
- 工头：agy Claude Opus 派活给 Codex/Neon，Kilo Sonnet 终审。简报 work/boutique-ui/BRIEF.md，进度 PROGRESS.md，脚本 run_foreman.sh（17 分钟一段），工具 tools/remote.sh push.sh pull.sh。
- 12-11 10:22 改版完成并部署 8092（RESULT: work/boutique-ui/RESULT.md）。测试全过。遗留：默认缩放=地板宽贴屏宽，高屏上下有大片空白，可再放大。
- 12-11 10:4x 默认缩放再放大 1.3（main.gd BQ_ZOOM_IN），测试按「拖动可达」调整，已部署 8092。
