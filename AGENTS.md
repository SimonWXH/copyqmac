# AGENTS.md

下面这些是本仓库已经定下来的决定，不是建议。

## 项目概览

- CopyQmac 是 macOS 上的原生剪贴板管理器，Swift + SwiftUI，只用 Command Line Tools 构建，没有 Xcode 工程。
- 它自己维护剪贴板历史，并通过可选的同步文件夹与上游 CopyQ 互通；数据是私人的，同步是双向的。
- 公开仓库是 `SimonWXH/copyqmac`，GPL-3.0，个人非商业项目：不上 App Store，不做公证。
- 与上游关系：只与 `hluk/CopyQ` 的数据格式保持兼容，绝不对上游开 PR、issue、评论或补丁。

## 代码仓库布局

- `core/`：不依赖 AppKit 的核心层，含数据模型、历史存储、采集与同步逻辑。
- `core/CopyQSync/`：同步与数据格式相关的独立 Swift 包。
- `app/`：AppKit/SwiftUI 界面、菜单、状态栏、剪贴板桥接（`PasteboardBridge.swift` 是唯一接触 `NSPasteboard` 的地方）。
- `tests/`：手写的 Swift 测试可执行文件；少数布局套件真实布局 AppKit 视图，需要窗口服务。
- `tools/`：签名、图标生成、同步探测等脚本；`resources/`：图标与资源。
- 文档入口：`docs/build.md`（构建、启动、辅助功能、测试套件、CI 与发布）、`docs/architecture.md`（分层、数据模型、采集与回写、同步、权限、界面）、`docs/features.md`（功能与边界条件）、`docs/design.md`（设计系统：token 层、主题色与推导规则、侧边栏、pin 与滚动条让位、标签页图标、设置窗口、动效与可访问性）、`docs/README.md`（跨设备同步计划）、`README.md` / `README_CN.md`（公开介绍与安装）。
- 上面这几份文档都很长（architecture 约 110 KB、build 约 43 KB、features 约 32 KB、design 约 20 KB）：改哪个子系统就 `grep` 到对应小节，只读那一节及其指向的权威文件，不要整篇载入。
- 只在要构建、跑测试或改 CI / 发布流程时读 `docs/build.md`；只在做设计或界面判断时读 `docs/design.md`。
- 文档与实际代码冲突时以代码为准，并顺手把那一句改正 - 不要照着一句可能过期的描述去实现。
- `Makefile` 是命令入口，`docs/build.md` 是流程与理由的权威。

## 核心术语

- **条目（item）**：剪贴板历史里的一条记录，含若干载荷。
- **载荷（payload）/ flavor**：条目里的一种数据表示及其格式标签；原始字节一律保留，压缩只是一种存储编码。
- **标签页（tab）**：历史的一个分区，可以各自绑定同步文件夹。
- **同步文件夹**：与 CopyQ 互通的目录；配了非空文件夹的标签页永远双向。
- **回声抑制（echo suppression）**：把"自己写出去又被监听到"的变化识别出来，避免自我循环。
- **可恢复废纸篓**：用户可见删除的唯一去处，绝不直接抹掉。
- **辅助功能授权（Accessibility grant）**：自动粘贴回写所需的 TCC 权限，签名身份变化会影响它。

## 重要组件逻辑

- `core/` 不导入 AppKit、不碰 `NSPasteboard`：所有剪贴板读写都经过 `app/PasteboardBridge.swift`，这样绝大多数测试不依赖 GUI。
- 存储层（`ClipboardStore` 及其设置、标签页扩展）是唯一权威，界面与桥接层都只是它的读者。
- 同步层（`CopyQSync` 加 `CopyQSyncBridge`）负责与磁盘上的同步文件互通，写入前先做回声判定。
- 一个标签页配了非空同步文件夹就永远双向，没有按标签页的回写或监听开关，`Pause Sync` 是唯一的关闭方式。
- 没有可配置的扩展名到媒体类型映射表：由一张内置固定表决定条目数据，其余忽略且不给界面。
- 不覆盖已有的同步文件：新采集遇到时间戳冲突时以 1 毫秒步进推进文件名主干；显式的编辑与重新同步只重写该条目自己的文件。

## 端到端测试流程

