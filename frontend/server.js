const http = require("http");
const fs = require("fs");
const path = require("path");
const root = __dirname;
const mime = {
  js: "application/javascript",
  css: "text/css",
  svg: "image/svg+xml",
  html: "text/html",
  json: "application/json",
};

const mockWorkspace = {
  id: "mock-workspace-1",
  name: "本地项目",
  path: "D:\\Users\\haoyu\\Documents\\mooncake",
  kind: "local",
  mode: "local",
  managed: false,
  lifecycle: "active",
  branch: "main",
  detached: false,
  pinned: false,
  status: "clean",
  revision: "abc123",
  source_id: "",
  owner_task_id: "",
  owner_session_id: "",
  eligible_for_cleanup: false,
};

const json = (res, data, status = 200) => {
  res.writeHead(status, { "Content-Type": "application/json" });
  res.end(JSON.stringify(data));
};

http.createServer((req, res) => {
  const url = req.url.split("?")[0];
  const method = req.method;

  // --- Mock Agent API ---

  if (method === "POST" && url === "/api/tasks") {
    return json(res, { task: { id: "mock-task-1" } });
  }

  const runMatch = url.match(/^\/api\/tasks\/([^\/]+)\/run$/);
  if (method === "POST" && runMatch) {
    const lines = [
      JSON.stringify({ type: "started", permission: "full-auto" }),
      JSON.stringify({ type: "status", message: "正在分析..." }),
      JSON.stringify({ type: "thinking", text: "让我先理解一下你的问题。" }),
      JSON.stringify({ type: "thinking_delta", text: "这可能涉及多个方面。" }),
      JSON.stringify({ type: "tool_started", name: "search", arguments: "{}", id: "t1", round: 1 }),
      JSON.stringify({ type: "tool_finished", name: "search", status: "success", result: "找到了一些相关信息", id: "t1", round: 1 }),
      JSON.stringify({ type: "delta", text: "你好！我是 MoonSage，你的 MoonBit 项目助手。" }),
      JSON.stringify({ type: "delta", text: "\n\n我可以帮你探索 Mooncakes 包生态系统、检查项目、讨论代码结构。" }),
      JSON.stringify({ type: "final_delta", text: "\n\n请告诉我你想做什么？" }),
      JSON.stringify({ type: "completed" }),
      JSON.stringify({ type: "done" }),
    ];

    res.writeHead(200, {
      "Content-Type": "text/plain",
      "Transfer-Encoding": "chunked",
      "Cache-Control": "no-cache",
    });

    let i = 0;
    const interval = setInterval(() => {
      if (i >= lines.length) {
        clearInterval(interval);
        res.end();
        return;
      }
      res.write(lines[i] + "\n");
      i++;
    }, 300);

    req.on("close", () => clearInterval(interval));
    return;
  }

  // --- Mock Workspace API ---

  if (method === "GET" && url === "/api/workspaces") {
    return json(res, { workspaces: [mockWorkspace] });
  }

  if (method === "POST" && url === "/api/workspaces/pick") {
    return json(res, { workspace: { id: "mock-workspace-1", name: "\u672c\u5730\u9879\u76ee" } });
  }

  if (method === "GET" && url.match(/^\/api\/workspaces\/[^\/]+\/tree$/)) {
    const projectRoot = "D:\\Users\\haoyu\\Documents\\mooncake";
    const exclude = new Set([".git", "_build", ".mooncakes", "node_modules"]);
    const files = [];
    function walk(dir, rel) {
      try {
        const entries = require("fs").readdirSync(dir, {withFileTypes: true});
        for (const e of entries) {
          if (exclude.has(e.name)) continue;
          const full = require("path").join(dir, e.name);
          const relPath = rel ? rel + "/" + e.name : e.name;
          if (e.isDirectory()) walk(full, relPath);
          else files.push(relPath.replace(/\\/g, "/"));
        }
      } catch (_) {}
    }
    walk(projectRoot, "");
    return json(res, { files: files, root: projectRoot });
  }

  if (method === "GET" && url.match(/^\/api\/workspaces\/[^\/]+\/git\/status$/)) {
    return json(res, { branch: "main", ahead: 0, behind: 0, changes: [], staged: [], conflicts: [] });
  }

  if (method === "GET" && url.match(/^\/api\/workspaces\/[^\/]+\/file(\?|$)/)) {
    return json(res, { content: "", path: "" });
  }

  if (method === "POST" && url.match(/^\/api\/workspaces\/[^\/]+\/file$/)) {
    return json(res, { ok: true });
  }

  if (method === "GET" && url.match(/^\/api\/workspaces\/[^\/]+\/git\/diff/)) {
    return json(res, { diff: "", files: [] });
  }

  if (method === "POST" && url.match(/^\/api\/workspaces\/[^\/]+\/git\/(stage|unstage|restore|add|reset)/)) {
    return json(res, { ok: true });
  }

  if (method === "POST" && url.match(/^\/api\/workspaces\/[^\/]+\/git\/commit$/)) {
    return json(res, { ok: true });
  }

  if (url.startsWith("/api/workspaces") || url.startsWith("/api/workspace")) {
    return json(res, {});
  }

  // --- Static files ---
  let filePath = url;
  if (filePath === "/" || filePath === "") filePath = "/index.html";
  filePath = filePath.replace(/\.\./g, "");
  const f = path.join(root, filePath);
  try {
    if (!fs.existsSync(f)) { res.writeHead(404); res.end("404"); return; }
    const c = fs.readFileSync(f);
    const ext = path.extname(f).slice(1);
    res.writeHead(200, { "Content-Type": mime[ext] || "text/plain" });
    res.end(c);
  } catch (e) {
    res.writeHead(500);
    res.end("500");
  }
}).listen(8080, () => console.log("http://localhost:8080"));
