# TETRIS GB · iOS

按 Game Boy（1989）版俄罗斯方块的**运行逻辑逐帧复刻**的 iOS 原生游戏，外壳做成老式 **Brick Game 掌机**的样子。SwiftUI + Canvas 渲染，无第三方依赖，可直接用 Xcode 打开跑到真机。

掌机壳体默认是参考老掌机的**亮黄色塑料**，主菜单里可一键换成粉 / 蓝 / 灰 / 薄荷 / 橙共 6 种；控制按钮下方留出一块纯色区域，画着一个举着掌机的**线稿小孩 + BRICK GAME 像素字**，正好是手持时手掌和拇指的位置。

| 主菜单（亮黄） | 对局（亮黄） |
| --- | --- |
| <img src="docs/screenshots/01-menu.png" width="240"> | <img src="docs/screenshots/02-game.png" width="240"> |

| 暂停 | 结算 |
| --- | --- |
| <img src="docs/screenshots/03-pause.png" width="240"> | <img src="docs/screenshots/04-gameover.png" width="240"> |

| 通关（火箭升空） | 消除提示（右侧竖栏） |
| --- | --- |
| <img src="docs/screenshots/05-clear.png" width="240"> | <img src="docs/screenshots/08-toast.png" width="240"> |

### 6 种壳体颜色

| 粉色 | 蓝色 | 薄荷 |
| --- | --- | --- |
| <img src="docs/screenshots/06-menu-pink.png" width="180"> | <img src="docs/screenshots/09-game-blue.png" width="180"> | <img src="docs/screenshots/10-menu-mint.png" width="180"> |

| 灰色 | 橙色 | 粉色对局 |
| --- | --- | --- |
| <img src="docs/screenshots/11-menu-gray.png" width="180"> | <img src="docs/screenshots/12-game-orange.png" width="180"> | <img src="docs/screenshots/07-game-pink.png" width="180"> |

| 自定义 8 × 16 场地 |
| --- |
| <img src="docs/screenshots/13-game-8x16.png" width="180"> |

> 截图由 `./Scripts/screenshots.sh all && ./Scripts/screenshots.sh docs` 生成，与当前代码一致（A-TYPE 目标 300 行）。

### 掌机外观是怎么搭的

- **壳体**：`ConsoleColor` 枚举（`Theme/Theme.swift`）为 6 种颜色各提供一组色：`shell`（主色）、`shellDark`（顶部内凹弧线 + 底部厚度阴影）、`decal`（线稿色）、`buttonFace` / `buttonEdge`（按键面与描边）、`screenBezel`（屏幕深色边框）、`cardBackground` / `overlayBackground`（信息卡与弹窗）、`ink` 三阶文字色。
- **布局分三段**：屏幕区（棋盘 + 右侧信息栏，外包一圈深色 bezel）→ 控制区（方向键 + A/B）→ 底部线稿装饰（固定 110pt 高，避开 Home Indicator）。三段之外由壳体色铺满全屏，`ignoresSafeArea` 到边缘。
- **线稿装饰**：`Views/BrickGameDecal.swift` 用 SwiftUI `Canvas` 手绘，不依赖任何图片资源——圆脸小孩、刘海、笑眼、双手举起的掌机（屏幕里还有几颗像素方块、右侧按钮、底部十字键），下面用最简像素字体拼出 `BRICK GAME`。描边色跟随 `consoleColor.decal`。
- **主菜单也是掌机屏幕**：顶部一块深色"屏幕"里放 `BRICK GAME` / `TETRIS` 标题 + 一排彩色方块，下面才是 A-TYPE / B-TYPE、起始等级、场地尺寸、壳体颜色、START。
- **颜色持久化**：`gb.consoleColor` 写进 `UserDefaults`，下次启动保持。

### 界面布局

对局界面按"手持舒适"重新排过：

