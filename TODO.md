# MoonSage 改进 TODO(按优先级)

> 依据 2026-08-07 代码评审生成。每项完成后勾选,并记录修改文件与验证结果。

## P0 安全与正确性

- [x] **1. 修复 clone_repo 目标路径逃逸**
  - 文件: `editing/publish_tools.mbt`、`audit/audit_repo.mbt`
  - 内容: URL 的 `basename` / repo 组件可为 `..`,导致克隆目录逃出 workspace base;需要组件白名单校验 + 目标位于 base 下的验证,并补测试。
  - 完成: 新增 `valid_component` 白名单(`[A-Za-z0-9._-]`、1..100、拒绝 `.`/`..`)、`parse_github_url` 解析后校验、可测试的 `resolve_clone_target_name`,并在 `clone_repo_tool` 加 `target.has_prefix(base + "/")` 纵深防御;`audit/audit_repo.mbt` 同步加固 `parse_github_repo`(该路径克隆目标固定为 `workspace/repo`,无目录逃逸,仅让异常组件提前失败)。新增 `editing/publish_tools_wbtest.mbt` 5 个 + `audit/audit_wbtest.mbt` 1 个测试;`moon test` 116 通过;`.mbti` 无变化。
- [x] **2. run_moon 工具加超时**
  - 文件: `local/local.mbt`
  - 内容: `collect_output` 无超时,命令挂起会永久阻塞会话;加 `with_timeout` 并补测试。
- [x] **3. write_file 补 syncheck 校验**
  - 文件: `editing/write_tools.mbt`
  - 内容: 目前仅 `multi_edit` 有 `moonc syncheck` 门槛,`write_file` 直接落盘;补一致校验并补测试。
- [x] **4. LLM 流式请求加超时与重试**
  - 文件: `llm/llm_stream.mbt`
  - 内容: 非 2xx 响应体读取无超时;网络错误 / 429 / 5xx 无重试;加退避重试(收到内容前)并补测试。

- [x] **补充: git clone 超时保护**(用户实测:克隆仓库时网络挂起会永久卡住会话)
  - 文件: `editing/cmd_timeout.mbt`(新增 `run_cmd_with_timeout`)、`editing/publish_tools.mbt`(clone_repo_tool)、`audit/audit_repo.mbt`(fetch_repo_source)
  - 完成: 两处 git clone 改为超时执行(probe 10s / clone 300s,超时杀子进程并返回结构化错误,不再永久阻塞);`.gitattributes` 补 `*.pkg eol=lf` 根治 moon.pkg 幽灵修改;`moon test` 138 全过(新增 3 个测试)。

## P1 体验与工程

- [x] **5. 编辑前 diff 预览 + /undo**
  - 文件: `editing/`、`chat/chat.mbt`
  - 内容: 确认写操作前展示 mini diff;会话内维护编辑历史,支持 `/undo` 回滚。
- [x] **6. 上下文压缩改进**
  - 文件: `agent/agent.mbt`
  - 内容: 压缩阈值改为 token 感知估算、按"轮"保留而非按"条"、摘要失败时回退策略。
- [x] **7. 解析并展示 reasoning_content**
  - 文件: `llm/llm_stream.mbt`、`agent/agent.mbt`、`chat/chat.mbt`
  - 内容: 支持 DeepSeek reasoner 的 `reasoning_content` 增量,走 `on_thinking`/`ThinkingDelta` 展示。
- [x] **8. 新增 grep/glob 工具 + list 上限**
  - 文件: `local/local.mbt`
  - 内容: 增加内容搜索与通配符列文件工具,`list_project_files` 加条目上限防止上下文爆炸。
- [x] **9. CI 加 Windows job + fmt/info 一致性检查**
  - 文件: `.github/workflows/ci.yml`
  - 内容: 项目有大量 Windows 专属代码但 CI 只在 ubuntu 跑;补 windows-latest,并加 `moon fmt --check`、`moon info` diff 检查。
- [x] **10. 抽取共享 util 包去重**
  - 文件: 新增 `util` 包;`local/`、`editing/`、`audit/` 的 `safe_path` / `json_string_arg` / `parse_int_or` / `basename` 收敛

## P2 架构与生态(长期)

- [x] **11. provider 抽象层**: 支持 Anthropic 协议与 Ollama 本地模型,为多模型路由铺路
  - 完成: 新增 `llm/provider.mbt`(`ProviderKind` 枚举 + Ollama/Anthropic 流解析 + Anthropic 消息/tools 转换);`stream_chat_completion_provider` 按 provider 分发,旧 `stream_chat_completion` 保持兼容;`MOONSAGE_PROVIDER`(openai/anthropic/ollama)贯穿 agent/chat/audit/main;新增 6 个测试,`moon test` 144 全过。
