"""Run inside the session container, whose mounts contain only task inputs."""

import json
import os
import selectors
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path


def emit(record):
    print(json.dumps(record, ensure_ascii=False), flush=True)


def connect(url):
    """Open a session on the same endpoint that serves the benchmark task."""
    session = {}

    def request(method, params, identifier):
        message = {"jsonrpc": "2.0", "method": method, "params": params}
        if identifier is not None:
            message["id"] = identifier
        headers = {"Content-Type": "application/json",
                   "Accept": "application/json, text/event-stream", **session}
        req = urllib.request.Request(url, json.dumps(message).encode(), headers=headers)
        with urllib.request.urlopen(req, timeout=20) as response:
            session_id = response.headers.get("Mcp-Session-Id")
            if session_id:
                session["Mcp-Session-Id"] = session_id
            data = response.read().decode()
        if not data:
            return {}
        if data.startswith("event:") or data.startswith("data:"):
            data = next(line[6:] for line in data.splitlines() if line.startswith("data: "))
        return json.loads(data)["result"]

    request("initialize", {"protocolVersion": "2025-03-26", "capabilities": {},
                            "clientInfo": {"name": "session-reuse-test", "version": "1"}}, 1)
    request("notifications/initialized", {}, None)
    request("tools/call", {"name": "fs-set-project-root", "arguments": {"path": "/work"}}, 2)
    return request


def evaluate(url, request):
    call = connect(url)
    reply = call("tools/call", {"name": "repl-eval", "arguments": {"code": request["code"]}}, 3)
    result = reply["content"][0]["text"]
    passed = not reply.get("isError") and result.partition("\n")[0] == request["expected"]
    emit({"type": "worker.evaluate", "passed": passed, "result": result})
    return passed


def probe(url, condition):
    """Inspect the real MCP endpoint and exercise source persistence."""
    request = connect(url)
    code = '(ql:quickload "alexandria") (list (sb-posix:getpid) '
    if condition == "catalog":
        code += '(asdf:system-source-file (asdf:find-system "cl-skills")) '
    code += '(asdf:system-source-file (asdf:find-system "alexandria")))'
    args = {"code": code}
    reply = request("tools/call", {"name": "repl-eval", "arguments": args}, 3)
    result = {"type": "worker.probe", "result": reply["content"][0]["text"]}
    if condition == "source":
        # Go through cl-mcp to save and reload code in the same workspace.
        request("tools/call", {"name": "fs-write-file", "arguments": {
            "path": "procedure.lisp", "content": "(defparameter *session-probe* 381)\n",
        }}, 4)
        reply = request("tools/call", {"name": "repl-eval", "arguments": {
            "code": '(asdf:load-system "study-procedure") *session-probe*',
        }}, 5)
        result["saved_and_reloaded"] = reply["content"][0]["text"].startswith("381")
    emit(result)


def run_codex(url, request):
    auth = Path.home() / ".codex" / "auth.json"
    auth.parent.mkdir(mode=0o700, exist_ok=True)
    shutil.copyfile("/auth/codex.json", auth)
    auth.chmod(0o600)
    schema = Path("/tmp/answer-schema.json")
    schema.write_text(json.dumps(request["schema"]))
    command = [
        "/deps/codex", "exec", "--ignore-user-config", "--ephemeral", "--json",
        "--skip-git-repo-check", "--sandbox", "danger-full-access", "-C", "/work",
        "-m", "gpt-6.2-sol", "-c", 'model_reasoning_effort="low"',
        "-c", 'approval_policy="never"', "-c", f'mcp_servers.cl-mcp.url="{url}"',
        "-c", "mcp_servers.cl-mcp.required=true",
        "--output-schema", str(schema), "-",
    ]
    try:
        return subprocess.run(command, input=request["prompt"], text=True, timeout=230).returncode
    except subprocess.TimeoutExpired:
        return 124


def main():
    condition = os.environ["BENCH_CONDITION"]
    mode = sys.argv[1]
    request = json.load(sys.stdin) if mode in ("run", "evaluate") else None
    started = time.monotonic()
    with subprocess.Popen(
        ["sbcl", "--noinform", "--script", "/bench/worker.lisp"],
        stdout=subprocess.PIPE, text=True,
    ) as worker:
        try:
            try:
                with selectors.DefaultSelector() as selector:
                    selector.register(worker.stdout, selectors.EVENT_READ)
                    if not selector.select(timeout=120):
                        raise TimeoutError("cl-mcp startup exceeded 120 seconds")
                    line = worker.stdout.readline()
                    startup = json.loads(line) if line else None
                if not startup or startup.get("type") != "worker.startup":
                    raise ValueError("cl-mcp exited or emitted no startup record, see stderr")
            except (TimeoutError, ValueError) as error:
                startup = {"type": "worker.startup", "condition": condition, "status": "failed",
                           "expected_asd": (os.environ.get("BENCH_EXPECTED_ASD", "/work/core/cl-skills.asd")
                                            if condition == "catalog" else None),
                           "actual_asd": None, "api": None, "error": str(error)}
            startup["seconds"] = round(time.monotonic() - started, 3)
            emit(startup)
            if startup["status"] != "passed":
                return 65
            url = f"http://127.0.0.1:{startup['port']}/mcp"
            if mode == "probe":
                probe(url, condition)
                return 0
            if mode == "evaluate":
                return 0 if evaluate(url, request) else 65
            if request.get("preflight") and not evaluate(url, request["preflight"]):
                return 65
            return run_codex(url, request)
        finally:
            worker.terminate()
            try:
                worker.wait(timeout=5)
            except subprocess.TimeoutExpired:
                worker.kill()


if __name__ == "__main__":
    sys.exit(main())
