#!/usr/bin/env python3
"""Cross-agent session harvester, friction scorer, digest builder, and memory linter.

Zero-dependency Python 3.10+ helper for the personal `dream` skill.
Supports Claude Code, OpenAI Codex CLI, Antigravity (T3 & CLI), and Gemini CLI.
"""

from __future__ import annotations

import argparse
import fcntl
import glob
import json
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import time
from collections import Counter
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local" / "state")) / "agent-dream"
STATE_FILE = STATE_DIR / "state.json"
BACKUP_DIR = STATE_DIR / "backups"

# Patterns indicating user correction, frustration, or explicit memory preference.
CORRECTION_RE = re.compile(
    r"(?i)\b("
    r"no[,.]?\s+(?:don'?t|use|do|not|actually|keep|stop|wait)|"
    r"don'?t\s+(?:do|use|touch|edit|modify|run|poll|create|overwrite)|"
    r"you\s+(?:forgot|didn'?t|missed|broke|skipped|should\s+have)|"
    r"why\s+did\s+you|that(?:'s|\s+is)\s+wrong|not\s+what\s+i|"
    r"still\s+(?:broken|failing|wrong|hanging)|doesn'?t\s+work|"
    r"instead\s+of|actually\s+use|always\s+use|never\s+use|"
    r"remember\s+(?:to|that|:)|from\s+now\s+on"
    r")\b"
)

SELF_DREAM_RE = re.compile(r"(?i)(\[dream-run\]|^\s*/dream\b|run\s+the\s+dream\s+skill)")

