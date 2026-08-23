///|
fn test_request(id : Int, session_id : String, prompt : String) -> Request {
  {
    id,
    session_id,
    prompt,
    status: "运行中",
    answer_buf: [],
    answer_shown: "",
    thinking_buf: [],
    thinking_shown: "",
    flush_pending: false,
    tools: [],
    warning: "",
    history_truncated: false,
  }
}

///|
fn test_model(
  sessions : Array[Session],
  active : Int,
  request : RequestState,
) -> Model {
  {
    draft: "",
    projects: [
      {
        id: "project-test",
        name: "Test",
        path: "/test",
        sessions,
        active_session: active,
      },
    ],
    active_project: 0,
    request,
    command_open: false,
    sidebar_open: true,
    search_open: false,
    theme: "light",
    compact: false,
    workspace_overlay: false,
    workspace: initial_workspace(),
    batch: initial_batch(),
    next_id: 100,
    session_filter: "",
    permission: "controlled-write",
    permission_menu_open: false,
    panel_open: true,
    right_tab: "session",
    changes_open: false,
    git_section_open: true,
    projects_section_open: true,
    projects_collapsed: false,
    open_menu: "",
    rename_target: "",
    rename_draft: "",
    confirm_target: "",
  }
}

///|
test "project switching selects a real project" {
  let model = {
    ..test_model([], 0, Idle),
    projects: [
      { id: "one", name: "One", path: "/one", sessions: [], active_session: 0 },
      { id: "two", name: "Two", path: "/two", sessions: [], active_session: 0 },
    ],
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, SelectProject(1), emit)
  assert_eq(next.active_project, 1)
}

///|
test "clicking the active project toggles collapse" {
  let model = {
    ..test_model([], 0, Idle),
    projects: [
      { id: "one", name: "One", path: "/one", sessions: [], active_session: 0 },
      { id: "two", name: "Two", path: "/two", sessions: [], active_session: 0 },
    ],
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (collapsed, _) = update(model, SelectProject(0), emit)
  assert_eq(collapsed.active_project, 0)
  assert_eq(collapsed.projects_collapsed, true)
  let (expanded, _) = update(collapsed, SelectProject(0), emit)
  assert_eq(expanded.projects_collapsed, false)
}

///|
test "project switching restores the target project's active session" {
  let model = {
    ..test_model([], 0, Idle),
    projects: [
      {
        id: "one",
        name: "One",
        path: "/one",
        sessions: [
          { id: "one-a", title: "A", detail: "", messages: [] },
          { id: "one-b", title: "B", detail: "", messages: [] },
        ],
        active_session: 1,
      },
      {
        id: "two",
        name: "Two",
        path: "/two",
        sessions: [{ id: "two-a", title: "C", detail: "", messages: [] }],
        active_session: 0,
      },
    ],
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (on_two, _) = update(model, SelectProject(1), emit)
  assert_eq(on_two.active_project, 1)
  assert_eq(
    on_two.projects[1].sessions[on_two.projects[1].active_session].id,
    "two-a",
  )
  assert_eq(on_two.workspace.id, "two")
  assert_eq(on_two.workspace.session_id, "two-a")
  let (back_one, _) = update(on_two, SelectProject(0), emit)
  assert_eq(back_one.active_project, 0)
  assert_eq(
    back_one.projects[0].sessions[back_one.projects[0].active_session].id,
    "one-b",
  )
  assert_eq(back_one.workspace.id, "one")
  assert_eq(back_one.workspace.session_id, "one-b")
}

///|
test "new and deleted sessions stay within the active project" {
  let sessions = [{ id: "one", title: "One", detail: "", messages: [] }]
  let model = {
    ..test_model(sessions, 0, Idle),
    projects: [
      { id: "one", name: "One", path: "/one", sessions, active_session: 0 },
      {
        id: "two",
        name: "Two",
        path: "/two",
        sessions: [{ id: "two", title: "Two", detail: "", messages: [] }],
        active_session: 0,
      },
    ],
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (created, _) = update(model, NewSession, emit)
  assert_eq(created.projects[0].sessions.length(), 2)
  assert_eq(created.projects[1].sessions.length(), 1)
  let (deleted, _) = delete_session(created, "one")
  assert_eq(deleted.projects[0].sessions.length(), 1)
  assert_eq(deleted.projects[1].sessions.length(), 1)
}

///|
test "new session does nothing when no projects" {
  let model = { ..test_model([], 0, Idle), projects: [] }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, NewSession, emit)
  assert_eq(next.projects.length(), 0)
}

///|
test "new session creates the current workspace project before appending" {
  let model = {
    ..test_model([], 0, Idle),
    projects: [],
    workspace: {
      ..initial_workspace(),
      id: "workspace-qbot",
      name: "qbot",
      root: "/projects/qbot",
    },
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, NewSession, emit)
  assert_eq(next.projects.length(), 1)
  assert_eq(next.projects[0].id, "workspace-qbot")
  assert_eq(next.projects[0].sessions.length(), 1)
  assert_eq(next.workspace.session_id, next.projects[0].sessions[0].id)
}

///|
test "new session creates session in active project" {
  let model = test_model([], 0, Idle)
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, NewSession, emit)
  assert_eq(next.projects[0].sessions.length(), 1)
  assert_eq(next.projects[0].active_session, 0)
}

///|
test "new session skips every persisted session id" {
  let model = {
    ..test_model(
      [
        { id: "session-2", title: "Old", detail: "", messages: [] },
        { id: "session-3", title: "Other", detail: "", messages: [] },
      ],
      0,
      Idle,
    ),
    next_id: 2,
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, NewSession, emit)
  assert_eq(next.projects[0].sessions.length(), 3)
  assert_eq(next.projects[0].sessions[2].id, "session-4")
  assert_eq(next.projects[0].sessions[0].title, "Old")
}

///|
test "new session jumps to an existing empty 新对话 instead of duplicating" {
  let sessions = [
    { id: "session-1", title: "新对话", detail: "", messages: [] },
    { id: "session-2", title: "Old", detail: "", messages: [] },
  ]
  let model = test_model(sessions, 1, Idle)
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, NewSession, emit)
  assert_eq(next.projects[0].sessions.length(), 2)
  assert_eq(next.projects[0].active_session, 0)
  assert_eq(next.workspace.session_id, "session-1")
}

