///|
using @rabbita {type Cmd, type Emit, type Html, type Val}

///|
using @html {
  a,
  article,
  aside,
  button,
  details,
  div,
  form,
  h1,
  h2,
  h3,
  header,
  input,
  label,
  li,
  main_,
  nav,
  p,
  pre,
  section,
  small,
  span,
  summary,
  textarea,
  ul,
}

///|
struct Message {
  role : String
  text : String
} derive(Debug, Eq)

///|
struct Session {
  id : String
  title : String
  detail : String
  messages : Array[Message]
} derive(Debug, Eq)

///|
struct Project {
  id : String
  name : String
  path : String
  sessions : Array[Session]
  active_session : Int
} derive(Debug, Eq)

///|
// One in-flight agent request. Deltas land in answer_buf and are committed
// to answer_shown by the throttled AgentFlush tick, so streaming stays
// responsive without O(n^2) string rebuilds on every chunk.
struct Request {
  id : Int
  session_id : String
  prompt : String
  status : String
  answer_buf : Array[String]
  answer_shown : String
  thinking_buf : Array[String]
  thinking_shown : String
  flush_pending : Bool
  tools : Array[ToolCall]
  warning : String
  history_truncated : Bool
} derive(Eq)

///|
struct ToolCall {
  id : String
  name : String
  arguments : String
  status : String
  result : String
  round : Int
} derive(Eq)

///|
enum RequestState {
  Idle
  Sending(Request)
  Failed(Request, String)
} derive(Eq)

///|
enum MainView {
  Chat
  Scheduled
} derive(Debug, Eq)

///|
struct Model {
  draft : String
  projects : Array[Project]
  active_project : Int
  request : RequestState
  command_open : Bool
  sidebar_open : Bool
  search_open : Bool
  theme : String
  compact : Bool
  workspace_overlay : Bool
  workspace : WorkspaceModel
  batch : BatchModel
  next_id : Int
  session_filter : String
  main_view : MainView
  permission : String
  permission_menu_open : Bool
} derive(Eq)

///|
enum Msg {
  DraftChanged(String)
  UsePrompt(String)
  Submit
  CancelRequest
  AgentStatus(Int, String)
  AgentDelta(Int, String)
  AgentThinking(Int, String)
  AgentMeta(Int, Bool)
  AgentToolStarted(Int, String, String, String, Int)
  AgentToolFinished(Int, String, String, String)
  AgentRetry(Int, Int, String)
  AgentWarning(Int, String)
  AgentFlush(Int)
  AgentFinished(Int)
  AgentFailed(Int, String)
  AgentStopped(Int)
  Retry
  RunCommand(String)
  SelectSession(String)
  SelectProject(Int)
  SetMainView(MainView)
  ToggleSidebar
  ToggleTheme
  ViewportChanged(Int)
  NewSession
  SessionFilterChanged(String)
  ToggleWorkspace
  WorkspacePick
  WorkspacePicked(String)
  WorkspaceSelect(String)
  WorkspaceCreateWorktree
  WorkspacePin
  WorkspaceDelete
  WorkspaceHandoff(String)
  WorkspaceDirtySave
  WorkspaceDirtyDiscard
  WorkspaceDirtyCancel
  WorkspaceTabSelected(String)
  WorkspaceRegistryReceived(String)
  WorkspaceRegistryReload
  WorkspaceTreeReceived(String, String)
  WorkspaceFilterChanged(String)
  WorkspaceToggleGroup(String)
  WorkspaceSelectFile(String)
  WorkspaceFileReceived(String, String, String)
  WorkspaceContentChanged(String)
  WorkspaceSaveFile
  WorkspaceFileSaved(String, String, String)
  WorkspaceStatusReceived(String, String)
  WorkspaceDiffScopeChanged(String)
  WorkspaceDiffReceived(String, String, String, String)
  WorkspaceRefresh
  WorkspaceStage(String)
  WorkspaceUnstage(String)
  WorkspaceGitActionReceived(String, String, String)
  WorkspaceCommitMessageChanged(String)
  WorkspaceCommit
  WorkspaceCommitReceived(String, String)
  WorkspaceFailed(String)
  ToggleSearch
  TogglePermissionMenu
  PermissionChanged(String)
  DeleteSession(String)
  ToggleBatch
  BatchConfigChanged(String, String)
  BatchStart
  BatchRefresh
  BatchSelect(String)
  BatchSelectItem(String)
  BatchAction(String, String, String)
  BatchResponse(String, String)
  BatchFailed(String)
  BatchPoll
  BatchStreamChanged
  BatchActivity(String)
  BatchActivityTab(Bool)
} derive(Eq)

///|
let commands : Array[(String, String)] = [
  ("/help", "查看可用命令"),
  ("/new", "开始新的会话"),
  ("/clear", "清空当前消息"),
  ("/status", "查看运行状态"),
  ("/model", "查看当前模型"),
  ("/about", "了解 MoonSage"),
]

///|

///|

///|

///|
fn initial_model() -> Model {
  let loaded_projects = match load_persisted_state() {
    Some(projects) => projects
    None => []
  }
  let projects = normalize_session_ids(loaded_projects)
  let active_project = 0
  let width = @dom.window().inner_width()
  let compact = is_compact_width(width)
  let workspace_overlay = is_workspace_overlay_width(width)
  let theme = load_theme()
  let workspace = { ..initial_workspace(), open: !compact }
  apply_document_theme(theme)
  {
    draft: "",
    projects,
    active_project,
    request: Idle,
    command_open: false,
    sidebar_open: !compact,
    search_open: false,
    theme,
    compact,
    workspace_overlay,
    workspace,
    batch: initial_batch(),
    next_id: next_available_id(projects, 2),
    session_filter: "",
    main_view: Chat,
    permission: "controlled-write",
    permission_menu_open: false,
  }
}

///|
fn is_compact_width(width : Int) -> Bool {
  width <= 760
}

///|
fn is_workspace_overlay_width(width : Int) -> Bool {
  width <= 1040
}

///|
fn opposite_theme(theme : String) -> String {
  if theme == "dark" {
    "light"
  } else {
    "dark"
  }
}

///|
fn append_message(
  messages : Array[Message],
  message : Message,
) -> Array[Message] {
  let next = Array::copy(messages)
  next.push(message)
  next
}

///|
fn project_session_index(project : Project) -> Int {
  if project.sessions.is_empty() {
    0
  } else if project.active_session >= 0 &&
    project.active_session < project.sessions.length() {
    project.active_session
  } else {
    project.sessions.length() - 1
  }
}