- [x] **12. MCP 客户端**: `MOONSAGE_MCP` configures one explicit stdio server. MoonSage initializes it, discovers `tools/list`, namespaces its tools in the ask registry, and uses bounded `tools/call` sessions.
- [x] **13. headless / JSON 事件输出**: `ask --stream-json` emits JSON Lines from `EngineEvent`, including tool lifecycle, retries, final output, and failures. Default terminal output is unchanged.
- [x] **14. 子代理并行**: `ask` exposes a read-only `delegate_task` subagent tool. Adjacent independent delegations run with a bounded concurrency of three while preserving ordered tool results and events.
- [x] **15. 技能/插件加载**: Loads bounded `AGENTS.md` and `CLAUDE.md` project instructions for ask/chat; MCP supplies the pluggable stdio tool surface.

## 前端改版原型对齐（后端缺口）

> 依据 `frontend/prototype.html` 与前端实现的对比。以下项需要后端（`frontend/dev_server.mjs` 等）提供数据或端点，前端无法独立完成，故暂记于此。

- [ ] **16. 顶栏分支切换菜单**
  - 位置: `frontend/main.mbt` 顶栏 `.branch-pill`
  - 内容: 原型中分支胶囊点击展开分支列表（main / develop / feat/…）并可切换；当前胶囊无 `on_click`、无菜单。需要后端新增「列出分支」与「检出/切换分支」端点（现有 `/api/workspaces/:id/branch` 仅用于创建分支）。
- [ ] **17. Git 分区 PR / Issues 计数**
  - 位置: `frontend/main.mbt` `git_section_view`
  - 内容: 原型显示 `Pull Requests 3` / `Issues 5`，当前硬编码为 `0`。需要后端 GitHub 集成或数据源。
- [ ] **18. 会话信息 Token 用量行**
  - 位置: `frontend/main.mbt` `session_info_pane`
  - 内容: 原型显示「Token 12,480 / 200,000」，当前以「分支」行代替。需要后端追踪会话 token 用量并下发。
- [ ] **19. Git 同步操作按钮**
  - 位置: `frontend/main.mbt` `git_sync_pane`
  - 内容: 「同步 / 拉取 / 拉取并合并 / 推送」按钮当前无 `on_click`。需要后端 git fetch / merge / push 端点。
- [ ] **20. Git 同步面板远程 URL 行**
  - 位置: `frontend/main.mbt` `git_sync_pane`
  - 内容: 原型在「远程」下方显示 `git-sync-url`（如 `github.com/Asterless/MoonSage.git`），当前 `WorkspaceModel` 无 remote URL 字段、面板缺该行。需要后端在 `workspaceStatus` 返回 `remote_url`。
- [ ] **21. 右侧栏「上下文文件」语义**
  - 位置: `frontend/main.mbt` `session_info_pane`
  - 内容: 原型显示 agent 实际读取/修改/新增的上下文文件（read/modified/added），当前以工作区 git 变更列表代替。需要后端追踪会话上下文文件并下发。
- [ ] **22. 顶栏 workspace owner/repo 前缀**
  - 位置: `frontend/main.mbt` 顶栏 `.workspace`（约 2688-2697）
  - 内容: 原型显示 `Asterless / MoonSage`（owner / repo）两段式；当前仅渲染 `workspace.name`（repo）。需要后端从 git remote 提供 owner，或 `WorkspaceModel` 增加 `owner` / `remote_url` 字段（与 #20 的 remote_url 相关）。
- [ ] **23. 会话信息模型名动态化**
  - 位置: `frontend/main.mbt` `session_info_pane`（约 2357）
  - 内容: 模型名当前硬编码为 `"deepseek-v4-pro"`，需后端下发当前模型名（与服务端 `MOONSAGE_MODEL` 决定的值一致）。
- [ ] **24. 变更面板「暂存全部」按钮**
  - 位置: `frontend/main.mbt` `changes_panel_view` 的 `.changes-add`（约 2545）
  - 内容: 「暂存全部」需要后端 git stage-all 端点（新增，不在 #19 的 fetch/merge/push 内）；当前按钮已禁用（移除了误接的 `ToggleChanges`）。

## 接入外部 Coding 工具
可以，而且你这个项目（MoonSage）的架构本身就很适合接。关键是分清"接谁"和"接到哪一层"：

- 换/扩底层模型
当前已经有 `MOONSAGE_PROVIDER`（`openai` / `anthropic` / `ollama`）和 `MOONSAGE_BASE_URL` 这套抽象了。可以考虑"接入 Claude Code / Codex 的 coding 能力"，本质上底层就是换更强、更会写代码的模型。用它们当"子代理/工具"（最实际）当前项目的 agent 可以保留（负责规划、搜索 Mooncakes、调度），把"写代码/改代码"这一步委派出去：
- 通过 **MCP** 挂一个外部 coding agent（你已经有 MCP 支持，`MOONSAGE_MCP`）。
- 或者用 **Claude Code 的 headless/CLI 模式**（`claude -p "任务"`）作为子进程工具调用，让它读写文件、跑命令，只管传 prompt 和收集结果。现有的 `delegate_task` 只读子代理、`run_moon` 工具都是这种"调用外部进程"的现成模式。