///|
test "workspace sync creates a project without creating a conversation" {
  let model = { ..test_model([], 0, Idle), projects: [] }
  let workspace = {
    ..initial_workspace(),
    id: "workspace-new",
    name: "New",
    root: "/new",
  }
  let (next, _) = sync_project_on_pick(model, workspace, @rabbita.none)
  assert_eq(next.projects.length(), 1)
  assert_true(next.projects[0].sessions.is_empty())
  assert_eq(next.workspace.session_id, "")
}

///|
test "duplicate persisted session ids are repaired without losing conversations" {
  let projects : Array[Project] = [
    {
      id: "one",
      name: "One",
      path: "/one",
      sessions: [
        { id: "session-2", title: "First", detail: "", messages: [] },
        { id: "session-2", title: "Second", detail: "", messages: [] },
      ],
      active_session: 1,
    },
  ]
  let normalized = normalize_session_ids(projects)
  assert_eq(normalized[0].sessions.length(), 2)
  assert_eq(normalized[0].sessions[0].id, "session-2")
  assert_eq(normalized[0].sessions[1].id, "session-3")
  assert_eq(normalized[0].sessions[0].title, "First")
  assert_eq(normalized[0].sessions[1].title, "Second")
}

///|
test "filtered session actions use the original session id" {
  let sessions = [
    { id: "a", title: "Alpha", detail: "", messages: [] },
    { id: "b", title: "Needle", detail: "", messages: [] },
    { id: "c", title: "Charlie", detail: "", messages: [] },
  ]
  let filtered = filtered_sessions(sessions, "needle")
  assert_eq(filtered.length(), 1)
  assert_eq(filtered[0].id, "b")
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let model = test_model(sessions, 0, Idle)
  let (selected, _) = update(model, SelectSession(filtered[0].id), emit)
  assert_eq(project_session_id(selected.projects[0]), "b")
  let (deleted, _) = delete_session(model, filtered[0].id)
  assert_eq(deleted.projects[0].sessions.length(), 2)
  assert_eq(deleted.projects[0].sessions[0].id, "a")
  assert_eq(deleted.projects[0].sessions[1].id, "c")
}