- **棋盘贴顶**，信息（NEXT / SCORE / BEST / LINES / LEVEL）全部收到**右侧竖栏**，不再占用顶部横条，整块游戏区因此上移约 50pt。
- **消除得分提示也走右侧竖栏**，夹在 NEXT 和 SCORE 之间的固定槽位（`SINGLE / DOUBLE / TRIPLE / TETRIS` + 加分），不再浮在棋盘上挡视线；槽位高度固定，提示出现/消失不会让信息栏跳动。
- **方向键是 4 个直径 55pt 的圆钮**，按菱形排布，横向总跨度 148pt（占屏宽 37%），左右中心距 93pt，钮间留 11pt 缝；圆钮比十字臂好收间距，也不会因为拉窄而变形。
- **右侧 A / B**（直径 65 / 58pt）放在右下，左右手拇指各自负责一半，两键之间留 8pt。
- **边距**：方向键靠左（内缩 3% 屏宽 ≈11pt，左手拇指更好够），A/B 内缩 7% 屏宽（≈26pt），两组之间留约 76pt，都不贴屏幕边。
- 控制区下方留出约 110pt 给线稿装饰 + 手掌和 Home Indicator，按钮不会顶在屏幕最底部。


---

## 一、掌机规则对照表

引擎以 **60Hz 固定步进**运行（CADisplayLink 驱动，按真实时间累加，掉帧会补帧，不会变慢），所有数值与掌机逐帧对齐：

| 项目        | 实现                                                   |
| --------- | ---------------------------------------------------- |
| 场地        | 默认 10 列 × 18 行（掌机原版）；主菜单可改成 6–14 列 × 12–24 行                |
| 重力表       | Lv0 = 53 帧/格 → Lv9 = 26 → Lv15 = 14 → Lv19 = 7 → Lv29 = 1，共 30 级 |
| 消行得分      | 单 40 / 双 100 / 三 300 / 四 1200，再 ×(等级 + 1)            |
| 升级        | 每消除 10 行升 1 级，上限 29                                  |
| 左右移动      | 按下立刻移动 1 格；按住 16 帧后开始连发，之后每 6 帧 1 格（DAS）             |
| 软降        | 轻点下键立即下移一格，按住每 2 帧下落 1 格，且不会慢于当前重力；**不加分**                   |
| 旋转        | A 键顺时针、B 键逆时针；**没有踢墙**，撞墙即旋转失败                       |
| 形态        | I / S / Z 只有两种形态，O 不旋转，T / J / L 四种                  |
| 出生位置      | 3 格宽方块落在第 3~~5 列，I 落 3~~6 列，O 落 4~5 列                |
| 锁定        | **没有锁定延迟**：落到地面当帧即锁定（掌机原样）                           |
| 暂存 / 硬降   | 都没有（掌机没有）                                            |
| 预览        | 单个 NEXT                                              |
| A-TYPE    | 起始等级 0–9，消满 **300 行**通关并播放火箭升空（掌机原版为 150 行）       |
| B-TYPE    | 起始等级 0–9 + 垃圾高度 0–5（每行随机一个缺口），消满 25 行通关              |
| GAME OVER | 新方块出生位置被占即结束                                         |
| 消行动画      | 26 帧闪烁后塌落                                            |

### 操作

控制区用 **UIKit 触摸事件**（`ControlPadView`）实现，没有用 SwiftUI 手势——SwiftUI 的 `DragGesture` 在父视图每帧刷新时可能被取消、丢掉 `onEnded`，会表现为软降卡在开启、连点被吞。

