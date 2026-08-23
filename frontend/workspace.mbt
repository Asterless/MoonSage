///|
struct WorkspaceChange {
  path : String
  old_path : String
  index : String
  worktree : String
  staged : Bool
  unstaged : Bool
  untracked : Bool
  conflicted : Bool
  rename : Bool
  copy : Bool
} derive(Eq)

///|
// A registry entry is intentionally separate from the currently-open editor
// state. This lets the UI keep a complete Local/Worktree list while a file is
// being edited and makes switching workspaces an explicit operation.
struct WorkspaceEntry {
  id : String
  name : String
  path : String
  kind : String
  mode : String
  managed : Bool
  lifecycle : String
  branch : String
  detached : Bool
  pinned : Bool
  status : String
  revision : String
  source_id : String
  owner_task_id : String
  owner_session_id : String
  eligible_for_cleanup : Bool
} derive(Debug, Eq)

///|
struct WorkspaceModel {
  open : Bool
  entries : Array[WorkspaceEntry]
  id : String
  name : String
  tab : String
  root : String
  kind : String
  mode : String
  lifecycle : String
  branch : String
  detached : Bool
  upstream : String
  ahead : Int
  behind : Int
  pinned : Bool
  status : String
  session_id : String
  revision : String
  file_revision : String
  files : Array[String]
  filter : String
  expanded_groups : Array[String]
  selected_path : String
  content : String
  saved_content : String
  line_endings : String
  changes : Array[WorkspaceChange]
  diff_scope : String
  diff : String
  commit_message : String
  loading : Bool
  notice : String
  error : String
  pending_action : String
} derive(Eq)

///|
fn initial_workspace() -> WorkspaceModel {
  {
    open: false,
    entries: [],
    id: "",
    name: "",
    tab: "files",
    root: "",
    kind: "local",
    mode: "local",
    lifecycle: "local",
    branch: "",
    detached: false,
    upstream: "",
    ahead: 0,
    behind: 0,
    pinned: false,
    status: "ready",
    session_id: "",
    revision: "",
    file_revision: "",
    files: [],
    filter: "",
    expanded_groups: [""],
    selected_path: "",
    content: "",
    saved_content: "",
    line_endings: "lf",
    changes: [],
    diff_scope: "working",
    diff: "",
    commit_message: "",
    loading: false,
    notice: "",
    error: "",
    pending_action: "",
  }
}

///|
fn json_fields(source : String) -> Map[String, Json]? {
  let document = @json.parse(source) catch { _ => return None }
  match document {
    Object(fields) => Some(fields)
    _ => None
  }
}

///|
fn json_string_field(fields : Map[String, Json], name : String) -> String {
  match fields.get(name) {
    Some(String(value)) => value
    _ => ""
  }
}

///|
fn json_bool_field(
  fields : Map[String, Json],
  name : String,
  default : Bool,
) -> Bool {
  match fields.get(name) {
    Some(True) => true
    Some(False) => false
    _ => default
  }
}

///|
fn decode_workspace_entry(value : Json) -> WorkspaceEntry? {
  guard value is Object(fields) else { return None }
  guard fields.get("id") is Some(String(id)) else { return None }
  let raw_kind = json_string_field(fields, "kind")
  let managed = json_bool_field(fields, "managed", raw_kind == "worktree")
  let kind = if raw_kind == "worktree" || managed {
    "worktree"
  } else {
    "local"
  }
  let raw_mode = json_string_field(fields, "mode")
  Some({
    id,
    name: json_string_field(fields, "name"),
    path: match fields.get("path") {
      Some(String(path)) => path
      _ => json_string_field(fields, "root")
    },
    kind,
    mode: if raw_mode == "managed" || kind == "worktree" {
      "managed"
    } else {
      "local"
    },
    managed,
    lifecycle: json_string_field(fields, "lifecycle"),
    branch: json_string_field(fields, "branch"),
    detached: json_bool_field(fields, "detached", false),
    pinned: json_bool_field(fields, "pinned", false),
    status: json_string_field(fields, "status"),
    revision: json_string_field(fields, "revision"),
    source_id: json_string_field(fields, "source_id"),
    owner_task_id: json_string_field(fields, "owner_task_id"),
    owner_session_id: json_string_field(fields, "owner_session_id"),
    eligible_for_cleanup: json_bool_field(fields, "eligible_for_cleanup", false),
  })
}

///|
fn decode_workspace_entries(source : String) -> Array[WorkspaceEntry] {
  guard json_fields(source) is Some(fields) else { return [] }
  match fields.get("workspaces") {
    Some(Array(items)) => items.filter_map(decode_workspace_entry)
    _ =>
      match fields.get("workspace") {
        Some(value) =>
          match decode_workspace_entry(value) {
            Some(entry) => [entry]
            None => []
          }
        None => []
      }
  }
}