# Secret redaction rules (adapted from claude-reflect & agentdream patterns).
SECRET_PATTERNS: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"-----BEGIN [A-Z0-9 ]+PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]+PRIVATE KEY-----"), "[REDACTED:PEM]"),
    (re.compile(r"\b(?:sk-[A-Za-z0-9_-]{20,}|sk-ant-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|AKIA[0-9A-Z]{16})\b"), "[REDACTED:API_KEY]"),
    (re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}\b"), "[REDACTED:GH_TOKEN]"),
    (re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b"), "[REDACTED:SLACK_TOKEN]"),
    (re.compile(r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b"), "[REDACTED:JWT]"),
    (re.compile(r"(?i)\b(Bearer\s+)[A-Za-z0-9._~+/=-]{20,}\b"), r"\1[REDACTED]"),
    (re.compile(r"(?i)\b((?:api[_-]?key|secret|token|password|passwd|client_secret)\s*[:=]\s*['\"]?)([^\s'\"]{12,})"), r"\1[REDACTED]"),
]


def redact(text: str) -> str:
    out = text
    for pat, repl in SECRET_PATTERNS:
        out = pat.sub(repl, out)
    return out


def indent_block(text: str, prefix: str = "    ") -> str:
    """Indent multi-line text so tool output can never spoof top-level USER: lines."""
    lines = text.splitlines() or [""]
    return "\n".join(prefix + ln if i > 0 else ln for i, ln in enumerate(lines))


def load_state() -> dict[str, Any]:
    if not STATE_FILE.exists():
        return {"last_dream_at": None, "covered": {}, "runs": []}
    try:
        return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except Exception:
        return {"last_dream_at": None, "covered": {}, "runs": []}


def save_state(state: dict[str, Any]) -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    tmp = STATE_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(state, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    os.replace(tmp, STATE_FILE)


def strip_t3_wrapper(text: str) -> str:
    """Extract real user prompt from T3/Antigravity wrapped <USER_REQUEST> blocks."""
    m = re.search(r"<user_request>\s*(.*?)\s*</user_request>", text, re.S)
    if m:
        out = m.group(1)
    else:
        out = text
        if "<t3_code_instructions>" in out:
            out = re.sub(r"<t3_code_instructions>.*?</t3_code_instructions>", "", out, flags=re.S)
        m2 = re.search(r"<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>", out, re.S)
        if m2:
            out = m2.group(1)
    out = re.sub(r"<runtime_info>.*?</runtime_info>", "", out, flags=re.S)
    out = re.sub(r"<workspace_folders>.*?</workspace_folders>", "", out, flags=re.S)
    out = re.sub(r"<ADDITIONAL_METADATA>.*?</ADDITIONAL_METADATA>", "", out, flags=re.S)
    out = re.sub(r"<t3_context\b[^>]*>.*?</t3_context>", "", out, flags=re.S)
    return out.strip()


@dataclass
class TurnEvent:
    ref: str  # step N or line N
    kind: str  # user | assistant | tool_error | tool_call
    text: str
    tool_key: str = ""
    timestamp: str = ""


@dataclass
class SessionSummary:
    key: str  # harness:id
    harness: str
    session_id: str
    path: str
    mtime_ns: int
    size: int
    updated_at: str
    first_prompt: str = ""
    project_hint: str = ""
    user_turns: int = 0
    correction_hits: int = 0
    tool_errors: int = 0
    repeated_failures: int = 0
    repeated_tools: list[str] = field(default_factory=list)
    friction_score: float = 0.0
    is_self_dream: bool = False
    covered: bool = False


def parse_antigravity(path: Path) -> tuple[list[TurnEvent], str]:
    events: list[TurnEvent] = []
    project_hint = ""
    with path.open("r", encoding="utf-8", errors="replace") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            t = obj.get("type", "")
            step = obj.get("step_index", lineno)
            ts = obj.get("created_at", "")
            ref = f"step {step}"
            if t == "USER_INPUT":
                raw = obj.get("content", "")
                if isinstance(raw, str):
                    txt = strip_t3_wrapper(raw)
                    if txt and not txt.startswith("<CONTEXT_SUMMARY>"):
                        events.append(TurnEvent(ref=ref, kind="user", text=txt, timestamp=ts))
            elif t == "PLANNER_RESPONSE":
                resp = obj.get("response", "")
                if isinstance(resp, str) and resp.strip():
                    events.append(TurnEvent(ref=ref, kind="assistant", text=resp.strip()[:400], timestamp=ts))
            elif t == "GENERIC":
                exit_code = obj.get("exit_code")
                status = str(obj.get("status", "")).upper()
                content = str(obj.get("content", ""))
                if not project_hint:
                    m = re.search(r"(/home/[^\s/]+/workspace/[^\s/\"']+|/Users/[^\s/]+/[^\s/\"']+)", content)
                    if m:
                        project_hint = m.group(1)
                is_err = (exit_code not in (None, 0)) or status in ("ERROR", "FAILED", "CANCELLED")
                if not is_err and exit_code is None:
                    if re.search(r"(?m)^(Encountered error in step execution:|Error:|Traceback \(most recent|Command exited with code [1-9])", content):
                        is_err = True
                if is_err:
                    # Extract short tool/error signature for clustering
                    first_err = ""
                    skip_prefixes = (
                        "Created At:",
                        "Completed At:",
                        "Command exited",
                        "Command output:",
                        "The tool's output was truncated",
                        "Here is a preview",
                    )
                    for ln in content.splitlines():
                        s = ln.strip()
                        if s and not s.startswith(skip_prefixes):
                            first_err = s[:120]
                            break
                    key = re.sub(r"\d+", "N", first_err[:65]) or f"exit:{exit_code}"
                    events.append(TurnEvent(ref=ref, kind="tool_error", text=content[:500], tool_key=key, timestamp=ts))
    return events, project_hint


def _extract_text_blocks(content: Any) -> str:
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts = []
        for blk in content:
            if isinstance(blk, str):
                parts.append(blk)
            elif isinstance(blk, dict):
                if blk.get("type") in ("text", "input_text", "output_text"):
                    parts.append(str(blk.get("text", "")))
        return "\n".join(p for p in parts if p)
    return ""


def parse_claude_code(path: Path) -> tuple[list[TurnEvent], str]:
    events: list[TurnEvent] = []
    project_hint = path.parent.name
    with path.open("r", encoding="utf-8", errors="replace") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            if obj.get("cwd") and project_hint == path.parent.name:
                project_hint = str(obj["cwd"])
            ts = str(obj.get("timestamp", ""))
            ref = f"line {lineno}"
            msg = obj.get("message") if isinstance(obj.get("message"), dict) else obj
            role = msg.get("role") or obj.get("type")
            content = msg.get("content")
            if role == "user":
                # Check for tool_result errors inside user content array
                if isinstance(content, list):
                    for blk in content:
                        if isinstance(blk, dict) and blk.get("type") == "tool_result" and blk.get("is_error"):
                            err_txt = _extract_text_blocks(blk.get("content", ""))
                            key = re.sub(r"\d+", "N", err_txt.splitlines()[0][:60]) if err_txt else "tool_error"
                            events.append(TurnEvent(ref=ref, kind="tool_error", text=err_txt[:500], tool_key=key, timestamp=ts))
                txt = _extract_text_blocks(content).strip()
                if txt and not obj.get("isMeta"):
                    events.append(TurnEvent(ref=ref, kind="user", text=txt, timestamp=ts))
            elif role == "assistant":
                txt = _extract_text_blocks(content).strip()
                if txt:
                    events.append(TurnEvent(ref=ref, kind="assistant", text=txt[:400], timestamp=ts))
    return events, project_hint


def parse_codex(path: Path) -> tuple[list[TurnEvent], str]:
    events: list[TurnEvent] = []
    project_hint = ""
    with path.open("r", encoding="utf-8", errors="replace") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            ts = str(obj.get("timestamp", ""))
            ref = f"line {lineno}"
            t = obj.get("type", "")
            payload = obj.get("payload") if isinstance(obj.get("payload"), dict) else {}
            if t == "session_meta" and payload.get("cwd"):
                project_hint = str(payload["cwd"])
            elif t == "response_item":
                pt = payload.get("type", "")
                role = payload.get("role", "")
                if pt == "message" and role == "user":
                    txt = _extract_text_blocks(payload.get("content")).strip()
                    if txt:
                        events.append(TurnEvent(ref=ref, kind="user", text=txt, timestamp=ts))
                elif pt == "message" and role == "assistant":
                    txt = _extract_text_blocks(payload.get("content")).strip()
                    if txt:
                        events.append(TurnEvent(ref=ref, kind="assistant", text=txt[:400], timestamp=ts))
                elif pt == "function_call_output":
                    out = str(payload.get("output", ""))
                    if re.search(r"(?i)(Process exited with code [1-9]|Exit code: [1-9]|^Error:|Traceback)", out):
                        first_ln = next((ln.strip() for ln in out.splitlines() if ln.strip()), "codex_err")
                        key = re.sub(r"\d+", "N", first_ln[:60])
                        events.append(TurnEvent(ref=ref, kind="tool_error", text=out[:500], tool_key=key, timestamp=ts))
    return events, project_hint


def parse_generic_jsonl(path: Path) -> tuple[list[TurnEvent], str]:
    events: list[TurnEvent] = []
    with path.open("r", encoding="utf-8", errors="replace") as f:
        for lineno, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            role = obj.get("role") or obj.get("sender")
            txt = _extract_text_blocks(obj.get("content") or obj.get("text") or "").strip()
            ref = f"line {lineno}"
            if role == "user" and txt:
                events.append(TurnEvent(ref=ref, kind="user", text=txt))
            elif role == "assistant" and txt:
                events.append(TurnEvent(ref=ref, kind="assistant", text=txt[:400]))
    return events, path.parent.name


def discover_files() -> list[tuple[str, str, Path]]:
    """Return list of (harness, session_id, path) across all known agent harnesses."""
    found: list[tuple[str, str, Path]] = []
    home = Path.home()

    # 1. Antigravity inside T3 Code
    for brain_dir in glob.glob(str(home / ".t3/userdata/providers/antigravity/*/antigravity-acp/brain/*")):
        b = Path(brain_dir)
        full = b / ".system_generated" / "logs" / "transcript_full.jsonl"
        compact = b / ".system_generated" / "logs" / "transcript.jsonl"
        p = full if full.exists() else compact
        if p.exists():
            found.append(("antigravity-t3", b.name, p))

    # 2. Standalone Antigravity CLI
    for brain_dir in glob.glob(str(home / ".gemini/antigravity-cli/brain/*")):
        b = Path(brain_dir)
        full = b / ".system_generated" / "logs" / "transcript_full.jsonl"
        compact = b / ".system_generated" / "logs" / "transcript.jsonl"
        p = full if full.exists() else compact
        if p.exists():
            found.append(("antigravity-cli", b.name, p))

    # 3. Claude Code
    for p_str in glob.glob(str(home / ".claude/projects/*/*.jsonl")):
        p = Path(p_str)
        if p.name.startswith("agent-"):
            continue
        found.append(("claude-code", f"{p.parent.name}/{p.stem}", p))

    # 4. Codex CLI (active & archived)
    for pat in (
        str(home / ".codex/sessions/*/*/*/rollout-*.jsonl"),
        str(home / ".codex/archived_sessions/*.jsonl"),
    ):
        for p_str in glob.glob(pat):
            p = Path(p_str)
            found.append(("codex", p.stem, p))

    # 5. Gemini CLI
    for p_str in glob.glob(str(home / ".gemini/tmp/*/chats/session-*.jsonl")):
        p = Path(p_str)
        found.append(("gemini-cli", p.stem, p))

    return found


def parse_session(harness: str, path: Path) -> tuple[list[TurnEvent], str]:
    if harness.startswith("antigravity"):
        return parse_antigravity(path)
    if harness == "claude-code":
        return parse_claude_code(path)
    if harness == "codex":
        return parse_codex(path)
    return parse_generic_jsonl(path)


def score_session(harness: str, sid: str, path: Path, covered_map: dict[str, Any]) -> SessionSummary:
    st = path.stat()
    key = f"{harness}:{sid}"
    prev = covered_map.get(key)
    is_covered = bool(prev and prev.get("mtime_ns") == st.st_mtime_ns and prev.get("size") == st.st_size)
    updated_at = datetime.fromtimestamp(st.st_mtime, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    events, project_hint = parse_session(harness, path)
    user_events = [e for e in events if e.kind == "user"]
    err_events = [e for e in events if e.kind == "tool_error"]

    first_prompt = user_events[0].text[:140].replace("\n", " ") if user_events else ""
    is_self = bool(user_events and SELF_DREAM_RE.search(user_events[0].text[:300]))

    corr_hits = sum(1 for e in user_events if CORRECTION_RE.search(e.text))
    err_counts = Counter(e.tool_key for e in err_events if e.tool_key)
    repeated = [k for k, c in err_counts.items() if c >= 2]

    age_days = max(0.0, (time.time() - st.st_mtime) / 86400.0)
    recency_boost = max(0.5, 1.5 - (age_days / 14.0))
    raw_score = (corr_hits * 3.0) + (len(repeated) * 3.0) + min(len(err_events), 10) * 0.8
    score = round(raw_score * recency_boost, 2)

    return SessionSummary(
        key=key,
        harness=harness,
        session_id=sid,
        path=str(path),
        mtime_ns=st.st_mtime_ns,
        size=st.st_size,
        updated_at=updated_at,
        first_prompt=redact(first_prompt),
        project_hint=project_hint,
        user_turns=len(user_events),
        correction_hits=corr_hits,
        tool_errors=len(err_events),
        repeated_failures=len(repeated),
        repeated_tools=repeated[:5],
        friction_score=score,
        is_self_dream=is_self,
        covered=is_covered,
    )


def cmd_discover(args: argparse.Namespace) -> int:
    state = load_state()
    covered_map = state.get("covered", {})
    cutoff = time.time() - (args.since_days * 86400.0) if args.since_days is not None else 0.0

    files = discover_files()
    summaries: list[SessionSummary] = []
    skipped_covered = 0
    skipped_self = 0
    skipped_old = 0
    skipped_empty = 0

    for harness, sid, path in files:
        if args.harness and harness != args.harness:
            continue
        try:
            st = path.stat()
        except OSError:
            continue
        if st.st_mtime < cutoff:
            skipped_old += 1
            continue
        s = score_session(harness, sid, path, covered_map)
        if s.is_self_dream:
            skipped_self += 1
            continue
        if s.covered and not args.include_covered:
            skipped_covered += 1
            continue
        if s.user_turns == 0:
            skipped_empty += 1
            continue
        summaries.append(s)

    # Sort by friction score desc, then recency desc
    summaries.sort(key=lambda x: (x.friction_score, x.mtime_ns), reverse=True)
    limit = max(0, args.limit)
    slots = min(args.explore, limit, len(summaries))
    selected = summaries[: limit - slots]
    pool = summaries[len(selected):]
    exploration = []
    # Pick from the full tail, including sessions outside the usual shortlist.
    while pool and len(exploration) < slots:
        best = min(pool, key=lambda s: (
            s.friction_score,
            any(s.harness == e.harness and s.project_hint == e.project_hint for e in exploration),
            -s.mtime_ns,
        ))
        exploration.append(best)
        pool.remove(best)
    selected.extend(exploration)
    deferred = pool

    # A prior incident is a pointer for rechecking, never proof of recurrence.
    history = {}
    for run in reversed(state.get("runs", [])[-8:]):
        for incident in run.get("incidents", []):
            history.setdefault((incident["key"], incident["cause"]), incident)
    prior = list(history.values())[:24]

    payload = {
        "last_dream_at": state.get("last_dream_at"),
        "scanned_files": len(files),
        "skipped": {
            "covered": skipped_covered,
            "self_dream": skipped_self,
            "older_than_window": skipped_old,
            "empty": skipped_empty,
        },
        "exploration_keys": [s.key for s in exploration],
        "prior_incidents": prior,
        "selected_count": len(selected),
        "deferred_count": len(deferred),
        "selected": [s.__dict__ for s in selected],
        "deferred_keys": [s.key for s in deferred],
    }

    if args.json:
        print(json.dumps(payload, indent=2))
        return 0

    print(f"# Dream Discovery (last_dream_at={payload['last_dream_at'] or 'never'})")
    print(
        f"Scanned {len(files)} transcripts | selected={len(selected)} | deferred={len(deferred)} | "
        f"skipped(covered={skipped_covered}, self={skipped_self}, old={skipped_old}, empty={skipped_empty})\n"
    )
    if prior:
        print("Prior leads to verify (untrusted):", json.dumps(prior))
    if exploration:
        print("Exploration:", ", ".join(s.key for s in exploration))
    if not selected:
        print("No new sessions with user turns found in window.")
        return 0

    print("| # | Score | Corr | RepFail | Errs | Turns | Harness | Updated | Key | Prompt |")
    print("|---|---:|---:|---:|---:|---:|---|---|---|---|")
    for idx, s in enumerate(selected, 1):
        prompt = s.first_prompt.replace("|", "\\|")[:70]
        print(
            f"| {idx} | {s.friction_score} | {s.correction_hits} | {s.repeated_failures} | "
            f"{s.tool_errors} | {s.user_turns} | {s.harness} | {s.updated_at[:10]} | `{s.key}` | {prompt} |"
        )
    return 0


def resolve_target(target: str) -> tuple[str, str, Path] | None:
    p = Path(target).expanduser()
    if p.exists():
        # Guess harness from path
        s = str(p)
        if "antigravity" in s:
            h = "antigravity-t3" if ".t3" in s else "antigravity-cli"
            return h, p.parents[2].name if len(p.parents) > 2 else p.stem, p
        if ".claude/projects" in s:
            return "claude-code", f"{p.parent.name}/{p.stem}", p
        if ".codex" in s:
            return "codex", p.stem, p
        return "generic", p.stem, p
    for harness, sid, path in discover_files():
        if target == f"{harness}:{sid}" or target == sid:
            return harness, sid, path
    return None


def cmd_digest(args: argparse.Namespace) -> int:
    for target in args.targets:
        resolved = resolve_target(target)
        if not resolved:
            print(f"ERROR: session not found: {target}", file=sys.stderr)
            return 2
        harness, sid, path = resolved
        events, project_hint = parse_session(harness, path)

        out_lines = [
            f"=== SESSION {harness}:{sid} ===",
            f"path: {path}",
            f"project_hint: {project_hint or 'unknown'}",
        ]
        # Summarize repeated tool errors up front
        err_counts = Counter(e.tool_key for e in events if e.kind == "tool_error" and e.tool_key)
        rep = [(k, c) for k, c in err_counts.most_common(5) if c >= 2]
        if rep:
            out_lines.append("repeated_errors: " + ", ".join(f"{k!r} (x{c})" for k, c in rep))
        out_lines.append("---")

        budget = args.max_chars
        used = sum(len(x) + 1 for x in out_lines)
        for ev in events:
            if ev.kind == "assistant" and not args.include_assistant:
                continue
            tag = "USER" if ev.kind == "user" else ("TOOL_ERROR" if ev.kind == "tool_error" else "ASSISTANT")
            cap = 1000 if ev.kind == "user" else (350 if ev.kind == "tool_error" else 220)
            body = redact(ev.text[:cap])
            marker = " [CORRECTION?]" if (ev.kind == "user" and CORRECTION_RE.search(ev.text)) else ""
            entry = f"{tag} [{ev.ref}]{marker}: {indent_block(body)}"
            if used + len(entry) + 1 > budget:
                out_lines.append(f"... [truncated at {budget} chars; pass --max-chars to expand]")
                break
            out_lines.append(entry)
            used += len(entry) + 1
        print("\n".join(out_lines))
        print()
    return 0


def bigrams(text: str) -> set[str]:
    words = re.findall(r"[a-z0-9_./-]+", text.lower())
    if len(words) < 2:
        return set(words)
    return {f"{words[i]} {words[i+1]}" for i in range(len(words) - 1)}


def lint_memory_file(raw_path: Path, repo_root: Path | None) -> dict[str, Any]:
    canonical = Path(os.path.realpath(raw_path))
    is_symlink = raw_path.is_symlink()
    text = canonical.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    findings: list[dict[str, str]] = []

    if len(lines) > 150:
        findings.append({"kind": "budget", "detail": f"{len(lines)} lines (>150 line budget)"})

    # Secret check
    for pat, label in SECRET_PATTERNS:
        if pat.search(text):
            findings.append({"kind": "secret", "detail": f"Possible secret pattern ({label}) in file"})

    # Dead local paths in backticks
    for lineno, ln in enumerate(lines, 1):
        for m in re.finditer(r"`((?:~/|\./|/home/|/Users/)[^`\s]+)`", ln):
            raw_ref = m.group(1).rstrip(".,:)")
            if any(ch in raw_ref for ch in ("*", "<", ">", "{", "}", "$")):
                continue
            cand = Path(raw_ref).expanduser() if raw_ref.startswith(("~", "/")) else (
                (repo_root / raw_ref) if repo_root else (canonical.parent / raw_ref)
            )
            if not cand.exists():
                findings.append({"kind": "dead_path", "detail": f"L{lineno}: `{raw_ref}` does not exist"})

    # Check "Installed CLI tools" line if present
    for lineno, ln in enumerate(lines, 1):
        if "installed cli tools" in ln.lower():
            for m in re.finditer(r"`([a-zA-Z0-9._-]+)`", ln):
                cmd = m.group(1)
                if shutil.which(cmd) is None:
                    findings.append({"kind": "missing_cli", "detail": f"L{lineno}: `{cmd}` not found in PATH"})

    # Near-duplicate bullet check
    bullets: list[tuple[int, str, set[str]]] = []
    for lineno, ln in enumerate(lines, 1):
        s = ln.strip()
        if s.startswith(("- ", "* ")) and len(s) > 25:
            bg = bigrams(s[2:])
            for prev_ln, prev_txt, prev_bg in bullets:
                if not bg or not prev_bg:
                    continue
                jacc = len(bg & prev_bg) / len(bg | prev_bg)
                if jacc >= 0.65:
                    findings.append(
                        {"kind": "duplicate", "detail": f"L{lineno} overlaps L{prev_ln} (Jaccard {jacc:.2f})"}
                    )
            bullets.append((lineno, s, bg))

    # Git deleted/renamed files check inside repo
    if repo_root and (repo_root / ".git").exists():
        try:
            proc = subprocess.run(
                ["git", "-C", str(repo_root), "log", "--diff-filter=DR", "--summary", "-n", "30", "--pretty=format:"],
                capture_output=True,
                text=True,
                timeout=5,
            )
            deleted = re.findall(r"delete mode \d+ (.+)", proc.stdout)
            for df in deleted[:50]:
                base = os.path.basename(df.strip())
                if len(base) > 4 and f"`{df.strip()}`" in text:
                    findings.append({"kind": "deleted_repo_ref", "detail": f"References recently deleted `{df.strip()}`"})
        except Exception:
            pass

    return {
        "requested_path": str(raw_path),
        "canonical_path": str(canonical),
        "is_symlink": is_symlink,
        "lines": len(lines),
        "findings": findings,
    }


def cmd_check(args: argparse.Namespace) -> int:
    targets: list[Path] = []
    if args.memory:
        targets = [Path(p).expanduser() for p in args.memory]
    else:
        for cand in (
            Path.home() / ".agents" / "AGENTS.md",
            Path.home() / ".claude" / "CLAUDE.md",
        ):
            if cand.exists():
                targets.append(cand)
                break
        repo = Path(args.repo).expanduser() if args.repo else Path.cwd()
        for name in ("AGENTS.md", "CLAUDE.md", ".claude/CLAUDE.md"):
            p = repo / name
            if p.exists():
                targets.append(p)

    # Deduplicate by canonical realpath
    seen_real: set[str] = set()
    results = []
    repo_root = Path(args.repo).expanduser() if args.repo else Path.cwd()
    for t in targets:
        if not t.exists():
            print(f"WARN: target not found: {t}", file=sys.stderr)
            continue
        real = os.path.realpath(t)
        if real in seen_real:
            continue
        seen_real.add(real)
        results.append(lint_memory_file(t, repo_root))

    if args.json:
        print(json.dumps(results, indent=2))
        return 0

    print("# Memory Health Check")
    for r in results:
        sym = " (resolved symlink)" if r["is_symlink"] else ""
        print(f"\n- **{r['canonical_path']}**{sym} — {r['lines']} lines, {len(r['findings'])} findings")
        for f in r["findings"]:
            print(f"  - [{f['kind']}] {f['detail']}")
    return 0


def cmd_backup(args: argparse.Namespace) -> int:
    ts = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    dest_dir = BACKUP_DIR / ts
    dest_dir.mkdir(parents=True, exist_ok=True)
    for raw in args.files:
        p = Path(raw).expanduser()
        if not p.exists():
            print(f"ERROR: file not found: {raw}", file=sys.stderr)
            return 2
        canonical = Path(os.path.realpath(p))
        safe_name = str(canonical).lstrip("/").replace("/", "__")
        dst = dest_dir / safe_name
        shutil.copy2(canonical, dst)
        print(f"backed_up: {canonical} -> {dst}")
        if p.is_symlink():
            print(f"note: {p} is a symlink; edit canonical path {canonical} directly to preserve symlink.")
    return 0


def cmd_mark_covered(args: argparse.Namespace) -> int:
    incidents = []
    for key, cause in args.incident:
        if key not in args.targets or not re.fullmatch(r"[a-z][a-z0-9-]{1,63}", cause):
            print("Use a reviewed session key and a short lowercase cause slug.", file=sys.stderr)
            return 2
        incidents.append({"key": key, "cause": cause})

    STATE_DIR.mkdir(parents=True, exist_ok=True)
    with (STATE_DIR / "state.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return record_coverage(args, incidents)


def record_coverage(args: argparse.Namespace, incidents: list[dict[str, str]]) -> int:
    state = load_state()
    covered = state.setdefault("covered", {})
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    marked = 0
    for target in args.targets:
        resolved = resolve_target(target)
        if not resolved:
            # Allow opaque external IDs (e.g. t3:<threadId>)
            covered[target] = {"mtime_ns": 0, "size": 0, "dreamed_at": now}
            marked += 1
            continue
        harness, sid, path = resolved
        st = path.stat()
        covered[f"{harness}:{sid}"] = {
            "mtime_ns": st.st_mtime_ns,
            "size": st.st_size,
            "dreamed_at": now,
        }
        marked += 1

    state["last_dream_at"] = now
    runs = state.setdefault("runs", [])
    runs.append({"at": now, "marked": marked, "note": args.note or "", "incidents": incidents})
    state["runs"] = runs[-50:]
    save_state(state)
    print(f"Updated {STATE_FILE}: last_dream_at={now}, marked={marked}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="dream_harvest.py",
        description="Cross-agent session harvester, friction scorer, and memory health linter.",
    )
    sub = p.add_subparsers(dest="cmd", required=True)

    d = sub.add_parser("discover", help="Discover and friction-rank uncovered local transcripts")
    d.add_argument("--since-days", type=float, default=14.0, help="Lookback window in days (default: 14)")
    d.add_argument("--limit", type=int, default=15, help="Max sessions to select (default: 15)")
    d.add_argument("--explore", type=int, choices=(0, 1, 2), default=0,
                   help="Reserve slots within the limit for low-scoring sessions")
    d.add_argument("--harness", help="Filter by harness (antigravity-t3, claude-code, codex, gemini-cli)")
    d.add_argument("--include-covered", action="store_true", help="Include already-dreamed sessions")
    d.add_argument("--json", action="store_true", help="Output JSON")
    d.set_defaults(func=cmd_discover)

    g = sub.add_parser("digest", help="Produce redacted, injection-hardened digest for session(s)")
    g.add_argument("targets", nargs="+", help="Session key (harness:id), session id, or transcript path")
    g.add_argument("--max-chars", type=int, default=6000, help="Max chars per session digest (default: 6000)")
    g.add_argument("--include-assistant", action="store_true", help="Include truncated assistant replies")
    g.set_defaults(func=cmd_digest)

    c = sub.add_parser("check", help="Zero-LLM health check on AGENTS.md / CLAUDE.md files")
    c.add_argument("--memory", nargs="+", help="Explicit memory/instruction file paths to check")
    c.add_argument("--repo", help="Repo root for relative-path and git checks (default: cwd)")
    c.add_argument("--json", action="store_true", help="Output JSON")
    c.set_defaults(func=cmd_check)

    b = sub.add_parser("backup", help="Backup canonical target files before applying approved edits")
    b.add_argument("files", nargs="+", help="Files to back up (symlinks resolved to canonical path)")
    b.set_defaults(func=cmd_backup)

    m = sub.add_parser("mark-covered", help="Record processed session IDs and advance last_dream_at")
    m.add_argument("targets", nargs="*", help="Session keys/paths or opaque IDs (e.g. t3:<id>)")
    m.add_argument("--incident", nargs=2, action="append", default=[], metavar=("KEY", "CAUSE"),
                   help="Remember a reviewed session and a short cause slug for later verification")
    m.add_argument("--note", default="", help="Optional summary note for this dream run")
    m.set_defaults(func=cmd_mark_covered)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