///|
fn session_index_by_id(project : Project, session_id : String) -> Int? {
  for index, session in project.sessions {
    if session.id == session_id {
      return Some(index)
    }
  }
  None
}

///|
fn project_session(project : Project) -> Session? {
  if project.sessions.is_empty() {
    None
  } else {
    Some(project.sessions[project_session_index(project)])
  }
}

///|
fn project_session_id(project : Project) -> String {
  match project_session(project) {
    Some(session) => session.id
    None => ""
  }
}

///|
fn session_id_exists(projects : Array[Project], session_id : String) -> Bool {
  for project in projects {
    for session in project.sessions {
      if session.id == session_id {
        return true
      }
    }
  }
  false
}

///|
fn next_available_id(projects : Array[Project], start : Int) -> Int {
  let mut candidate = if start < 2 { 2 } else { start }
  while session_id_exists(projects, "session-\{candidate}") {
    candidate += 1
  }
  candidate
}

///|
fn normalize_session_ids(projects : Array[Project]) -> Array[Project] {
  let normalized = Array::copy(projects)
  let seen : Array[String] = []
  let mut candidate = 2
  for project_index, project in normalized {
    let sessions = Array::copy(project.sessions)
    for session_index, session in sessions {
      if seen.any(id => id == session.id) {
        candidate = next_available_id(normalized, candidate)
        let session_id = "session-\{candidate}"
        sessions[session_index] = { ..session, id: session_id }
        seen.push(session_id)
        candidate += 1
      } else {
        seen.push(session.id)
      }
    }
    normalized[project_index] = { ..project, sessions, }
  }
  normalized
}

///|
fn project_with_session_id(project : Project, session_id : String) -> Project {
  if session_id == "" {
    project
  } else {
    for index, session in project.sessions {
      if session.id == session_id {
        return { ..project, active_session: index }
      }
    }
    project
  }
}

///|
fn ensure_active_project(model : Model) -> Model {
  if model.active_project < model.projects.length() {
    model
  } else if model.workspace.id == "" || model.workspace.name == "" {
    model
  } else {
    let projects = Array::copy(model.projects)
    projects.push({
      id: model.workspace.id,
      name: model.workspace.name,
      path: model.workspace.root,
      sessions: [],
      active_session: 0,
    })
    { ..model, projects, active_project: projects.length() - 1 }
  }
}

///|
fn active_messages(model : Model) -> Array[Message] {
  if model.active_project >= model.projects.length() {
    return []
  }
  let project = model.projects[model.active_project]
  if project.sessions.is_empty() {
    return []
  }
  project.sessions[project_session_index(project)].messages
}

///|
fn set_active_messages(model : Model, messages : Array[Message]) -> Model {
  if model.active_project >= model.projects.length() {
    return model
  }
  let projects = Array::copy(model.projects)
  let project = projects[model.active_project]
  if project.sessions.is_empty() {
    return model
  }
  let sessions = Array::copy(project.sessions)
  let active_session = project_session_index(project)
  let session = sessions[active_session]
  sessions[active_session] = { ..session, messages, }
  projects[model.active_project] = { ..project, sessions, }
  { ..model, projects, }
}

///|
fn append_session_message(
  model : Model,
  session_id : String,
  message : Message,
) -> Model {
  let projects = Array::copy(model.projects)
  for project_index, project in projects {
    let sessions = Array::copy(project.sessions)
    let mut found = false
    for index, session in sessions {
      if session.id == session_id {
        sessions[index] = {
          ..session,
          messages: append_message(session.messages, message),
        }
        found = true
        break
      }
    }
    if found {
      projects[project_index] = { ..project, sessions, }
      break
    }
  }
  { ..model, projects, }
}

///|
fn session_messages(model : Model, session_id : String) -> Array[Message] {
  for project in model.projects {
    for session in project.sessions {
      if session.id == session_id {
        return session.messages
      }
    }
  }
  []
}

///|
fn append_exchange(model : Model, prompt : String, answer : String) -> Model {
  let messages = append_message(
    append_message(active_messages(model), { role: "user", text: prompt }),
    { role: "assistant", text: answer },
  )
  set_active_messages(model, messages)
}

///|
// Name a fresh session after its first user prompt instead of leaving
// every session titled 新会话.
fn with_title_for_first_prompt(model : Model, prompt : String) -> Model {
  if model.active_project >= model.projects.length() {
    return model
  }
  let projects = Array::copy(model.projects)
  let project = projects[model.active_project]
  if project.sessions.is_empty() {
    return model
  }
  let sessions = Array::copy(project.sessions)
  let active_session = project_session_index(project)
  let session = sessions[active_session]
  if session.title == "新对话" && !prompt.trim().is_empty() {
    let title = if prompt.length() > 24 {
      prompt[:24].to_owned() + "…"
    } else {
      prompt
    }
    sessions[active_session] = { ..session, title, detail: "刚刚" }
    projects[model.active_project] = { ..project, sessions, }
    { ..model, projects, }
  } else {
    model
  }
}

///|
fn command_answer(command : String) -> String? {
  match command {
    "/help" =>
      Some(
        "## 可用命令\n\n- `/new` 新会话\n- `/clear` 清空消息\n- `/status` 运行状态\n- `/model` 当前模型\n- `/about` 关于 MoonSage",
      )
    "/status" =>
      Some(
        "## 运行状态\n\n- 前端：Rabbita 0.14.2\n- 目标：JavaScript\n- 连接：MoonSage Agent API\n- 状态：就绪",
      )
    "/model" =>
      Some(
        "当前模型由服务端 `MOONSAGE_MODEL` 配置，API Key 不会暴露到浏览器。",
      )
    "/about" =>
      Some(
        "MoonSage 是面向 MoonBit 生态的 Agent 工作台，当前 GUI 使用 Rabbita 构建。",
      )
    _ => None
  }
}

///|
fn fresh_request(
  model : Model,
  session_id : String,
  prompt : String,
  status : String,
) -> (Model, Request) {
  let request_id = model.next_id
  let request : Request = {
    id: request_id,
    session_id,
    prompt,
    status,
    answer_buf: [],
    answer_shown: "",
    thinking_buf: [],
    thinking_shown: "",
    flush_pending: false,
    tools: [],
    warning: "",
    history_truncated: false,
  }
  ({ ..model, request: Sending(request), next_id: request_id + 1 }, request)
}

///|
fn retry_status(attempt : Int, reason : String) -> String {
  if reason == "" {
    "正在重试（第 \{attempt} 次）"
  } else {
    "正在重试（第 \{attempt} 次：\{reason}）"
  }
}