///|
fn workspace_entry_for(
  entries : Array[WorkspaceEntry],
  id : String,
) -> WorkspaceEntry? {
  for entry in entries {
    if entry.id == id {
      return Some(entry)
    }
  }
  None
}

///|
fn workspace_apply_entry(
  workspace : WorkspaceModel,
  entry : WorkspaceEntry,
) -> WorkspaceModel {
  let switching = entry.id != workspace.id
  {
    ..workspace,
    id: entry.id,
    name: entry.name,
    root: entry.path,
    kind: entry.kind,
    mode: if entry.mode == "managed" {
      "managed"
    } else {
      "local"
    },
    lifecycle: if entry.lifecycle == "" {
      if entry.kind == "worktree" {
        "temporary"
      } else {
        "local"
      }
    } else {
      entry.lifecycle
    },
    branch: entry.branch,
    detached: entry.detached,
    upstream: if switching {
      ""
    } else {
      workspace.upstream
    },
    ahead: if switching {
      0
    } else {
      workspace.ahead
    },
    behind: if switching {
      0
    } else {
      workspace.behind
    },
    pinned: entry.pinned,
    status: if entry.status == "" {
      "ready"
    } else {
      entry.status
    },
    revision: if entry.revision != "" {
      entry.revision
    } else if switching {
      ""
    } else {
      workspace.revision
    },
    file_revision: if switching {
      ""
    } else {
      workspace.file_revision
    },
    files: if switching {
      []
    } else {
      workspace.files
    },
    expanded_groups: if switching {
      [""]
    } else {
      workspace.expanded_groups
    },
    selected_path: if switching {
      ""
    } else {
      workspace.selected_path
    },
    content: if switching {
      ""
    } else {
      workspace.content
    },
    saved_content: if switching {
      ""
    } else {
      workspace.saved_content
    },
    line_endings: if switching {
      "lf"
    } else {
      workspace.line_endings
    },
    changes: if switching {
      []
    } else {
      workspace.changes
    },
    diff: if switching {
      ""
    } else {
      workspace.diff
    },
    pending_action: "",
  }
}

///|
fn decode_workspace_registry(source : String) -> (String, String)? {
  let entries = decode_workspace_entries(source)
  if entries.is_empty() {
    match json_fields(source) {
      Some(fields) if fields.get("workspaces") is Some(Array(_)) =>
        Some(("", ""))
      _ => None
    }
  } else {
    Some((entries[0].id, entries[0].name))
  }
}

///|
fn decode_workspace_pick(source : String) -> (String, String)? {
  guard json_fields(source) is Some(fields) else { return None }
  guard fields.get("workspace") is Some(Object(workspace)) else { return None }
  guard workspace.get("id") is Some(String(id)) else { return None }
  Some((id, json_string_field(workspace, "name")))
}

///|
fn workspace_pick_cancelled(source : String) -> Bool {
  guard json_fields(source) is Some(fields) else { return false }
  fields.get("cancelled") is Some(True)
}

///|
fn decode_workspace_changes(value : Json) -> Array[WorkspaceChange] {
  guard value is Array(items) else { return [] }
  let changes : Array[WorkspaceChange] = []
  for item in items {
    guard item is Object(fields) else { continue }
    let boolean = fn(name) {
      match fields.get(name) {
        Some(True) => true
        Some(False) => false
        _ => false
      }
    }
    changes.push({
      path: json_string_field(fields, "path"),
      old_path: json_string_field(fields, "old_path"),
      index: json_string_field(fields, "index"),
      worktree: json_string_field(fields, "worktree"),
      staged: boolean("staged"),
      unstaged: boolean("unstaged"),
      untracked: boolean("untracked"),
      conflicted: boolean("conflicted"),
      rename: boolean("rename"),
      copy: boolean("copy"),
    })
  }
  changes
}

///|
fn apply_workspace_status(
  workspace : WorkspaceModel,
  source : String,
) -> WorkspaceModel? {
  guard json_fields(source) is Some(fields) else { return None }
  let changes = match fields.get("changes") {
    Some(value) => decode_workspace_changes(value)
    None => []
  }
  Some({
    ..workspace,
    branch: json_string_field(fields, "branch"),
    detached: json_bool_field(fields, "detached", false),
    upstream: json_string_field(fields, "upstream"),
    ahead: json_int_field(fields, "ahead", 0),
    behind: json_int_field(fields, "behind", 0),
    revision: json_string_field(fields, "revision"),
    changes,
    loading: false,
    error: "",
  })
}

