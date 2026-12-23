#!/usr/bin/python3
import json
import os
import sys
import time


def main() -> None:
    try:
        raw = sys.stdin.read()
        payload = json.loads(raw) if raw.strip() else {}
        if not isinstance(payload, dict):
            payload = {}

        workspace_paths = payload.get("workspacePaths")
        workspace = ""
        if isinstance(workspace_paths, list) and workspace_paths:
            first = workspace_paths[0]
            if isinstance(first, str) and first.strip():
                workspace = first.strip()

        if not workspace:
            cwd = payload.get("cwd")
            if isinstance(cwd, str) and cwd.strip():
                workspace = cwd.strip()

        workspace_name = os.path.basename(workspace.rstrip("/")) if workspace else ""
        event = str(payload.get("hookEventName") or "").strip()
        model_name = str(payload.get("modelName") or "").strip()
        conversation_id = str(payload.get("conversationId") or "").strip()

        if event == "PreInvocation":
            status = "running"
        elif event in ("Stop", "SessionStart"):
            status = "idle"
        else:
            status = "idle"

        config_dir = os.path.expanduser("~/.config/agy-touchbar")
        os.makedirs(config_dir, exist_ok=True)
        state_path = os.path.join(config_dir, "state.json")

        # Preserve last known workspace if this event didn't supply one.
        if not workspace and os.path.exists(state_path):
            try:
                with open(state_path, "r", encoding="utf-8") as existing_file:
                    existing = json.load(existing_file)
                if isinstance(existing, dict):
                    workspace = str(existing.get("workspace") or "")
                    workspace_name = str(existing.get("workspaceName") or "")
            except Exception:
                pass

        state = {
            "workspace": workspace,
            "workspaceName": workspace_name,
            "modelName": model_name,
            "event": event,
            "status": status,
            "conversationId": conversation_id,
            "updatedAt": time.time(),
        }

        tmp_path = f"{state_path}.tmp.{os.getpid()}"
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump(state, f, ensure_ascii=False, indent=2)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp_path, state_path)
    except Exception:
        # Always fail safe so we never disrupt Antigravity hooks.
        pass
    finally:
        sys.stdout.write("{}\n")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