///|
test "session list is flattened newest-first without dropping" {
  let sessions = [
    { id: "a", title: "A", detail: "", messages: [] },
    { id: "b", title: "B", detail: "", messages: [] },
    { id: "c", title: "C", detail: "", messages: [] },
  ]
  let one = filtered_sessions([sessions[0]], "")
  assert_eq(one.map(session => session.id), ["a"])
  let two = filtered_sessions([sessions[0], sessions[1]], "")
  assert_eq(two.map(session => session.id), ["b", "a"])
  let three = filtered_sessions(sessions, "")
  assert_eq(three.map(session => session.id), ["c", "b", "a"])
}

///|
test "deleting an inactive session preserves the logical active session" {
  let sessions = [
    { id: "a", title: "A", detail: "", messages: [] },
    { id: "b", title: "B", detail: "", messages: [] },
    { id: "c", title: "C", detail: "", messages: [] },
  ]
  let (before, _) = delete_session(test_model(sessions, 1, Idle), "a")
  assert_eq(project_session_id(before.projects[0]), "b")
  assert_eq(before.projects[0].active_session, 0)
  let (after, _) = delete_session(test_model(sessions, 1, Idle), "c")
  assert_eq(project_session_id(after.projects[0]), "b")
  assert_eq(after.projects[0].active_session, 1)
}

///|
test "deleting the active session selects its nearest remaining neighbor" {
  let sessions = [
    { id: "a", title: "A", detail: "", messages: [] },
    { id: "b", title: "B", detail: "", messages: [] },
    { id: "c", title: "C", detail: "", messages: [] },
  ]
  let (middle, _) = delete_session(test_model(sessions, 1, Idle), "b")
  assert_eq(project_session_id(middle.projects[0]), "c")
  assert_eq(middle.workspace.session_id, "c")
  let (last, _) = delete_session(test_model(sessions, 2, Idle), "c")
  assert_eq(project_session_id(last.projects[0]), "b")
  assert_eq(last.workspace.session_id, "b")
  let (empty, _) = delete_session(test_model([sessions[0]], 0, Idle), "a")
  assert_true(empty.projects[0].sessions.is_empty())
  assert_eq(empty.workspace.session_id, "")
}

///|
test "new session is appended once and clears the active search" {
  let sessions = [{ id: "old", title: "Old", detail: "", messages: [] }]
  let model = {
    ..test_model(sessions, 0, Idle),
    search_open: true,
    session_filter: "does-not-match",
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (next, _) = update(model, NewSession, emit)
  assert_eq(next.projects[0].sessions.length(), 2)
  assert_eq(next.projects[0].sessions[0].id, "old")
  assert_eq(next.projects[0].active_session, 1)
  assert_eq(next.workspace.session_id, next.projects[0].sessions[1].id)
  assert_false(next.search_open)
  assert_eq(next.session_filter, "")
}

///|
test "deleting the request session clears its agent state" {
  let sessions = [
    { id: "origin", title: "Origin", detail: "", messages: [] },
    { id: "other", title: "Other", detail: "", messages: [] },
  ]
  let sending = test_model(
    sessions,
    1,
    Sending(test_request(7, "origin", "hi")),
  )
  let (after_sending, _) = delete_session(sending, "origin")
  assert_true(after_sending.request is Idle)
  let failed = test_model(
    sessions,
    1,
    Failed(test_request(8, "origin", "hi"), "failed"),
  )
  let (after_failed, _) = delete_session(failed, "origin")
  assert_true(after_failed.request is Idle)
}

///|
test "theme values normalize and toggle" {
  assert_eq(normalize_theme(""), "light")
  assert_eq(normalize_theme("system"), "light")
  assert_eq(normalize_theme("dark"), "dark")
  assert_eq(opposite_theme("light"), "dark")
  assert_eq(opposite_theme("dark"), "light")
}

///|
fn with_viewport_width(model : Model, width : Int) -> Model {
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  update(model, ViewportChanged(width), emit).0
}

///|
test "viewport changes only flip layout at the compact boundary" {
  let desktop = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Idle,
  )
  let compact = with_viewport_width(desktop, 760)
  assert_true(compact.compact)
  assert_true(compact.workspace_overlay)
  assert_false(compact.sidebar_open)
  let still_compact = with_viewport_width(
    { ..compact, sidebar_open: true },
    600,
  )
  assert_true(still_compact.sidebar_open)
  let back_desktop = with_viewport_width(still_compact, 761)
  assert_false(back_desktop.compact)
  assert_true(back_desktop.workspace_overlay)
  assert_true(back_desktop.sidebar_open)
  let wide_workspace = with_viewport_width(back_desktop, 1041)
  assert_false(wide_workspace.workspace_overlay)
  assert_true(wide_workspace.sidebar_open)
}