///|
fn workspace_clear_entry(workspace : WorkspaceModel) -> WorkspaceModel {
  {
    ..workspace,
    entries: [],
    id: "",
    name: "",
    root: "",
    kind: "local",
    mode: "local",
    lifecycle: "local",
    branch: "",
    detached: false,
    upstream: "",
    ahead: 0,
    behind: 0,
    pinned: false,
    status: "ready",
    revision: "",
    file_revision: "",
    files: [],
    expanded_groups: [""],
    selected_path: "",
    content: "",
    saved_content: "",
    line_endings: "lf",
    changes: [],
    diff: "",
    loading: false,
    notice: "",
    error: "",
    pending_action: "",
  }
}

///|
fn workspace_update(
  workspace : WorkspaceModel,
  msg : Msg,
  emit : Emit[Msg],
) -> (WorkspaceModel, Cmd)? {
  match msg {
    WorkspaceRegistryReceived(source) => {
      let entries = decode_workspace_entries(source)
      if entries.is_empty() {
        match decode_workspace_registry(source) {
          Some(_) =>
            Some(
              (
                workspace_clear_entry(workspace),
                persist_workspace_binding("", workspace.session_id),
              ),
            )
          None =>
            Some(
              (
                {
                  ..workspace,
                  loading: false,
                  error: "工作区注册信息格式无效。",
                },
                @rabbita.none,
              ),
            )
        }
      } else {
        let preferred = if workspace.id != "" {
          workspace_entry_for(entries, workspace.id)
        } else {
          let (stored_id, _) = load_workspace_binding()
          workspace_entry_for(entries, stored_id)
        }
        let selected = match preferred {
          Some(entry) => entry
          None => entries[0]
        }
        let next = workspace_apply_entry(
          { ..workspace, entries, error: "", loading: true },
          selected,
        )
        Some(
          (
            next,
            @cmd.batch([
              select_workspace(emit, next.id, next.kind),
              persist_workspace_binding(next.id, next.session_id),
            ]),
          ),
        )
      }
    }
    WorkspacePick =>
      Some(
        (
          { ..workspace, loading: true, error: "", notice: "" },
          pick_workspace(emit),
        ),
      )
    WorkspacePicked(source) =>
      if workspace_pick_cancelled(source) {
        Some(({ ..workspace, loading: false }, @rabbita.none))
      } else {
        match decode_workspace_pick(source) {
          Some((id, name)) => {
            let next = {
              ..workspace,
              id,
              name,
              root: "",
              files: [],
              selected_path: "",
              content: "",
              saved_content: "",
              changes: [],
              branch: "",
              revision: "",
              file_revision: "",
              diff: "",
              loading: true,
              error: "",
              notice: "已选择工作区",
            }
            Some(
              (
                next,
                @cmd.batch([
                  load_workspace_registry(emit),
                  select_workspace(emit, id, next.kind),
                  persist_workspace_binding(id, workspace.session_id),
                ]),
              ),
            )
          }
          None =>
            Some(
              (
                {
                  ..workspace,
                  loading: false,
                  error: "工作区选择结果无效。",
                },
                @rabbita.none,
              ),
            )
        }
      }
    WorkspaceStatusReceived(workspace_id, source) =>
      if workspace_id != workspace.id {
        Some((workspace, @rabbita.none))
      } else {
        match apply_workspace_status(workspace, source) {
          Some(next) => Some((next, @rabbita.none))
          None =>
            Some(
              (
                {
                  ..workspace,
                  loading: false,
                  error: "Git 状态响应格式无效。",
                },
                @rabbita.none,
              ),
            )
        }
      }
    WorkspaceRefresh =>
      Some(
        (
          { ..workspace, loading: true, error: "", notice: "" },
          load_workspace_status(emit, workspace.id, workspace.kind),
        ),
      )
    WorkspaceCommitMessageChanged(message) =>
      Some(
        ({ ..workspace, commit_message: message, notice: "" }, @rabbita.none),
      )
    WorkspaceCommit =>
      if workspace.commit_message.trim().is_empty() {
        Some(
          ({ ..workspace, error: "请输入提交说明。" }, @rabbita.none),
        )
      } else {
        Some(
          (
            { ..workspace, loading: true, error: "", notice: "" },
            commit_workspace_changes(
              emit,
              workspace.id,
              workspace.commit_message,
            ),
          ),
        )
      }
    WorkspaceCommitReceived(workspace_id, source) =>
      if workspace_id != workspace.id {
        Some((workspace, @rabbita.none))
      } else {
        match apply_workspace_status(workspace, source) {
          Some(next) =>
            Some(
              (
                { ..next, commit_message: "", notice: "提交已创建" },
                @rabbita.none,
              ),
            )
          None =>
            Some(
              (
                {
                  ..workspace,
                  loading: false,
                  error: "提交响应格式无效。",
                },
                @rabbita.none,
              ),
            )
        }
      }
    WorkspaceFailed(reason) =>
      Some(
        (
          { ..workspace, loading: false, error: reason, notice: "" },
          @rabbita.none,
        ),
      )
    _ => None
  }
}
