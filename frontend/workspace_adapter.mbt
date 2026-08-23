///|
extern "js" fn encode_workspace_path(path : String) -> String =
  #| encodeURIComponent

///|
extern "js" fn workspace_http_request(
  verb : String,
  url : String,
  body : String,
  completed : (String) -> Unit,
  failed : (String) -> Unit,
) -> Unit =
  #| (method, url, body, completed, failed) => {
  #|   void (async () => {
  #|     try {
  #|       const response = await fetch(url, {
  #|         method,
  #|         headers: body ? { "Content-Type": "application/json" } : undefined,
  #|         body: body || undefined,
  #|       });
  #|       const text = await response.text();
  #|       let document;
  #|       try { document = JSON.parse(text); }
  #|       catch { throw new Error(text || `HTTP ${response.status}`); }
  #|       if (!response.ok) throw new Error(document.error || `HTTP ${response.status}`);
  #|       completed(text);
  #|     } catch (error) {
  #|       failed(error instanceof Error ? error.message : String(error));
  #|     }
  #|   })();
  #| }

///|
fn workspace_request(
  emit : Emit[Msg],
  verb : String,
  url : String,
  body : String,
  completed : (String) -> Msg,
) -> Cmd {
  @cmd.custom_cmd(scheduler => {
    workspace_http_request(
      verb,
      url,
      body,
      result => scheduler.add(emit(completed(result))),
      reason => scheduler.add(emit(WorkspaceFailed(reason))),
    )
  })
}

///|
fn workspace_prefix(workspace_id : String) -> String {
  if workspace_id == "" {
    "/api/workspace"
  } else {
    "/api/workspaces/" + encode_workspace_path(workspace_id)
  }
}

///|
fn load_workspace_registry(emit : Emit[Msg]) -> Cmd {
  workspace_request(emit, "GET", "/api/workspaces", "", body => {
    WorkspaceRegistryReceived(body)
  })
}

///|
fn select_workspace(
  emit : Emit[Msg],
  workspace_id : String,
  kind : String,
) -> Cmd {
  load_workspace_status(emit, workspace_id, kind)
}

///|
fn pick_workspace(emit : Emit[Msg]) -> Cmd {
  workspace_request(emit, "POST", "/api/workspaces/pick", "", body => {
    WorkspacePicked(body)
  })
}

///|
fn load_workspace_status(
  emit : Emit[Msg],
  workspace_id : String,
  kind : String,
) -> Cmd {
  if kind != "local" {
    return @rabbita.none
  }
  workspace_request(
    emit,
    "GET",
    workspace_prefix(workspace_id) + "/git/status",
    "",
    body => WorkspaceStatusReceived(workspace_id, body),
  )
}

///|
fn commit_workspace_changes(
  emit : Emit[Msg],
  workspace_id : String,
  message : String,
) -> Cmd {
  let body = Json::object({ "message": Json::string(message) }).stringify()
  workspace_request(
    emit,
    "POST",
    workspace_prefix(workspace_id) + "/git/commit",
    body,
    result => WorkspaceCommitReceived(workspace_id, result),
  )
}