- **左侧方向键 = 4 个圆钮**（直径 55pt，菱形排布，钮间缝隙 11pt）：每个圆钮中心一个三角形指示方向。命中判定按**圆心最近**分配，圆钮之间的缝和中心孔都不是死区，手指滑过去会自动切方向，不必抬起。
- **右侧 A / B**：A 顺时针、B 逆时针，直径约 65 / 58pt；支持多指同时操作（按住方向的同时点旋转）。两圆命中区重叠处取**圆心更近**的那个，斜向误触不会打错键。
- **按键整体缩放**：`ControlPadView.scale` 一个系数控制所有按键大小（当前 0.70），改它就等于整体放大/缩小，位置不变。
- **上方向不做事**：掌机原版 D-pad 的上就是无功能的，这里保持一致——按下只有高亮和触感反馈，不影响对局（想改成旋转的话，`ControlPadView.emitDown` 里 `.up` 分支加一行 `onRotateCW?()` 即可）。
- **抬起或取消只释放对应触点，切后台释放所有按键**，不会出现"软降没松开、下一个方块也跟着猛掉"。
- **软降不跨方块**：方块落地即释放软降，新方块必须**重新按下**下方向键才会加速下落；在消行动画期间重新按下仍然有效。
- **按住左右跨方块保留**：换新方块、消行动画期间按住左右不会被丢弃，DAS 计时会接着走。
- **棋盘手势**：点按旋转、横滑移动、下滑软降。
- 控制区整体上移并避开了 Home Indicator，双手持机时拇指落点更自然。

### 设置

主菜单底部有四个开关，暂停面板里也能直接切音乐 / 音效：

| 开关 | 作用 |
| --- | --- |
| 音乐 | 《Korobeiniki》方波循环 |
| 音效 | 落地、消行、升级、结束、通关的提示音 |
| 落点 | 幽灵落点提示（默认关） |
| 彩色 / 绿色 | 现代配色 / 掌机单色皮肤（棋盘内部配色） |

**壳体颜色**（主菜单 `主机颜色` 一行 6 个色块）：

| 颜色 | 说明 |
| --- | --- |
| 黄色 | 默认，参考老式 Brick Game 的亮黄塑料壳 |
| 粉色 / 蓝色 / 灰色 / 薄荷 / 橙色 | 同款壳体，换主色；按钮、线稿、屏幕边框、文字色一起跟着变 |

壳体颜色只影响外观，不影响对局。改完立刻生效，并写进 `UserDefaults`（`gb.consoleColor`）。

**闯关**共 8 关，固定使用 10 × 18 场地。每关有独立的初始速度、底层布局和消行目标。过关后可以直接进入下一关，已解锁的关卡可从主菜单重玩。通关进度和各关最高分保存在本机，与 A/B 模式分开。

**场地尺寸**适用于 A/B 模式。主菜单可逐列、逐行选择，共 117 种组合，点击“标准”恢复 10 × 18。

| 项目 | 可选值 | 说明 |
| --- | --- | --- |
| 列数 | 6–14 | 默认 10（掌机原版）。列数越少越好清行，越多越吃横向操作 |
| 行数 | 12–24 | 默认 18。行数越少越容易顶到天花板 |

改完之后**下一局生效**，棋盘会按新比例重新排版（格子自动缩放填满可用区域），方块按包围盒居中出生，垃圾行、消行、结束判定都跟着新尺寸走。引擎内部对尺寸做了 6–14 列 / 12–24 行的夹取，避免极端值把盘面搞崩。

全部写进 `UserDefaults`，下次启动保持；旧版本单一的"音效"开关会自动迁移成音乐 + 音效两个开关。

### 与掌机的差异（有意为之）

- **随机序列**：掌机用的是内部随机表，无法逐字节复刻；这里用 16 位 LFSR + "不连续重复同一块"约束，手感接近。
- **额外开关**：落点提示（幽灵块，默认关闭）、音乐 / 音效开关、皮肤切换、**壳体颜色（6 色）**、**场地尺寸（6–14 列 × 12–24 行）**。前四个只影响表现，不影响判定；场地尺寸会真正改变玩法难度，默认值仍是掌机的 10 × 18。
- **长局目标**：A-TYPE 通关从掌机的 150 行拉到 **300 行**（B-TYPE 仍是 25 行短挑战），重力表也细分成 30 级、每级提速更平缓。想调回去只改 `GBRules.aTypeTarget` 一个常量即可，主菜单 / 进度条 / 结算面板都会自动跟着变。
- **软降不跨方块**：掌机是按住不放会一直加速；这里落地即释放，换块后要重新按下，避免"下一块莫名猛掉"。
- **触屏操作**：除屏幕 D-pad / A / B 外，还支持点按棋盘顺时针旋转、横滑移动、下滑软降。
- **音乐**：方波合成的《Korobeiniki》（俄罗斯民歌，公有领域），不是任天堂原音轨。