///|
fn join_chunks(chunks : Array[String]) -> String {
  let out = StringBuilder::new()
  for chunk in chunks {
    out.write_string(chunk)
  }
  out.to_string()
}

///|
// The partial answer is committed as an assistant message when the user
// stops a run, and the request returns to Idle.
fn finish_stopped(model : Model, request : Request) -> (Model, Cmd) {
  let answer = request.answer_shown + join_chunks(request.answer_buf)
  let next = if answer.trim() == "" {
    { ..model, request: Idle }
  } else {
    let appended = append_session_message(model, request.session_id, {
      role: "assistant",
      text: answer,
    })
    { ..appended, request: Idle }
  }
  (next, persist_model(next))
}

///|
fn update_conversation(
  model : Model,
  msg : Msg,
  emit : Emit[Msg],
) -> (Model, Cmd) {
  match msg {
    DraftChanged(value) =>
      (
        { ..model, draft: value, command_open: value.has_prefix("/") },
        @rabbita.none,
      )
    UsePrompt(value) =>
      ({ ..model, draft: value, command_open: false }, @rabbita.none)
    Submit => {
      let text = model.draft.trim().to_owned()
      if text == "" || model.request is Sending(_) {
        (model, @rabbita.none)
      } else if text == "/new" {
        update(model, NewSession, emit)
      } else if text == "/clear" {
        let next = set_active_messages(
          { ..model, draft: "", command_open: false },
          [],
        )
        (next, persist_model(next))
      } else {
        match command_answer(text) {
          Some(answer) => {
            let next = {
              ..append_exchange(model, text, answer),
              draft: "",
              command_open: false,
            }
            (next, persist_model(next))
          }
          None => {
            let session_id = if model.active_project < model.projects.length() {
              project_session_id(model.projects[model.active_project])
            } else {
              ""
            }
            let with_message = set_active_messages(
              model,
              append_message(active_messages(model), { role: "user", text }),
            )
            let titled = with_title_for_first_prompt(with_message, text)
            let (next, request) = fresh_request(
              titled, session_id, text, "正在连接 Agent",
            )
            let payload = session_messages(next, session_id)
            let ready = { ..next, draft: "", command_open: false }
            (
              ready,
              @cmd.batch([
                request_agent(
                  emit,
                  session_id,
                  request.id,
                  payload,
                  next.workspace.id,
                  next.workspace.mode,
                  next.permission,
                ),
                persist_model(ready),
              ]),
            )
          }
        }
      }
    }
    CancelRequest =>
      match model.request {
        Sending(request) => {
          abort_agent_request()
          finish_stopped(model, request)
        }
        _ => (model, @rabbita.none)
      }
    AgentStatus(request_id, status) =>
      match model.request {
        Sending(request) if request.id == request_id =>
          ({ ..model, request: Sending({ ..request, status, }) }, @rabbita.none)
        _ => (model, @rabbita.none)
      }
    AgentDelta(request_id, delta) =>
      match model.request {
        Sending(request) if request.id == request_id => {
          let buf = Array::copy(request.answer_buf)
          buf.push(delta)
          let command = if request.flush_pending {
            @rabbita.none
          } else {
            @cmd.delay(emit(AgentFlush(request_id)), 100)
          }
          (
            {
              ..model,
              request: Sending({
                ..request,
                answer_buf: buf,
                flush_pending: true,
              }),
            },
            command,
          )
        }
        _ => (model, @rabbita.none)
      }
    AgentThinking(request_id, text) =>
      match model.request {
        Sending(request) if request.id == request_id => {
          let buf = Array::copy(request.thinking_buf)
          buf.push(text)
          let command = if request.flush_pending {
            @rabbita.none
          } else {
            @cmd.delay(emit(AgentFlush(request_id)), 100)
          }
          (
            {
              ..model,
              request: Sending({
                ..request,
                thinking_buf: buf,
                flush_pending: true,
              }),
            },
            command,
          )
        }
        _ => (model, @rabbita.none)
      }
    AgentFlush(request_id) =>
      match model.request {
        Sending(request) if request.id == request_id => {
          let shown = request.answer_shown + join_chunks(request.answer_buf)
          let thinking_shown = request.thinking_shown +
            join_chunks(request.thinking_buf)
          (
            {
              ..model,
              request: Sending({
                ..request,
                answer_shown: shown,
                thinking_shown,
                answer_buf: [],
                thinking_buf: [],
                flush_pending: false,
              }),
            },
            after_render_scroll(),
          )
        }
        _ => (model, @rabbita.none)
      }
    AgentMeta(request_id, truncated) =>
      match model.request {
        Sending(request) if request.id == request_id =>
          (
            {
              ..model,
              request: Sending({ ..request, history_truncated: truncated }),
            },
            @rabbita.none,
          )
        _ => (model, @rabbita.none)
      }
    AgentToolStarted(request_id, call_id, name, arguments, round) =>
      match model.request {
        Sending(request) if request.id == request_id => {
          let tools = Array::copy(request.tools)
          tools.push({
            id: call_id,
            name,
            arguments,
            status: "running",
            result: "",
            round,
          })
          (
            { ..model, request: Sending({ ..request, tools, }) },
            after_render_scroll(),
          )
        }
        _ => (model, @rabbita.none)
      }
    AgentToolFinished(request_id, call_id, status, result) =>
      match model.request {
        Sending(request) if request.id == request_id => {
          let tools = Array::copy(request.tools)
          for index, tool in tools {
            if tool.id == call_id && tool.status == "running" {
              tools[index] = { ..tool, status, result }
              break
            }
          }
          (
            { ..model, request: Sending({ ..request, tools, }) },
            after_render_scroll(),
          )
        }
        _ => (model, @rabbita.none)
      }
    AgentRetry(request_id, attempt, reason) =>
      match model.request {
        Sending(request) if request.id == request_id =>
          (
            {
              ..model,
              request: Sending({
                ..request,
                status: retry_status(attempt, reason),
              }),
            },
            @rabbita.none,
          )
        _ => (model, @rabbita.none)
      }
    AgentWarning(request_id, message) =>
      match model.request {
        Sending(request) if request.id == request_id =>
          (
            { ..model, request: Sending({ ..request, warning: message }) },
            @rabbita.none,
          )
        _ => (model, @rabbita.none)
      }
    AgentFinished(request_id) =>
      match model.request {
        Sending(request) if request.id == request_id => {
          let answer = request.answer_shown + join_chunks(request.answer_buf)
          if answer.trim() == "" {
            (
              {
                ..model,
                request: Failed(request, "Agent 没有返回内容。"),
              },
              @rabbita.none,
            )
          } else {
            let next = append_session_message(model, request.session_id, {
              role: "assistant",
              text: answer,
            })
            let finished = { ..next, request: Idle }
            (
              finished,
              @cmd.batch([persist_model(finished), after_render_scroll()]),
            )
          }
        }
        _ => (model, @rabbita.none)
      }
    AgentFailed(request_id, reason) =>
      match model.request {
        Sending(request) if request.id == request_id =>
          ({ ..model, request: Failed(request, reason) }, @rabbita.none)
        _ => (model, @rabbita.none)
      }
    AgentStopped(request_id) =>
      match model.request {
        Sending(request) if request.id == request_id =>
          finish_stopped(model, request)
        _ => (model, @rabbita.none)
      }
    Retry =>
      match model.request {
        Failed(request, _) => {
          abort_agent_request()
          let session_id = request.session_id
          let prompt = request.prompt
          let (next, fresh) = fresh_request(
            model, session_id, prompt, "正在重新连接",
          )
          (
            next,
            @cmd.batch([
              request_agent(
                emit,
                session_id,
                fresh.id,
                session_messages(next, session_id),
                next.workspace.id,
                next.workspace.mode,
                next.permission,
              ),
              persist_model(next),
            ]),
          )
        }
        _ => (model, @rabbita.none)
      }
    NewSession => {
      let model = ensure_active_project(model)
      if model.active_project >= model.projects.length() {
        (model, @rabbita.none)
      } else {
        let projects = Array::copy(model.projects)
        let project = projects[model.active_project]
        let session_number = next_available_id(model.projects, model.next_id)
        let session_id = "session-\{session_number}"
        let sessions = Array::copy(project.sessions)
        sessions.push({
          id: session_id,
          title: "新对话",
          detail: "刚刚",
          messages: [],
        })
        projects[model.active_project] = {
          ..project,
          sessions,
          active_session: sessions.length() - 1,
        }
        let next = {
          ..model,
          projects,
          next_id: session_number + 1,
          main_view: Chat,
          draft: "",
          command_open: false,
          search_open: false,
          session_filter: "",
          permission_menu_open: false,
          workspace: { ..model.workspace, session_id, },
          sidebar_open: if model.compact {
            false
          } else {
            model.sidebar_open
          },
        }
        (
          next,
          @cmd.batch([
            persist_model(next),
            persist_workspace_binding(next.workspace.id, session_id),
            after_render_focus(".composer-input"),
          ]),
        )
      }
    }
    ToggleTheme => {
      let theme = opposite_theme(model.theme)
      apply_document_theme(theme)
      let next = { ..model, theme, }
      (next, @cmd.custom_cmd(_ => storage_save(theme_storage_key, theme)))
    }
    ViewportChanged(width) => {
      let compact = is_compact_width(width)
      let workspace_overlay = is_workspace_overlay_width(width)
      let next = {
        ..model,
        compact,
        workspace_overlay,
        sidebar_open: if compact == model.compact {
          model.sidebar_open
        } else if compact {
          false
        } else {
          true
        },
      }
      (next, @rabbita.none)
    }
    ToggleSearch =>
      ({ ..model, search_open: !model.search_open }, @rabbita.none)
    DeleteSession(session_id) =>
      if model.active_project >= model.projects.length() {
        (model, @rabbita.none)
      } else {
        let projects = Array::copy(model.projects)
        let project = projects[model.active_project]
        match session_index_by_id(project, session_id) {
          None => (model, @rabbita.none)
          Some(index) => {
            let current_index = project_session_index(project)
            let sessions : Array[Session] = []
            for i, session in project.sessions {
              if i != index {
                sessions.push(session)
              }
            }
            let active_session = if sessions.is_empty() {
              0
            } else if current_index == index {
              if index >= sessions.length() {
                sessions.length() - 1
              } else {
                index
              }
            } else if current_index > index {
              current_index - 1
            } else {
              current_index
            }
            projects[model.active_project] = {
              ..project,
              sessions,
              active_session,
            }
            let session_id = if sessions.is_empty() {
              ""
            } else {
              sessions[active_session].id
            }
            let request = match model.request {
              Sending(request) if request.session_id ==
                project.sessions[index].id => {
                abort_agent_request()
                Idle
              }
              Failed(request, _) if request.session_id ==
                project.sessions[index].id => Idle
              state => state
            }
            let next = {
              ..model,
              projects,
              request,
              workspace: { ..model.workspace, session_id, },
            }
            (
              next,
              @cmd.batch([
                persist_model(next),
                persist_workspace_binding(next.workspace.id, session_id),
              ]),
            )
          }
        }
      }
    RunCommand(command) => update({ ..model, draft: command }, Submit, emit)
    SelectProject(index) =>
      if index < 0 || index >= model.projects.length() {
        (model, @rabbita.none)
      } else {
        let project = model.projects[index]
        let projects = Array::copy(model.projects)
        projects[index] = project
        let session_id = project_session_id(project)
        let entry_kind = match
          workspace_entry_for(model.workspace.entries, project.id) {
          Some(entry) => entry.kind
          None => "local"
        }
        let next = {
          ..model,
          projects,
          active_project: index,
          main_view: Chat,
          workspace: {
            ..model.workspace,
            id: project.id,
            name: project.name,
            root: project.path,
            session_id,
          },
          sidebar_open: if model.compact {
            false
          } else {
            model.sidebar_open
          },
        }
        (
          next,
          @cmd.batch([
            persist_model(next),
            persist_workspace_binding(next.workspace.id, session_id),
            select_workspace(emit, project.id, entry_kind),
            after_render_scroll(),
          ]),
        )
      }
    SetMainView(view) =>
      ({ ..model, main_view: view, command_open: false }, @rabbita.none)
    TogglePermissionMenu =>
      (
        { ..model, permission_menu_open: !model.permission_menu_open },
        @rabbita.none,
      )
    PermissionChanged(permission) =>
      if permission == "read-only" ||
        permission == "controlled-write" ||
        permission == "full-auto" {
        ({ ..model, permission, permission_menu_open: false }, @rabbita.none)
      } else {
        (model, @rabbita.none)
      }
    SelectSession(session_id) =>
      if model.active_project >= model.projects.length() {
        (model, @rabbita.none)
      } else {
        let projects = Array::copy(model.projects)
        let project = projects[model.active_project]
        match session_index_by_id(project, session_id) {
          None => (model, @rabbita.none)
          Some(index) => {
            projects[model.active_project] = {
              ..project,
              active_session: index,
            }
            let next = {
              ..model,
              projects,
              workspace: { ..model.workspace, session_id, },
              command_open: false,
              sidebar_open: if model.compact {
                false
              } else {
                model.sidebar_open
              },
            }
            let command = if model.compact {
              @cmd.batch([
                persist_model(next),
                after_render_scroll(),
                after_render_focus(".composer-input"),
                persist_workspace_binding(next.workspace.id, session_id),
              ])
            } else {
              @cmd.batch([
                persist_model(next),
                after_render_scroll(),
                persist_workspace_binding(next.workspace.id, session_id),
              ])
            }
            (next, command)
          }
        }
      }
    ToggleSidebar => {
      let sidebar_open = !model.sidebar_open
      (
        { ..model, sidebar_open, },
        after_render_focus(
          if sidebar_open {
            ".sidebar .sidebar-icon-button"
          } else {
            ".topbar > .icon-button"
          },
        ),
      )
    }
    SessionFilterChanged(value) =>
      ({ ..model, session_filter: value }, @rabbita.none)
    WorkspacePicked(_) => (model, @rabbita.none) // handled by workspace_update
    _ => (model, @rabbita.none)
  }
}