- 门槛一：`make test` 必须全绿，新行为要有对应套件。布局套件需要窗口服务，在无头环境里跳过它们并说明跳了哪些。
- 门槛二：`make build` 成功并产出签名后的 bundle。
- 门槛三：安装到 `/Applications` 后，在一个标准 AppKit 应用里做一次真实的粘贴回写（终端模拟器如 Herdr、kitty 会拦截粘贴快捷键，不能作为唯一验证）。所有验收构建必须使用已有的本地自签名身份 `CopyQmac Local Code Signing`（显式传 `CODESIGN_IDENTITY`，让证书缺失或不可用时构建直接失败），禁止用 ad-hoc（`CODESIGN_IDENTITY=-`）产物做交付验证；任何 agent 或脚本不得执行 `tccutil reset` 或其它整机权限重置，权限变更只能由用户在系统设置里操作，授权不覆盖已安装二进制时停下报告，不要自行重置。
- 门槛四：需要核对界面时，用 `osascript` 配 System Events 读辅助功能树、触发菜单项，不要接管正在使用的桌面。
- 构建、签名、安装、重授权与二进制核验的具体命令见 `copyqmac-build-and-run` 技能。

## 开发约定

- 没有 Xcode 工程，也不用 `xcodebuild`；命令入口是 `Makefile` 的 `make build` / `make run` / `make test` / `make clean`。构建、运行、签名或重新授予辅助功能权限之前，先读 `.agents/skills/copyqmac-build-and-run/SKILL.md`。
- 剪贴板历史与同步文件夹都是个人数据：没有明确指令时绝不删除、重命名或改写已有同步文件，也绝不碰手工 `.cpq` 归档。
- 被忽略或标记为机密的内容绝不进入数据库、同步文件夹或日志；日志只允许格式、字节长度与短哈希，绝不记录正文。
- 绝不写入上游 CopyQ 的 application-support、配置或归档路径，受保护路径的守卫保持大小写不敏感。
- 界面行为先用无头方式证明：单元测试、离屏渲染、辅助功能导出，或只走剪贴板的检查。
- 一个 PR 只做一件事，不把相互独立的功能、修复或重构捆在一起；提交标题沿用 conventional-commit 加 PR 号，例如 `feat(app): ... (#9)`，绝不写入 agent 名称。
- 同批文件或同一设计稿衍生的连续小改动一个 PR 做完再合；一个 PR 只审一轮，只动数值/文案/注释且测试通过的小改动免独立审查。
- 每个 PR 都要报出必需的 `build-and-test` 检查；纯文档改动仍然报检查但跳过构建，所以工作流里没有 `paths-ignore`。
- CI 在 `main` 上没有 `push` 触发、合并方式是 squash，因此不是从 PR 头构建出来的 `main` 提交需要手动 `workflow_dispatch`。
- 本地交付与签名细节见 `copyqmac-build-and-run` 技能；发布用的 `.dmg` 保持 ad-hoc，其首次启动说明写在 `.github/release-notes.md`。
- 汇报只写三次：开工确认、PR 开出带检查结果、合并前，其余进场只一行进度。
- 构建与测试一次等到结束、不用 sleep 轮询。
- 实机截图与证明在合并后统一做一次，只有纯视觉改动才做前后对照。

## 技能与隔离副本

- 本仓库的 `.agents/skills/` 存放机器本地的第三方 agent 技能（apple-design、swiftui-expert-skill）：该目录通过本克隆的 `.git/info/exclude` 排除，仓库里只跟踪 `skills-lock.json`。
- 项目自写的 `.agents/skills/copyqmac-build-and-run` 是跟踪文件，每个隔离副本自带。
- 隔离副本开工前先从主克隆的 `.agents/skills/` 整个复制到副本的同一路径（派工方会给出主克隆完整路径），紧接着执行 `git checkout -- .agents/skills/`，让副本永远不会留下对跟踪指南的改动。
- 复制之后 `git status` 必须仍然干净；这批文件永远不提交。漏掉这一步会静默丢掉 Apple HIG 与 SwiftUI 的指南。

## 维护本文件

- 本文件只保留对以后几乎每个 agent 会话都有用的知识；不要重复代码本身已经说明的东西，指向权威文件、命令或技能即可。
- 只在与特定任务类型相关时才需要的操作步骤，应该放进项目级技能，而不是堆在这里。
- 优先改写或删减已有条目，而不是不断追加。