///|
test "permission selection updates state" {
  let model = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Idle,
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (menu, _) = update(model, TogglePermissionMenu, emit)
  assert_true(menu.permission_menu_open)
  let (read_only, _) = update(menu, PermissionChanged("read-only"), emit)
  assert_eq(read_only.permission, "read-only")
  assert_false(read_only.permission_menu_open)
}

///|
#warnings("-alert_unstable")
test "session view exposes navigation state" {
  let model = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Idle,
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let session_html = @rabbita.render_to_string(fn() {
    Val::constant(session_view(model, emit))
  })
  assert_true(session_html.contains("<aside"))
  assert_true(session_html.contains("aria-label=\"当前项目会话\""))
  assert_true(session_html.contains("aria-current=\"page\""))
  assert_true(session_html.contains("搜索会话"))
}

///|
test "async replies stay with their originating session" {
  let model : Model = test_model(
    [
      { id: "origin", title: "Origin", detail: "", messages: [] },
      { id: "active", title: "Active", detail: "", messages: [] },
    ],
    1,
    Idle,
  )
  let updated = append_session_message(model, "origin", {
    role: "assistant",
    text: "origin reply",
  })
  assert_eq(updated.projects[0].active_session, 1)
  let origin_messages = updated.projects[0].sessions[0].messages
  assert_eq(origin_messages[origin_messages.length() - 1].text, "origin reply")
  assert_true(
    !updated.projects[0].sessions[1].messages.any(fn(message) {
      message.text == "origin reply"
    }),
  )
}

///|
test "stream events only update their originating request" {
  let request = test_request(7, "origin", "question")
  let model : Model = test_model(
    [
      { id: "origin", title: "Origin", detail: "", messages: [] },
      { id: "active", title: "Active", detail: "", messages: [] },
    ],
    1,
    Sending(request),
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (streamed, _) = update(model, AgentDelta(7, " second"), emit)
  guard streamed.request is Sending(after) else { fail("expected sending") }
  assert_eq(after.answer_buf, [" second"])
  assert_eq(after.answer_shown, "")
  let (unchanged, _) = update(streamed, AgentDelta(99, "wrong"), emit)
  assert_true(unchanged == streamed)
  let (failed, _) = update(streamed, AgentFailed(99, "stale failure"), emit)
  assert_true(failed == streamed)
}

///|
test "AgentFlush commits buffered deltas once" {
  let request = {
    ..test_request(3, "s", "p"),
    flush_pending: true,
    answer_buf: ["a", "b"],
  }
  let model : Model = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Sending(request),
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (flushed, _) = update(model, AgentFlush(3), emit)
  guard flushed.request is Sending(after) else { fail("expected sending") }
  assert_eq(after.answer_shown, "ab")
  assert_eq(after.answer_buf, [])
  assert_false(after.flush_pending)
}

///|
test "tool calls start running and finish with their result" {
  let model : Model = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Sending(test_request(1, "s", "p")),
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (started, _) = update(
    model,
    AgentToolStarted(1, "c1", "search_modules", "{\"query\":\"http\"}", 2),
    emit,
  )
  guard started.request is Sending(with_tool) else { fail("expected sending") }
  assert_eq(with_tool.tools.length(), 1)
  assert_eq(with_tool.tools[0].status, "running")
  let (done, _) = update(started, AgentToolFinished(1, "c1", "ok", "[]"), emit)
  guard done.request is Sending(finished_tools) else {
    fail("expected sending")
  }
  assert_eq(finished_tools.tools[0].status, "ok")
  assert_eq(finished_tools.tools[0].result, "[]")
}

///|
test "Agent responses prefer canonical protocol events" {
  assert_eq(
    decode_agent_event(
      "{\"type\":\"started\",\"permission\":\"controlled-write\"}",
    ),
    Started("controlled-write"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"final_delta\",\"text\":\"真实回答\"}"),
    Delta("真实回答"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"final_started\"}"),
    Status("正在组织回答"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"status\",\"message\":\"正在搜索\"}"),
    Status("正在搜索"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"error\",\"message\":\"missing key\"}"),
    StreamError("missing key"),
  )
  assert_eq(
    decode_agent_event(
      "{\"type\":\"tool_started\",\"call_id\":\"c1\",\"name\":\"search_modules\",\"arguments\":\"{}\",\"round\":1}",
    ),
    ToolStarted("c1", "search_modules", "{}", 1),
  )
  assert_eq(
    decode_agent_event(
      "{\"type\":\"tool_finished\",\"call_id\":\"c1\",\"name\":\"search_modules\",\"status\":\"ok\",\"result\":\"[]\",\"round\":1}",
    ),
    ToolFinished("c1", "ok", "[]", 1),
  )
  assert_eq(
    decode_agent_event(
      "{\"type\":\"retrying\",\"attempt\":2,\"reason\":\"429\"}",
    ),
    Retry(2, "429"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"warning\",\"message\":\"budget\"}"),
    Warning("budget"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"thinking_delta\",\"text\":\"考虑中\"}"),
    Thinking("考虑中"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"meta\",\"history_truncated\":true}"),
    Meta(true),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"paused\",\"reason\":\"等待批准\"}"),
    Paused("等待批准"),
  )
  assert_eq(decode_agent_event("{\"type\":\"completed\"}"), Completed)
  assert_eq(
    decode_agent_event("{\"type\":\"failed\",\"message\":\"写入被拒绝\"}"),
    StreamError("写入被拒绝"),
  )
  assert_true(decode_agent_event("not json") is Ignored)
}