///|

///|

///|

///|

///| Sync the projects list with the workspace model when a workspace is picked.

///|
/// Creates a new project entry with an initial session.
fn sync_project_on_pick(
  model : Model,
  workspace : WorkspaceModel,
  command : Cmd,
) -> (Model, Cmd) {
  if workspace.id == "" || workspace.name == "" {
    (model, command)
  } else {
    let projects = Array::copy(model.projects)
    let mut existing = -1
    for index, project in projects {
      if project.id == workspace.id {
        existing = index
      }
    }
    let active_project = if existing >= 0 {
      existing
    } else {
      projects.push({
        id: workspace.id,
        name: workspace.name,
        path: workspace.root,
        sessions: [],
        active_session: 0,
      })
      projects.length() - 1
    }
    let (stored_workspace_id, stored_session_id) = load_workspace_binding()
    let project = project_with_session_id(
      projects[active_project],
      if stored_workspace_id == workspace.id {
        stored_session_id
      } else {
        ""
      },
    )
    let session_id = project_session_id(project)
    projects[active_project] = project
    let next = {
      ..model,
      projects,
      active_project,
      main_view: Chat,
      workspace: {
        ..model.workspace,
        id: project.id,
        name: project.name,
        root: project.path,
        session_id,
        open: if model.compact {
          false
        } else {
          true
        },
      },
    }
    (
      next,
      @cmd.batch([
        command,
        persist_model(next),
        persist_workspace_binding(next.workspace.id, session_id),
      ]),
    )
  }
}