---

## 二、目录结构

```
TetrisGB/
├─ TetrisGB.xcodeproj          # 工程（含共享 scheme）
├─ TetrisGB/
│  ├─ App/
│  │  ├─ TetrisGBApp.swift     # 入口
│  │  └─ GameViewModel.swift   # 60Hz 时钟（弱代理）、差分渲染快照、输入分发、音效/触感、壳体颜色
│  ├─ Engine/
│  │  ├─ GBRules.swift         # 所有掌机常量（重力表、计分、DAS…）
│  │  ├─ Tetromino.swift       # 七种方块与旋转形态
│  │  └─ TetrisEngine.swift    # 纯逻辑核心，无 UI 依赖
│  ├─ Audio/Chiptune.swift     # 方波合成器（后台预热 PCM，离线渲染后循环）
│  ├─ Theme/Theme.swift        # ConsoleColor 6 色壳体 / 现代色板 / 掌机绿
│  ├─ Views/                   # 主菜单、棋盘、控件、覆盖层、BrickGameDecal 线稿
│  └─ Resources/Assets.xcassets
├─ Tests/EngineTests/main.swift # 引擎逻辑自检（不依赖 Xcode 工程）
├─ Scripts/
│  ├─ check-all.sh             # 一键自检：引擎 / 脚本语法 / Debug / 部署目标 / Release
│  ├─ run-engine-tests.sh      # 引擎断言
│  └─ screenshots.sh           # 模拟器批量截图 + 同步 docs（菜单 / 对局 / 状态面板）
└─ docs/screenshots/
```

渲染用 `Canvas`（180 格，开销可忽略），棋盘按 10:18 精确取正方形格。`GameViewModel` 每帧算快照但**只在内容真的变化时发布 `render`**——Lv0 每 53 帧才落一格，差分后省掉绝大多数无谓的视图树刷新与全量重绘。

---

## 三、跑起来

### 模拟器

```bash
open TetrisGB.xcodeproj      # 选 iPhone 模拟器 → ⌘R
```

或命令行：

```bash
xcodebuild -project TetrisGB.xcodeproj -scheme TetrisGB \
  -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath build build
```

### 真机（需要你自己的签名）

> 仓库里没有预置任何签名信息，`DEVELOPMENT_TEAM` 是空的。模拟器编译不需要签名，直接 ⌘R 即可；装到真机请按下面的步骤填上你自己的 Team。未登录账号时真机会报 `No Accounts`。

1. Xcode → Settings → Accounts，登录你的 Apple ID（免费账号即可）。
2. 打开 `TetrisGB.xcodeproj`，左侧选中 `TetrisGB` target → **Signing & Capabilities** → 勾选 *Automatically manage signing* → Team 选你的账号。
3. 把 **Bundle Identifier** 改成全局唯一值，例如 `com.yourname.tetrisgb`（默认 `com.workbuddy.tetrisgb` 可能被占用）。
4. iPhone 用数据线连电脑 → 手机上「信任此电脑」→ 设置 → 隐私与安全性 → 打开**开发者模式**并重启。
5. Xcode 顶部设备列表选择你的 iPhone → ⌘R。
6. 首次启动若提示"不受信任的开发者"：设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书。
7. 免费账号签名的 App **7 天过期**，到期重新 ⌘R 即可；付费开发者账号有效期 1 年。

部署信息：iOS 17.0+，仅 iPhone / 竖屏，无第三方依赖，无需网络权限。

### 编译报错排查

