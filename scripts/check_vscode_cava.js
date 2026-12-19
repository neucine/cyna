const assert = require("node:assert/strict");
const vscode = require("vscode");

async function run() {
  const folder = vscode.workspace.workspaceFolders[0];
  const source = vscode.Uri.joinPath(folder.uri, "src", "main.cy");
  const points = [93, 60, 97].map(line => new vscode.SourceBreakpoint(
    new vscode.Location(source, new vscode.Position(line - 1, 0))));
  const messages = [];
  const tracker = vscode.debug.registerDebugAdapterTrackerFactory("cyna", {
    createDebugAdapterTracker() {
      return { onDidSendMessage(message) {
        if (message.type === "event") messages.push(message);
      }};
    },
  });
  const wait = async event => {
    for (let attempt = 0; attempt < 600; attempt++) {
      const index = messages.findIndex(message => message.event === event);
      if (index >= 0) return messages.splice(index, 1)[0].body;
      await new Promise(resolve => setTimeout(resolve, 50));
    }
    throw new Error(`Missing ${event}: ${JSON.stringify(messages).slice(-1200)}`);
  };
  vscode.debug.addBreakpoints(points);
  let session;
  try {
    assert(await vscode.debug.startDebugging(folder, "Cava: HelloWorld"));
    for (const [line, expected] of [[93, "64"], [97, "0"]]) {
      const stop = await wait("stopped");
      session = vscode.debug.activeDebugSession;
      assert.equal(stop.reason, "breakpoint");
      const threadId = stop.threadId;
      const [frame] = (await session.customRequest("stackTrace", { threadId })).stackFrames;
      assert.equal(frame.line, line);
      assert.equal(frame.source.path, source.fsPath);
      const frameId = frame.id;
      const { scopes } = await session.customRequest("scopes", { frameId });
      const { variablesReference } = scopes.find(scope => scope.name === "Locals");
      const { variables } = await session.customRequest("variables", { variablesReference });
      assert.equal(variables.find(item => item.name === "code").value, expected);
      assert.equal(variables.some(item => item.name === "index"), line === 93);
      const watch = await session.customRequest("evaluate", { expression: "code", frameId, context: "watch" });
      assert.equal(watch.result, expected);
      console.log(`Cava main.cy:${line} code=${watch.result}`);
      await session.customRequest("continue", { threadId });
      if (line === 93) {
        for (const [action, expectedFile, expectedLine] of [
          ["stepIn", "main.cy", 60],
          ["next", "runtime.cy", 86],
          ["stepOut", "runtime.cy", 87],
          ["continue", "main.cy", 60],
        ]) {
          const event = await wait("stopped");
          const thread = { threadId: event.threadId };
          const { stackFrames } = await session.customRequest("stackTrace", thread);
          assert.equal(stackFrames[0].source.path, vscode.Uri.joinPath(folder.uri, "src", expectedFile).fsPath);
          assert.equal(stackFrames[0].line, expectedLine);
          if (expectedFile === "runtime.cy") {
            assert.equal(stackFrames[1].line, 60);
            assert.equal(stackFrames[2].line, 93);
          }
          console.log(`Cava ${expectedFile}:${expectedLine} ${action}`);
          await session.customRequest(action, thread);
        }
      }
    }
    assert.equal((await wait("exited")).exitCode, 0);
    assert.match(messages.map(message => message.body?.output || "").join(""), /Hello world, Zava/);
    await wait("terminated");
  } finally {
    if (session && vscode.debug.activeDebugSession === session) await vscode.debug.stopDebugging(session);
    vscode.debug.removeBreakpoints(points);
    tracker.dispose();
  }
}

module.exports = { run };