///|

///| Sync the projects list when a workspace is deleted.

///|
/// Removes the corresponding project entry.
fn sync_project_on_delete(
  model : Model,
  workspace : WorkspaceModel,
  command : Cmd,
) -> (Model, Cmd) {
  let projects = model.projects.filter(fn(p) { p.id != workspace.id })
  let active_project = if projects.is_empty() {
    0
  } else if model.active_project >= projects.length() {
    projects.length() - 1
  } else {
    model.active_project
  }
  let session_id = if projects.is_empty() {
    ""
  } else {
    project_session_id(projects[active_project])
  }
  let next = {
    ..model,
    projects,
    active_project,
    workspace: { ..model.workspace, session_id, },
  }
  (
    next,
    @cmd.batch([
      command,
      persist_model(next),
      persist_workspace_binding(next.workspace.id, session_id),
    ]),
  )
}

///|
fn update(model : Model, msg : Msg, emit : Emit[Msg]) -> (Model, Cmd) {
  match batch_update(model.batch, msg, emit) {
    Some((batch, command)) => ({ ..model, batch, }, command)
    None =>
      match workspace_update(model.workspace, msg, emit) {
        Some((workspace, command)) => {
          let next = { ..model, workspace, }
          if msg is WorkspaceDelete {
            sync_project_on_delete(next, workspace, command)
          } else if workspace.id != model.workspace.id ||
            msg is WorkspaceRegistryReceived(_) ||
            msg is WorkspacePicked(_) {
            sync_project_on_pick(next, workspace, command)
          } else {
            (next, command)
          }
        }
        None => update_conversation(model, msg, emit)
      }
  }
}

///|
fn icon(name : String) -> Html {
  span(
    class="icon icon-" + name,
    attrs=@html.Attrs::build().aria_hidden("true"),
    "",
  )
}

///|
fn message_view(message : Message) -> Html {
  let label = if message.role == "user" { "你" } else { "MoonSage" }
  let kind = if message.role == "user" { "message user" } else { "message" }
  if message.role == "user" {
    div(class=kind, [
      span(class="message-label", label),
      div(class="message-body", [p(class="message-text", message.text)]),
    ])
  } else {
    div(class=kind, [
      span(class="message-avatar", [icon("sparkles")]),
      div(class="message-content", [
        span(class="message-label", label),
        markdown_view(message.text),
      ]),
    ])
  }
}

///|
fn clip_payload(text : String) -> String {
  if text.length() <= 2000 {
    text
  } else {
    text[:2000].to_owned() + "\n…（已截断）"
  }
}

///|
fn tool_card_view(tool : ToolCall) -> Html {
  let running = tool.status == "running"
  let status_label = if running {
    "运行中"
  } else if tool.status == "ok" || tool.status == "success" {
    "完成"
  } else {
    tool.status
  }
  details(class="tool-call", [
    summary([
      icon("chevron-right"),
      span(class=if running { "tool-dot running" } else { "tool-dot" }, ""),
      span(class="tool-name", tool.name),
      span(
        class="tool-round",
        if tool.round > 0 {
          "第 \{tool.round} 轮"
        } else {
          ""
        },
      ),
      span(class="tool-status", status_label),
    ]),
    if tool.arguments != "" {
      pre(class="tool-payload", clip_payload(tool.arguments))
    } else {
      div(class="prompt-placeholder", "")
    },
    if tool.result != "" {
      pre(class="tool-payload result", clip_payload(tool.result))
    } else {
      div(class="prompt-placeholder", "")
    },
  ])
}

///|
fn stop_button(emit : Emit[Msg]) -> Html {
  button(
    class="stop-button",
    type_="button",
    title="停止生成",
    attrs=@html.Attrs::build().aria_label("停止生成"),
    on_click=emit(CancelRequest),
    [icon("square"), span("停止")],
  )
}