| 现象 | 原因 / 处理 |
| --- | --- |
| `SwiftUIMacros.StateMacro could not be found`、`swift-plugin-server produced malformed response`，并连带一串 `cannot find '$level' in scope` | Xcode 27 工具链偶发，一次会刷出十几个红错。Xcode 里 **Product → Clean Build Folder（⇧⌘K）** 后重编，或删 `~/Library/Developer/Xcode/DerivedData/TetrisGB-*`。`./Scripts/check-all.sh` 每次自动清，不会遇到。 |
| 终端里 `xcrun: error: unable to find utility "simctl"` / 找不到 iOS SDK | 本机 `xcode-select -p` 指向 `/Library/Developer/CommandLineTools`，里面没有 iOS SDK 和 SwiftUI 宏插件。临时：`export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`；永久（需管理员密码）：`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`。项目内脚本已自动 export，Xcode GUI 不受影响。 |
| `Signing for "TetrisGB" requires a development team` / `No Accounts` | 真机签名需要 Apple ID：Xcode → Settings → Accounts 登录后重编；命令行打真机包另需 `-allowProvisioningUpdates`。**模拟器编译不受影响**。 |
| `appintentsmetadataprocessor ... Metadata extraction skipped` | Xcode 27 对没有 AppIntents 依赖的工程打印的信息性日志，与代码无关，可忽略；`check-all.sh` 已把它排除在告警统计外。 |
| `'connect(_:to:format:)' / 'play()' was deprecated in iOS 27.0` | iOS 27 SDK 把这两个 AVAudio API 标记弃用，替代品 `connectNode(_:to:format:)` / `playAudio()` 只有 iOS 27+ 才有。`Audio/Chiptune.swift` 已用 `#available(iOS 27.0, *)` 分支封装，旧系统走老 API、新系统走新 API，两个版本都不再报弃用告警。**不要去改部署目标来消警告**。 |
| `'UIRequiresFullScreen' has been deprecated starting in iOS 26.0` | 该 Info.plist 键被系统弃用，且本工程本来就只支持 iPhone + 竖屏，已从 `INFOPLIST_KEY_*` 中移除。 |

`./Scripts/check-all.sh` 会把除上述系统日志外的**任何 warning 都当作失败**，目前 Debug / Release 都是 **0 错误、0 条代码告警**。

---

## 四、自检与调参

```bash
./Scripts/check-all.sh         # 一键全量：引擎断言 / 脚本语法 / Debug / 部署目标 / Release
./Scripts/run-engine-tests.sh  # 只跑引擎断言
```

`check-all.sh` 每次构建前会清 `DerivedData`——Xcode 27 的 SwiftUI 宏服务器偶发 `StateMacro could not be found`，不清的话连增量编译都会误报；另外会校验产物的 `MinimumOSVersion = 17.0`、把代码告警数当作失败条件，最后打印当前 `DEVELOPMENT_TEAM` 与钥匙串证书状态。它**不需要模拟器 runtime**。

覆盖：重力表数值、30 级时序、出生列、旋转形态数量、DAS 首帧与连发间隔、软降速度、单行/四行计分、消行后塌落、随机对局压力测试（盘面合法性 / 等级公式 / 正常结束）、B-TYPE 垃圾行、GAME OVER 与通关判定（含 A-TYPE 299/300 行边界）、**自定义场地（8×16 / 12×20 的盘面大小、居中出生、整行消除、垃圾行宽度、尺寸夹取）**。另覆盖 8 关开局与结算、117 种场地的出生和边界消行、轻点与长按软降。当前 **227 项断言**全部通过。

想改手感，只改 `Engine/GBRules.swift`：重力表、计分表、DAS 延迟/连发、软降间隔、通关行数、等级上限都在那里。

### 调试启动参数（仅 Debug 生效）

> ⚠️ `xcrun simctl launch <device> <bundle> <参数…>` 一旦**带启动参数**，模拟器不会把 App 推到前台，`simctl io screenshot` 截到的是 SpringBoard。所以截图/自检更推荐用下面的 **UserDefaults 预写**方式（launch 时不带参数）。

```bash
xcrun simctl launch booted com.workbuddy.tetrisgb --autostart --demo
```

