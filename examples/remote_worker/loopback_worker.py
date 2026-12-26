#!/usr/bin/env python3
"""Loopback reference worker for the OpForge 0.3.5 remote worker protocol.

The worker registers itself, refreshes its heartbeat, claims at most one
pending task per iteration, executes the built-in `echo` kind, and reports
success or failure through the HTTP protocol. It intentionally has no
authentication or TLS handling: the 0.3.5 skeleton is scoped to a trusted
127.0.0.1 loopback deployment.
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.request
from typing import Any


def build_descriptor(worker_id: str) -> dict[str, Any]:
    return {
        "schema_version": "1.0",
        "id": worker_id,
        "name": f"Loopback Reference Worker {worker_id}",
        "kind": "LocalProcess",
        "capabilities": {"cpu": True, "gpu": False},
        "max_parallel_steps": 1,
        "heartbeat_timeout_ms": 30000,
        "status": "Active",
        "registered_at": "0",
        "last_heartbeat_at": "0",
    }


def request_json(
    base: str,
    method: str,
    path: str,
    payload: dict[str, Any] | None = None,
    allowed_statuses: tuple[int, ...] = (200, 201),
) -> tuple[int, dict[str, Any]]:
    data = b""
    headers = {"Content-Type": "application/json"}
    if payload is not None:
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(
        base.rstrip("/") + path,
        data=data,
        method=method,
        headers=headers,
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            status = response.status
            raw = response.read().decode("utf-8")
    except urllib.error.HTTPError as error:
        status = error.code
        raw = error.read().decode("utf-8")
    try:
        parsed = json.loads(raw) if raw else {}
    except json.JSONDecodeError as error:
        raise RuntimeError(
            f"non-JSON response from {method} {path}: status={status} body={raw!r}"
        ) from error
    if status not in allowed_statuses:
        raise RuntimeError(
            f"{method} {path} failed with status {status}: {parsed}"
        )
    return status, parsed


def api_data(payload: dict[str, Any], context: str) -> Any:
    if not payload.get("ok"):
        raise RuntimeError(f"{context} returned ok=false: {payload}")
    return payload.get("data")


def run(args: argparse.Namespace) -> dict[str, Any]:
    base = args.server
    worker_id = args.worker_id
    register_status, _ = request_json(
        base,
        "POST",
        "/api/v1/workers",
        build_descriptor(worker_id),
        allowed_statuses=(201, 409),
    )
    outcomes: list[dict[str, Any]] = []
    claims = 0
    heartbeats = 0
    while args.once or claims < args.max_tasks:
        beat_status, _ = request_json(
            base,
            "POST",
            f"/api/v1/workers/{worker_id}/heartbeat",
            None,
            allowed_statuses=(200,),
        )
        assert beat_status == 200
        heartbeats += 1
        claim_status, claim_payload = request_json(
            base,
            "POST",
            f"/api/v1/workers/{worker_id}/tasks/claim",
            None,
            allowed_statuses=(200, 404),
        )
        if claim_status == 404:
            break
        task = api_data(claim_payload, "claim")
        claims += 1
        task_id = task["id"]
        kind = task["kind"]
        payload_text = task.get("payload", "")
        if kind == "echo":
            result = payload_text
            _, complete_payload = request_json(
                base,
                "POST",
                f"/api/v1/remote-tasks/{task_id}/complete",
                {"worker_id": worker_id, "result": result},
                allowed_statuses=(200,),
            )
            completed = api_data(complete_payload, "complete")
            outcomes.append(
                {
                    "task_id": task_id,
                    "kind": kind,
                    "status": completed["status"],
                    "result": completed.get("result"),
                }
            )
        else:
            error_message = f"unsupported task kind: {kind}"
            _, fail_payload = request_json(
                base,
                "POST",
                f"/api/v1/remote-tasks/{task_id}/fail",
                {"worker_id": worker_id, "error": error_message},
                allowed_statuses=(200,),
            )
            failed = api_data(fail_payload, "fail")
            outcomes.append(
                {
                    "task_id": task_id,
                    "kind": kind,
                    "status": failed["status"],
                    "error": failed.get("error"),
                }
            )
        if args.once:
            break
    return {
        "worker_id": worker_id,
        "register_status": register_status,
        "heartbeats": heartbeats,
        "processed": claims,
        "outcomes": outcomes,
    }


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="OpForge loopback reference remote worker (0.3.5 skeleton)",
    )
    parser.add_argument(
        "--server",
        required=True,
        help="Backend base URL, for example http://127.0.0.1:8080",
    )
    parser.add_argument(
        "--worker-id",
        default="loopback-worker",
        help="Worker identifier (safe identifier characters)",
    )
    parser.add_argument(
        "--once",
        action="store_true",
        help="Process at most one pending task and exit",
    )
    parser.add_argument(
        "--max-tasks",
        type=int,
        default=16,
        help="Maximum tasks to process when --once is not set",
    )
    args = parser.parse_args(argv)
    if args.max_tasks < 1:
        parser.error("--max-tasks must be >= 1")
    return args


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    try:
        summary = run(args)
    except Exception as error:  # noqa: BLE001 - CLI prints a single diagnostic
        print(f"loopback worker failed: {error}", file=sys.stderr)
        return 1
    print(json.dumps(summary, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))