///|
fn prompt_suggestions(emit : Emit[Msg]) -> Html {
  let prompts = [
    ("探索 Mooncakes", "帮我查找适合当前项目的 MoonBit 包"),
    ("检查项目", "检查这个项目并给出下一步建议"),
    ("讨论代码", "帮我梳理当前代码的核心结构"),
  ]
  div(
    class="prompt-suggestions",
    [
      for pair in prompts => {
        let label = pair.0
        let prompt = pair.1
        button(
          class="prompt-chip",
          type_="button",
          on_click=emit(UsePrompt(prompt)),
          [span(label), span(class="prompt-arrow", [icon("arrow-right")])],
        )
      }
    ],
  )
}

///|
fn command_menu(draft : String, emit : Emit[Msg]) -> Html {
  let filtered = commands.filter(pair => pair.0.has_prefix(draft))
  let rows : Array[Html] = filtered.map(pair => {
    let command = pair.0
    let description = pair.1
    li([
      button(
        class="command-row",
        type_="button",
        attrs=@html.Attrs::build().role("menuitem"),
        on_click=emit(RunCommand(command)),
        [
          span(class="command-name", command),
          span(class="command-description", description),
        ],
      ),
    ])
  })
  div(
    class="command-menu",
    attrs=@html.Attrs::build().role("menu").aria_label("命令菜单"),
    [
      div(class="command-heading", "命令 · \{filtered.length()}"),
      if rows.length() == 0 {
        p(class="command-empty", "没有匹配的命令")
      } else {
        ul(rows)
      },
    ],
  )
}

///|

///|
fn group_sessions(
  sessions : Array[Session],
  filter : String,
) -> Array[(String, Array[Session])] {
  // Apply filter first
  let filtered = if filter.trim() == "" {
    sessions
  } else {
    let lower = filter.trim().to_lower()
    sessions.filter(fn(s) {
      s.title.to_lower().contains(lower) || s.detail.to_lower().contains(lower)
    })
  }
  if filtered.is_empty() {
    return []
  }
  // Group by position: newest sessions at the end of the array
  let len = filtered.length()
  let groups : Array[(String, Array[Session])] = []
  let today_start = if len >= 1 { len - 1 } else { 0 }
  let yesterday_start = if len >= 3 { len - 2 } else { 0 }
  // Split into groups
  if today_start < len {
    let today_items : Array[Session] = []
    for i = today_start; i < len; i = i + 1 {
      today_items.push(filtered[i])
    }
    groups.push(("今天", today_items))
  }
  if yesterday_start < today_start {
    let yesterday_items : Array[Session] = []
    for i = yesterday_start; i < today_start; i = i + 1 {
      yesterday_items.push(filtered[i])
    }
    groups.push(("昨天", yesterday_items))
  }
  if 0 < yesterday_start {
    let earlier_items : Array[Session] = []
    for i = 0; i < yesterday_start; i = i + 1 {
      earlier_items.push(filtered[i])
    }
    groups.push(("更早", earlier_items))
  }
  groups
}

///|
fn session_view(model : Model, emit : Emit[Msg]) -> Html {
  let workspace_modal = model.workspace.open && model.workspace_overlay
  let drawer_modal = model.sidebar_open && model.compact
  let sidebar_hidden = !model.sidebar_open || workspace_modal
  let base_sidebar_attrs = @html.Attrs::build()
    .aria_label("会话侧栏")
    .aria_hidden(if sidebar_hidden { "true" } else { "false" })
    .inert(sidebar_hidden)
  let sidebar_attrs = if drawer_modal {
    base_sidebar_attrs
    .role("dialog")
    .aria_modal("true")
    .on_keydown(event => {
      if event.key() == "Escape" {
        event.prevent_default()
        emit(ToggleSidebar)
      } else {
        @rabbita.none
      }
    })
  } else {
    base_sidebar_attrs
  }

  let sessions = if model.active_project >= model.projects.length() {
    []
  } else {
    model.projects[model.active_project].sessions
  }
  let groups = group_sessions(sessions, model.session_filter)
  let filter_empty = model.session_filter != "" && groups.is_empty()
  let session_rows : Array[Html] = []
  for group in groups {
    let items = group.1
    for session in items {
      let active = if model.active_project >= model.projects.length() {
        false
      } else {
        session.id == project_session_id(model.projects[model.active_project])
      }
      let class = if active { "session active" } else { "session" }
      session_rows.push(
        div(class="session-row", [
          button(
            class~,
            type_="button",
            attrs=@html.Attrs::build().aria_current(
              if active {
                "page"
              } else {
                "false"
              },
            ),
            on_click=emit(SelectSession(session.id)),
            [
              span(class="session-title", session.title),
              span(class="session-detail", session.detail),
            ],
          ),
          button(
            class="session-delete",
            type_="button",
            title="删除会话",
            attrs=@html.Attrs::build().aria_label("删除会话"),
            on_click=emit(DeleteSession(session.id)),
            [icon("x")],
          ),
        ]),
      )
    }
  }
  let other_project_rows : Array[Html] = []
  for index, project in model.projects {
    if index != model.active_project {
      other_project_rows.push(
        button(
          class="project-item",
          type_="button",
          on_click=emit(SelectProject(index)),
          [icon("folder"), span(class="project-item-name", project.name)],
        ),
      )
    }
  }

  let search_wrap_class = if model.search_open {
    "sidebar-search-wrap search-wrap-visible"
  } else {
    "sidebar-search-wrap search-wrap-hidden"
  }
  aside(class="sidebar", attrs=sidebar_attrs, [
    div(class="global-nav", [
      div(class="global-nav-brand", [
        span(class="brand-wordmark", "MoonSage"),
        span(class="brand-caption", "工作台"),
      ]),
      button(
        class="global-nav-item primary",
        type_="button",
        title="新对话",
        attrs=@html.Attrs::build().aria_label("新对话"),
        on_click=emit(NewSession),
        [icon("square-plus"), span("新对话")],
      ),
      button(
        class=if model.main_view is Scheduled {
          "global-nav-item active"
        } else {
          "global-nav-item"
        },
        type_="button",
        title="已安排",
        attrs=@html.Attrs::build().aria_label("已安排"),
        on_click=emit(SetMainView(Scheduled)),
        [icon("square"), span("已安排")],
      ),
      button(
        class="global-nav-item",
        type_="button",
        title="插件",
        attrs=@html.Attrs::build().aria_label("插件"),
        on_click=emit(ToggleBatch),
        [icon("sparkles"), span("插件")],
      ),
    ]),
    div(class="sidebar-head", [
      div(class="brand", [span(class="brand-wordmark", "项目")]),
      button(
        class="search-toggle",
        type_="button",
        title="搜索会话",
        attrs=@html.Attrs::build().aria_label("搜索会话"),
        on_click=emit(ToggleSearch),
        icon("search"),
      ),
    ]),
    div(class=search_wrap_class, [
      icon("search"),
      input(
        class="sidebar-search",
        value=model.session_filter,
        placeholder="搜索会话...",
        attrs=@html.Attrs::build().aria_label("搜索会话"),
        on_input=emit.map(value => SessionFilterChanged(value)),
      ),
    ]),
    if model.projects.is_empty() {
      div(class="project-list-empty", [
        span("尚未选择项目"),
        button(
          class="sidebar-workspace-pick",
          type_="button",
          on_click=emit(WorkspacePick),
          "选择目录",
        ),
      ])
    } else {
      nav(
        class="project-tree",
        attrs=@html.Attrs::build().aria_label("项目与会话"),
        [
          div(
            class="project-item active",
            attrs=@html.Attrs::build().aria_current("page"),
            [
              icon("folder"),
              button(
                class="project-item-name",
                type_="button",
                on_click=emit(SelectProject(model.active_project)),
                model.projects[model.active_project].name,
              ),
              span(class="project-item-actions", [
                button(
                  class="new-session-inline",
                  type_="button",
                  title="在此项目中新建对话",
                  attrs=@html.Attrs::build().aria_label(
                    "在此项目中新建对话",
                  ),
                  on_click=emit(NewSession),
                  icon("square-plus"),
                ),
              ]),
            ],
          ),
          if sessions.is_empty() {
            button(
              class="project-empty-session",
              type_="button",
              on_click=emit(NewSession),
              "在此项目中新建对话",
            )
          } else if filter_empty {
            div(class="project-empty-session", "无匹配会话")
          } else {
            div(
              class="project-session-list",
              attrs=@html.Attrs::build().aria_label("当前项目会话"),
              session_rows,
            )
          },
          div(class="other-project-list", other_project_rows),
        ],
      )
    },
    div(class="sidebar-footer", [
      div(class="sidebar-footer-theme", [
        button(
          class="theme-toggle",
          type_="button",
          title=if model.theme == "dark" {
            "切换浅色主题"
          } else {
            "切换暗色主题"
          },
          attrs=@html.Attrs::build()
            .aria_label(
              if model.theme == "dark" {
                "切换浅色主题"
              } else {
                "切换暗色主题"
              },
            )
            .aria_pressed(if model.theme == "dark" { "true" } else { "false" }),
          on_click=emit(ToggleTheme),
          if model.theme == "dark" {
            icon("sun")
          } else {
            icon("moon")
          },
        ),
      ]),
    ]),
  ])
}