| 参数                                 | 作用            |
| ---------------------------------- | ------------- |
| `--autostart`                      | 跳过菜单直接开局      |
| `--demo`                           | 铺一个中局盘面，方便看渲染 |
| `--pause` / `--gameover` / `--win` | 直接进入对应界面      |
| `--dmg` / `--modern`               | 切到掌机绿 / 现代彩色皮肤 |
| `--field 8x16`                     | 强制指定场地尺寸（列 x 行） |
| `--color yellow`                   | 强制指定壳体颜色（yellow/pink/blue/gray/mint/orange） |
| `--toast`                          | 常驻一条消除提示（`TETRIS +1,200`），检查右侧提示槽 |
| `--padtest`                        | 打印控制区几何与落点分区自检结果（`PADTEST` 日志） |

### 截图脚本（推荐）

```bash
./Scripts/screenshots.sh          # 全部 13 张：4 菜单 + 5 对局（含 8×16）+ 4 状态面板
./Scripts/screenshots.sh menu     # 只截菜单
./Scripts/screenshots.sh game     # 只截对局
./Scripts/screenshots.sh state    # 只截暂停 / 结算 / 通关 / 提示
./Scripts/screenshots.sh docs     # 把 screenshots/ 同步成 docs/screenshots/ 里 README 用的文件名
```

需要 iOS Simulator runtime 可用（`xcrun simctl list runtimes` 能看到运行时、且至少一个设备处于 `Booted`）；runtime 被清理后先在 Xcode → Settings → Components 重新下载。脚本启动前会做 preflight 检查，缺 App 产物 / 缺 runtime / 没设备都会**明确报错并以非 0 退出**，不会像以前那样"12 张全失败却打印完成"。任何一张截图失败同样累计到 `FAILURES` 并 `exit 1`。

`APP_PATH` 会自动定位最新的 Debug 产物（DerivedData 目录名带哈希，clean 后会变），也可用环境变量覆盖。正式截图前会先空跑一次启动（warmup），避免模拟器刚 boot 后第一张截到纯白 LaunchScreen。

每张图的流程：uninstall → install → 用 `PlistBuddy` 往 `Library/Preferences/com.workbuddy.tetrisgb.plist` 预写 `gb.screenshot.*` 键 → **不带参数** launch → 等 6s → 截图。对应的键：

| 键 | 作用 |
| --- | --- |
| `gb.screenshot.autostart` (bool) | 跳过菜单直接开局（延迟 1s 切换，先让菜单完成呈现） |
| `gb.screenshot.demo` (bool) | 铺中局盘面 |
| `gb.screenshot.pause` / `.gameover` / `.win` / `.toast` (bool) | 进入对应界面 |
| `gb.screenshot.color` (string) | 壳体颜色 |
| `gb.screenshot.field` (string) | 场地尺寸，如 `8x16` |

App 在 `init` 里读这些键（早于视图创建），`handleLaunchArguments` 里消费后立刻删除，不影响下一次正常启动。这些键**只在 DEBUG 生效**，Release 不读取、并会清掉 DEBUG 安装留下的残留。

### 工程健壮性

- **部署目标 17.0**：project 与 target 两级统一；`DEVELOPMENT_TEAM` 留空，真机部署时在 Signing & Capabilities 选一次自己的 Team 即可。
- **时钟不泄漏**：`CADisplayLink` 会强引用 target，用 `DisplayLinkProxy` 弱引用转发，打破 ViewModel ↔ 定时器循环。
- **首帧不卡音**：`Chiptune.prewarm()` 在启动时后台渲染音乐循环与音效 PCM，主路径保留同步回退，预热失败也不会静音。
- **60Hz ≠ 60 次刷新**：`render` 差分发布，只在盘面 / 状态真的变化时触发 SwiftUI 刷新。
- **入口幂等**：`RootView.onAppear` 重入只排一个自动开局任务；START 连点、切屏动画期间的重复点击都会被挡掉。

---

## 五、已知取舍

- **手感偏硬**：落地即锁、旋转不补偿，都是掌机原样。想要现代手感的话，在 `TetrisEngine.stepDown()` 里加锁延迟、在 `rotate(by:)` 里加踢墙表即可，但那就不是一比一了。
- 音乐是公版旋律的方波重编，不是原机音源采样。
- 掌机的"下一块"生成表是查表随机，这里用 LFSR 近似，长局分布会略有差异。