///|
test "agent workspace requests carry session and execution mode" {
  guard agent_request_body(
      "session-7",
      [{ role: "user", text: "inspect" }],
      "workspace-12345678",
      "local",
      "read-only",
    )
    is Object(fields) else {
    fail("expected request object")
  }
  assert_true(fields.get("session_id") is Some(String("session-7")))
  assert_true(fields.get("workspace_id") is Some(String("workspace-12345678")))
  assert_true(fields.get("workspace_mode") is Some(String("local")))
  assert_true(fields.get("permission") is Some(String("read-only")))
}

///|
test "Agent responses accept legacy browser aliases" {
  assert_eq(
    decode_agent_event("{\"type\":\"delta\",\"text\":\"旧回答\"}"),
    Delta("旧回答"),
  )
  assert_eq(
    decode_agent_event("{\"type\":\"thinking\",\"text\":\"旧推理\"}"),
    Thinking("旧推理"),
  )
  assert_eq(
    decode_agent_event(
      "{\"type\":\"retry\",\"attempt\":3,\"reason\":\"旧重试\"}",
    ),
    Retry(3, "旧重试"),
  )
  assert_eq(
    decode_agent_event(
      "{\"type\":\"tool_started\",\"id\":\"old-id\",\"name\":\"search_modules\",\"arguments\":\"{}\",\"round\":1}",
    ),
    ToolStarted("old-id", "search_modules", "{}", 1),
  )
}

///|
test "session title comes from the first user prompt" {
  let model : Model = test_model(
    [{ id: "session-1", title: "新对话", detail: "", messages: [] }],
    0,
    Idle,
  )
  let titled = with_title_for_first_prompt(
    model, "帮我找一个 JSON 解析库并比较它们的性能",
  )
  assert_eq(
    titled.projects[0].sessions[0].title,
    "帮我找一个 JSON 解析库并比较它们的性能",
  )
  let kept = with_title_for_first_prompt(titled, "第二个问题")
  assert_eq(
    kept.projects[0].sessions[0].title,
    "帮我找一个 JSON 解析库并比较它们的性能",
  )
  let long_prompt = "这是一个非常非常长的提示词用来验证超过二十四个字符之后标题会被截断并加上省略号"
  let truncated = with_title_for_first_prompt(model, long_prompt)
  assert_eq(
    truncated.projects[0].sessions[0].title,
    "这是一个非常非常长的提示词用来验证超过二十四个字…",
  )
}

///|
test "cancel commits the partial answer and returns to Idle" {
  let request = { ..test_request(4, "s", "p"), answer_shown: "第一段" }
  let model : Model = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Sending(request),
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (stopped, _) = update(model, CancelRequest, emit)
  assert_true(stopped.request is Idle)
  assert_eq(stopped.projects[0].sessions[0].messages.length(), 1)
  assert_eq(stopped.projects[0].sessions[0].messages[0].text, "第一段")
}