///|
fn request_state_view(
  request : RequestState,
  active_session_id : String,
  emit : Emit[Msg],
) -> Html {
  match request {
    Idle => div(class="request-placeholder", "")
    Sending(req) =>
      if req.session_id != active_session_id {
        div(class="request-placeholder", "")
      } else {
        div(class="streaming-response", [
          if req.history_truncated {
            div(
              class="stream-note",
              "更早的对话因长度限制未包含在本次请求中。",
            )
          } else {
            div(class="prompt-placeholder", "")
          },
          if req.warning != "" {
            div(class="stream-note warning", req.warning)
          } else {
            div(class="prompt-placeholder", "")
          },
          if req.tools.is_empty() {
            div(class="prompt-placeholder", "")
          } else {
            div(
              class="tool-calls",
              [
                for tool in req.tools => tool_card_view(tool)
              ],
            )
          },
          if req.thinking_shown != "" {
            details(class="thinking-panel", [
              summary([
                icon("chevron-right"),
                span(class="thinking-label", "思考过程"),
              ]),
              div(class="thinking-body", req.thinking_shown),
            ])
          } else {
            div(class="prompt-placeholder", "")
          },
          if req.answer_shown == "" {
            div(class="streaming-status", [
              span(class="typing-dots", [span(""), span(""), span("")]),
              span(class="streaming-status-text", req.status),
              stop_button(emit),
            ])
          } else {
            div([
              message_view({ role: "assistant", text: req.answer_shown }),
              div(class="streaming-status", [
                span(class="topbar-dot busy", ""),
                span(class="streaming-status-text", req.status),
                stop_button(emit),
              ]),
            ])
          },
        ])
      }
    Failed(_, reason) =>
      div(class="request-state failed", [
        icon("circle-alert"),
        div(class="request-copy", [
          span(class="request-title", "请求失败"),
          p(reason),
        ]),
        button(class="retry-button", on_click=emit(Retry), [
          icon("rotate-ccw"),
          span("重试"),
        ]),
      ])
  }
}

///|
fn request_label(request : RequestState) -> String {
  match request {
    Idle => "就绪"
    Sending(_) => "生成中"
    Failed(_, _) => "请求失败"
  }
}

///|
fn permission_label(permission : String) -> String {
  match permission {
    "read-only" => "只读"
    "full-auto" => "完全访问"
    _ => "受控写入"
  }
}

///|
fn request_dot_class(request : RequestState) -> String {
  match request {
    Idle => "topbar-dot"
    Sending(_) => "topbar-dot busy"
    Failed(_, _) => "topbar-dot error"
  }
}

///|
fn app() -> Val[Html] {
  let (model, emit) = @rabbita.create_state_with_init(
    init=fn(emit) { (initial_model(), load_workspace_registry(emit)) },
    update~,
    subscriptions=(_, emit) => {
      @sub.on_resize(viewport => emit(ViewportChanged(viewport.width)))
    },
  )
  model.view(model => {
    if model.batch.open {
      return batch_view(model.batch, model.theme, emit)
    }
    let active = if model.active_project < model.projects.length() {
      let p = model.projects[model.active_project]
      match project_session(p) {
        Some(session) => session
        None => { id: "", title: "MoonSage", detail: "就绪", messages: [] }
      }
    } else {
      { id: "", title: "MoonSage", detail: "就绪", messages: [] }
    }
    let content : Array[Html] = active.messages.map(message_view)
    let shell_class = if model.sidebar_open {
      "shell sidebar-open"
    } else {
      "shell sidebar-closed"
    }
    let shell_class = if model.workspace.open {
      shell_class + " workspace-open"
    } else {
      shell_class
    }
    let sending = model.request is Sending(_)
    let workspace_modal = model.workspace.open && model.workspace_overlay
    let sidebar_modal = model.sidebar_open && model.compact
    let main_hidden = workspace_modal || sidebar_modal
    div(
      class=shell_class,
      attrs=@html.Attrs::build().data_set("theme", model.theme),
      [
        session_view(model, emit),
        if model.sidebar_open {
          button(
            class="sidebar-scrim",
            title="关闭侧栏",
            attrs=@html.Attrs::build()
              .aria_label("关闭侧栏")
              .aria_hidden(if workspace_modal { "true" } else { "false" })
              .inert(workspace_modal),
            on_click=emit(ToggleSidebar),
            "",
          )
        } else {
          div(class="sidebar-placeholder", "")
        },
        main_(
          class="main-panel",
          attrs=@html.Attrs::build()
            .aria_hidden(if main_hidden { "true" } else { "false" })
            .inert(main_hidden),
          [
            header(class="topbar", [
              button(
                class="icon-button",
                type_="button",
                title="切换侧栏",
                attrs=@html.Attrs::build()
                  .aria_label("切换侧栏")
                  .aria_pressed(
                    if model.sidebar_open {
                      "true"
                    } else {
                      "false"
                    },
                  ),
                on_click=emit(ToggleSidebar),
                icon("menu"),
              ),
              button(
                class="workspace-toggle",
                type_="button",
                title="切换工作区",
                attrs=@html.Attrs::build()
                  .aria_label("切换工作区")
                  .aria_pressed(
                    if model.workspace.open {
                      "true"
                    } else {
                      "false"
                    },
                  ),
                on_click=emit(ToggleWorkspace),
                icon("folder"),
              ),
              button(
                class="topbar-location",
                type_="button",
                title="打开位置",
                attrs=@html.Attrs::build().aria_label("打开位置"),
                on_click=emit(WorkspacePick),
                [icon("folder-open"), span("打开位置")],
              ),
              div(class="conversation-heading", [
                h1(active.title),
                span(
                  class="conversation-meta",
                  if model.workspace.name == "" {
                    "MoonSage · \{active.detail}"
                  } else {
                    "工作区 · \{model.workspace.name} · \{active.detail}"
                  },
                ),
              ]),
              div(
                class="runtime-info",
                attrs=@html.Attrs::build().role("status").aria_live("polite"),
                [
                  span(class=request_dot_class(model.request), ""),
                  span(request_label(model.request)),
                ],
              ),
            ]),
            section(
              class="message-scroll",
              attrs=@html.Attrs::build().aria_label("对话内容"),
              [
                div(class="message-column", [
                  if model.main_view is Scheduled {
                    div(class="scheduled-empty", [
                      div(class="empty-mark", [icon("square")]),
                      h1("已安排"),
                      p("当前还没有已安排的任务。"),
                    ])
                  } else if content.length() == 0 {
                    div(class="empty-state", [
                      div(class="empty-mark", [icon("file-code-2")]),
                      h1("开始新的对话"),
                      p("描述任务，或输入 / 查看命令。"),
                    ])
                  } else {
                    div(content)
                  },
                  if active.messages.length() == 2 &&
                    model.active_project < model.projects.length() &&
                    project_session_index(model.projects[model.active_project]) ==
                    0 {
                    prompt_suggestions(emit)
                  } else {
                    div(class="prompt-placeholder", "")
                  },
                  request_state_view(model.request, active.id, emit),
                ]),
              ],
            ),
            section(class="composer-area", [
              if model.command_open && !sending {
                command_menu(model.draft, emit)
              } else {
                div(class="menu-placeholder", "")
              },
              form(
                class="composer",
                attrs=@html.Attrs::build().aria_label("发送消息"),
                on_submit=emit(Submit),
                [
                  button(
                    class="composer-tool",
                    type_="button",
                    title="添加上下文",
                    attrs=@html.Attrs::build().aria_label("添加上下文"),
                    on_click=emit(
                      UsePrompt("请先了解当前项目上下文"),
                    ),
                    icon("paperclip"),
                  ),
                  textarea(
                    class="composer-input",
                    value=model.draft,
                    rows=1,
                    placeholder="输入消息，或输入 / 查看命令",
                    autofocus=true,
                    disabled=sending,
                    attrs=@html.Attrs::build()
                      .aria_label("消息")
                      .on_keydown(event => {
                        if event.key() == "Enter" &&
                          !event.shift_key() &&
                          !event.is_composing() {
                          event.prevent_default()
                          emit(Submit)
                        } else {
                          @rabbita.none
                        }
                      }),
                    on_input=emit.map(value => DraftChanged(value)),
                    "",
                  ),
                  div(class="composer-permission-wrap", [
                    button(
                      class="composer-permission",
                      type_="button",
                      title="选择 Agent 权限",
                      attrs=@html.Attrs::build().aria_label(
                        "选择 Agent 权限",
                      ),
                      on_click=emit(TogglePermissionMenu),
                      [
                        span(class="permission-dot", ""),
                        span(permission_label(model.permission)),
                        icon("chevron-down"),
                      ],
                    ),
                    if model.permission_menu_open {
                      div(class="permission-menu", [
                        button(
                          class=if model.permission == "read-only" {
                            "permission-option active"
                          } else {
                            "permission-option"
                          },
                          type_="button",
                          on_click=emit(PermissionChanged("read-only")),
                          [
                            span("只读"),
                            span(
                              class="permission-option-meta",
                              "仅查看文件",
                            ),
                          ],
                        ),
                        button(
                          class=if model.permission == "controlled-write" {
                            "permission-option active"
                          } else {
                            "permission-option"
                          },
                          type_="button",
                          on_click=emit(PermissionChanged("controlled-write")),
                          [
                            span("受控写入"),
                            span(class="permission-option-meta", "需要确认"),
                          ],
                        ),
                        button(
                          class=if model.permission == "full-auto" {
                            "permission-option active"
                          } else {
                            "permission-option"
                          },
                          type_="button",
                          on_click=emit(PermissionChanged("full-auto")),
                          [
                            span("完全访问"),
                            span(class="permission-option-meta", "自动执行"),
                          ],
                        ),
                      ])
                    } else {
                      div(class="permission-menu-placeholder", "")
                    },
                  ]),
                  button(
                    class="send-button",
                    type_="submit",
                    title="发送消息",
                    attrs=@html.Attrs::build().aria_label("发送消息"),
                    disabled=sending || model.draft.trim().is_empty(),
                    if sending {
                      icon("loader-circle")
                    } else {
                      icon("arrow-up")
                    },
                  ),
                ],
              ),
              div(
                class="composer-hint",
                "MoonSage 可能会出错，请核对重要信息",
              ),
            ]),
          ],
        ),
        if model.workspace.open {
          workspace_view(model.workspace, workspace_modal, emit)
        } else {
          div(class="workspace-placeholder", "")
        },
      ],
    )
  })
}

///|
fn main {
  @rabbita.new(app).mount("app")
}