///|
test "retry starts a fresh request with a new id" {
  let request = test_request(2, "s", "p")
  let model : Model = test_model(
    [{ id: "s", title: "S", detail: "", messages: [] }],
    0,
    Failed(request, "超时"),
  )
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let (retried, _) = update(model, Retry, emit)
  guard retried.request is Sending(fresh) else { fail("expected sending") }
  assert_eq(fresh.id, 100)
  assert_eq(fresh.session_id, "s")
  assert_eq(fresh.prompt, "p")
  assert_eq(retried.next_id, 101)
}

///|
#warnings("-alert_unstable")
test "Markdown renders common syntax and removes unsafe HTML" {
  let rendered = @rabbita.render_to_string(fn() {
    Val::constant(
      markdown_view(
        "## 标题\n\n**粗体**、`code` 和 [链接](https://example.com)\n\n1. 第一项\n2. 第二项\n\n```moonbit\nlet first = 1\nlet second = 2\n```\n\n<script>alert(1)</script>",
      ),
    )
  })
  assert_true(rendered.contains("<h2>标题</h2>"))
  assert_true(rendered.contains("<strong>粗体</strong>"))
  assert_true(rendered.contains("<code>code</code>"))
  assert_true(rendered.contains("<ol start=\"1\">"))
  assert_true(rendered.contains("let first = 1\nlet second = 2\n"))
  assert_true(rendered.contains("href=\"https://example.com\""))
  assert_true(!rendered.contains("<script>"))
}

///|
#warnings("-alert_unstable")
test "Markdown recovers strong emphasis missed at text boundaries" {
  let rendered = @rabbita.render_to_string(fn() {
    Val::constant(
      markdown_view(
        "正文**重点**正文\n\n**状态：**正常\n\n** 带空格的重点 **\n\n****双层强调****\n\n\\**转义星号**\n\n`**代码保持原样**`",
      ),
    )
  })
  assert_true(rendered.contains("正文<strong>重点</strong>正文"))
  assert_true(rendered.contains("<strong>状态：</strong>正常"))
  assert_true(rendered.contains("<strong> 带空格的重点 </strong>"))
  assert_true(
    rendered.contains("<strong><strong>双层强调</strong></strong>"),
  )
  assert_true(rendered.contains("*<em>转义星号</em>"))
  assert_true(!rendered.contains("<strong>转义星号</strong>"))
  assert_true(rendered.contains("<code>**代码保持原样**</code>"))
}

///|
#warnings("-alert_unstable")
test "Markdown keeps empty star runs without hiding later emphasis" {
  let rendered = @rabbita.render_to_string(fn() {
    Val::constant(
      markdown_view(
        "****\n\n前缀****后缀\n\n**** 保留，后面 **重点**\n\n**第一** 和 **第二**\n\n结尾 **",
      ),
    )
  })
  assert_true(rendered.contains("<hr>"))
  assert_true(rendered.contains("前缀****后缀"))
  assert_true(rendered.contains("**** 保留，后面 <strong>重点</strong>"))
  assert_true(
    rendered.contains("<strong>第一</strong> 和 <strong>第二</strong>"),
  )
  assert_true(rendered.contains("结尾 **"))
}

///|
#warnings("-alert_unstable")
test "Markdown renders tables, thematic breaks, and break types" {
  let rendered = @rabbita.render_to_string(fn() {
    Val::constant(
      markdown_view(
        "| 名称 | 状态 |\n| --- | --- |\n| Markdown | 正常 |\n\n****\n\n软\n换行\n\n硬换行  \n保留",
      ),
    )
  })
  assert_true(rendered.contains("<table>"))
  assert_true(rendered.contains("<th>名称</th>"))
  assert_true(rendered.contains("<td>正常</td>"))
  assert_true(rendered.contains("<hr>"))
  assert_true(rendered.contains("<p>软 换行</p>"))
  assert_true(rendered.contains("硬换行<br>保留"))
}

///|
test "workspace decodes registry, pick, and git status" {
  assert_eq(
    decode_workspace_registry(
      "{\"workspaces\":[{\"id\":\"workspace-1\",\"name\":\"demo\"}]}",
    ),
    Some(("workspace-1", "demo")),
  )
  let entries = decode_workspace_entries(
    "{\"workspaces\":[{\"id\":\"workspace-1\",\"name\":\"demo\",\"kind\":\"worktree\",\"managed\":true,\"lifecycle\":\"temporary\",\"status\":\"busy\",\"revision\":\"registry-rev\",\"source_id\":\"local-12345678\"}]}",
  )
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].kind, "worktree")
  assert_eq(entries[0].mode, "managed")
  assert_eq(entries[0].lifecycle, "temporary")
  assert_eq(entries[0].status, "busy")
  assert_eq(entries[0].revision, "registry-rev")
  assert_eq(entries[0].source_id, "local-12345678")
  assert_eq(
    decode_workspace_pick(
      "{\"workspace\":{\"id\":\"workspace-2\",\"name\":\"local\"}}",
    ),
    Some(("workspace-2", "local")),
  )
  assert_true(workspace_pick_cancelled("{\"cancelled\":true}"))
  let workspace = { ..initial_workspace(), revision: "old-workspace-revision" }
  guard apply_workspace_status(
      workspace, "{\"branch\":\"codex/workspace\",\"revision\":\"workspace-revision\",\"changes\":[{\"path\":\"main.mbt\",\"index\":\"M\",\"worktree\":\" \",\"staged\":true,\"unstaged\":false,\"untracked\":false}]}",
    )
    is Some(updated) else {
    fail("expected workspace status")
  }
  assert_eq(updated.branch, "codex/workspace")
  assert_eq(updated.revision, "workspace-revision")
  assert_eq(updated.changes.length(), 1)
  assert_true(updated.changes[0].staged)
}

///|
test "workspace accepts an empty registry" {
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let existing = {
    ..initial_workspace(),
    id: "workspace-old",
    name: "Old",
    revision: "workspace-revision",
  }
  guard workspace_update(
      existing,
      WorkspaceRegistryReceived("{\"workspaces\":[]}"),
      emit,
    )
    is Some((cleared, _)) else {
    fail("expected registry update")
  }
  assert_eq(cleared.id, "")
  assert_true(cleared.entries.is_empty())
  assert_eq(cleared.error, "")
}

///|
test "batch API records decode counters, modules, and validation evidence" {
  let source =
    #|{"batches":[{"id":"batch-1","mode":"batch-audit","status":"running","created_at":"2026-08-17T00:00:00Z","counters":{"total":4,"created":1,"no_changes":1,"failed":1,"queued":1},"items":[{"key":"moonbitlang--demo","modules":["moonbitlang/demo","moonbitlang/demo-extra"],"repository":"https://github.com/moonbitlang/demo","status":"failed","attempts":2,"validation":{"check_passed":true,"build_passed":true,"test_passed":false,"test_output":"one test failed"},"diff_summary":"2 files changed","error":"test failed"}]}]}
  guard decode_batch_list(source) is Some(batches) else {
    fail("expected batch list")
  }
  assert_eq(batches.length(), 1)
  assert_eq(batches[0].total, 4)
  assert_eq(batches[0].completed, 3)
  assert_eq(batches[0].failed, 1)
  assert_eq(batches[0].created_prs, 1)
  guard @json.parse(source) is Object(root) else { fail("expected object") }
  guard root.get("batches") is Some(Array(values)) else {
    fail("expected values")
  }
  guard decode_batch_record(values[0]) is Some(detail) else {
    fail("expected detail")
  }
  assert_eq(detail.items.length(), 1)
  assert_eq(
    detail.items[0].module_name,
    "moonbitlang/demo, moonbitlang/demo-extra",
  )
  assert_eq(
    detail.items[0].validation,
    "check 通过 · build 通过 · test 失败",
  )
  assert_eq(detail.items[0].validation_log, "moon test\none test failed")
}

///|
test "batch mode opens independently and updates its configuration" {
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let batch = initial_batch()
  guard batch_update(batch, ToggleBatch, emit) is Some((opened, _)) else {
    fail("expected batch update")
  }
  assert_true(opened.open)
  assert_true(opened.loading)
  guard batch_update(opened, BatchConfigChanged("watch", "true"), emit)
    is Some((watching, _)) else {
    fail("expected config update")
  }
  assert_true(watching.config.watch)
  guard batch_update(watching, BatchConfigChanged("limit", "25"), emit)
    is Some((limited, _)) else {
    fail("expected limit update")
  }
  assert_eq(limited.config.limit, "25")
  assert_eq(
    batch_json_string_list("moonbitlang/*, user/pkg\nother/pkg").stringify(),
    "[\"moonbitlang/*\",\"user/pkg\",\"other/pkg\"]",
  )
}

///|
#warnings("-alert_unstable")
test "batch view exposes controls, status, item detail, and PR link" {
  let summary : BatchSummary = {
    id: "batch-1",
    status: "paused",
    mode: "batch-audit",
    total: 1,
    completed: 1,
    active: 0,
    failed: 0,
    created_prs: 0,
    created_at: "2026-08-17T00:00:00Z",
  }
  let item : BatchItem = {
    key: "moonbitlang--demo",
    module_name: "moonbitlang/demo",
    repository: "https://github.com/moonbitlang/demo",
    status: "verified_pending_publish",
    attempts: 1,
    validation: "check 通过 · build 通过 · test 通过",
    validation_log: "moon test\npassed",
    diff_summary: "1 file changed",
    pr_url: "https://github.com/moonbitlang/demo/pull/7",
    prepared_branch: "",
    prepared_commit: "",
    needs_review: false,
    error: "",
    report: "Audit report",
  }
  let batch : BatchModel = {
    ..initial_batch(),
    open: true,
    batches: [summary],
    detail: {
      summary,
      cycle: 1,
      source_revision: "abc123",
      items: [item],
      notice: "",
    },
    selected_id: "batch-1",
    selected_item: item.key,
  }
  let emit : Emit[Msg] = Emit(_ => @rabbita.none)
  let html = @rabbita.render_to_string(fn() {
    Val::constant(batch_view(batch, "light", emit))
  })
  assert_true(html.contains("自动审计"))
  assert_true(html.contains("aria-pressed=\"false\""))
  assert_true(html.contains("aria-current=\"page\""))
  assert_true(html.contains("aria-current=\"location\""))
  assert_true(html.contains("拟稿 PR"))
  assert_true(html.contains("验证日志"))
  assert_true(
    html.contains("href=\"https://github.com/moonbitlang/demo/pull/7\""),
  )
  let prepared_item : BatchItem = {
    ..item,
    key: "moonbitlang--prepared",
    prepared_branch: "moonsage/mode1/demo",
    prepared_commit: "local-commit-abc",
  }
  let prepared_html = @rabbita.render_to_string(fn() {
    Val::constant(
      batch_view(
        {
          ..batch,
          detail: { ..batch.detail, items: [prepared_item] },
          selected_item: prepared_item.key,
        },
        "light",
        emit,
      ),
    )
  })
  assert_true(prepared_html.contains("已拟稿待确认"))
  assert_true(prepared_html.contains("moonsage/mode1/demo"))
  assert_true(prepared_html.contains("local-commit-abc"))
  assert_true(prepared_html.contains("确认提交 PR"))
  let review_item : BatchItem = {
    ..item,
    key: "moonbitlang--review",
    needs_review: true,
  }
  let review_html = @rabbita.render_to_string(fn() {
    Val::constant(
      batch_view(
        {
          ..batch,
          detail: { ..batch.detail, items: [review_item] },
          selected_item: review_item.key,
        },
        "light",
        emit,
      ),
    )
  })
  assert_true(review_html.contains("需人工确认"))
  assert_true(review_html.contains("确认放行"))
}

///|
test "batch activity decode keeps agent tool events readable" {
  let entry = decode_batch_activity(
    "{\"kind\":\"agent_event\",\"item_key\":\"acme--demo\",\"timestamp_ms\":1787078266478,\"message\":\"调用工具 read_file\",\"data\":{\"type\":\"tool_started\",\"tool\":\"read_file\"}}",
  )
  guard entry is Some(value) else { fail("expected activity entry") }
  assert_eq(value.kind, "agent_event")
  assert_eq(value.tool, "read_file")
  assert_eq(value.message, "调用工具 read_file")
  assert_eq(batch_activity_class(value.kind), "agent")
  let item_entry = decode_batch_activity(
    "{\"kind\":\"item_state\",\"item_key\":\"acme--demo\",\"timestamp_ms\":1,\"message\":\"\",\"data\":{\"status\":\"fixing\"}}",
  )
  guard item_entry is Some(item) else { fail("expected item entry") }
  assert_eq(item.status, "fixing")
  assert_eq(batch_activity_label(item), "包任务：修复中")
  assert_true(item.timestamp != "")
}

///|
