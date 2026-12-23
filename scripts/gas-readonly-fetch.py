#!/usr/bin/env python3
# V6: GAS readonly fetcher (option C — self-hosted OAuth, minimum scopes)
#
# Requested scopes (and ONLY these):
#   https://www.googleapis.com/auth/script.projects.readonly
#   https://www.googleapis.com/auth/script.deployments.readonly
#
# Non-destructive by design: this script never calls any write method of the
# Apps Script API. It only invokes:
#   - projects.get, projects.getContent
#   - projects.versions.list, projects.versions.get
#   - projects.deployments.list, projects.deployments.get
#
# Output: writes fetched sources to ~/aps-gas-source/raw/ (head/HEAD-editor + each deployed version).
# Secrets: uses the user's own OAuth client (~/aps-gas-source/notes/oauth-client.json).
# Token:   stored at ~/aps-gas-source/notes/oauth-token.json (0600).
#
# Usage:
#   python3 scripts/gas-readonly-fetch.py <SCRIPT_ID>
#     SCRIPT_ID = the long id in https://script.google.com/.../d/<ID>/edit
#   On first run, opens the browser for consent (minimum 2 scopes).
#   Subsequent runs reuse the cached refresh token.

import json
import os
import sys
import stat
import warnings
from pathlib import Path
from typing import Optional

warnings.filterwarnings("ignore", category=FutureWarning)
warnings.filterwarnings("ignore", module="urllib3")

from google_auth_oauthlib.flow import InstalledAppFlow
from google.oauth2.credentials import Credentials
from google.auth.transport.requests import Request
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError

SCOPES = [
    "https://www.googleapis.com/auth/script.projects.readonly",
    "https://www.googleapis.com/auth/script.deployments.readonly",
]

GAS_DIR = Path.home() / "aps-gas-source"
NOTES_DIR = GAS_DIR / "notes"
RAW_DIR = GAS_DIR / "raw"
OAUTH_CLIENT = NOTES_DIR / "oauth-client.json"
OAUTH_TOKEN = NOTES_DIR / "oauth-token.json"


def die(msg: str, code: int = 1):
    print(f"[FATAL] {msg}", file=sys.stderr)
    sys.exit(code)


def ensure_dirs():
    GAS_DIR.mkdir(parents=True, exist_ok=True)
    NOTES_DIR.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(GAS_DIR, 0o700)
    except OSError:
        pass


def get_credentials() -> Credentials:
    """Load cached token or run installed-app OAuth flow once.

    Returns a credentials object whose refresh_token is cached to disk (0600).
    """
    ensure_dirs()
    creds: Optional[Credentials] = None
    if OAUTH_TOKEN.exists():
        try:
            creds = Credentials.from_authorized_user_file(str(OAUTH_TOKEN), SCOPES)
        except Exception as e:
            print(f"[WARN] 既存トークン読み込み失敗: {e}. 再認証します。", file=sys.stderr)
            creds = None

    if creds and creds.valid:
        return creds

    if creds and creds.expired and creds.refresh_token:
        try:
            creds.refresh(Request())
            _save_token(creds)
            return creds
        except Exception as e:
            print(f"[WARN] リフレッシュ失敗: {e}. 再認証します。", file=sys.stderr)
            creds = None

    if not OAUTH_CLIENT.exists():
        die(
            f"OAuth クライアント JSON が見つかりません: {OAUTH_CLIENT}\n"
            "      GCP Console で作成した 'Desktop' タイプの OAuth クライアントを\n"
            "      上記パスに保存してから再実行してください。\n"
            "      詳細手順: docs/GAS_READONLY_FETCH_GUIDE.md を参照"
        )

    # Verify client type is "installed" (Desktop app)
    with open(OAUTH_CLIENT) as f:
        client_cfg = json.load(f)
    if "installed" not in client_cfg:
        die(
            f"OAuth クライアント JSON の型が不正です (client_type='installed' が必要).\n"
            f"      GCP Console でクライアント ID を 'Desktop app' 型で作成してください."
        )

    flow = InstalledAppFlow.from_client_config(client_cfg, SCOPES)
    print("\n[AUTH] ブラウザを開きます. Google 認証画面で以下 2 スコープを承認してください:")
    for s in SCOPES:
        print(f"         - {s}")
    print("       書き込み系・デプロイ系の権限は一切要求しません.\n")

    creds = flow.run_local_server(port=0, open_browser=True)
    _save_token(creds)
    return creds


def _save_token(creds: Credentials):
    OAUTH_TOKEN.write_text(creds.to_json())
    try:
        os.chmod(OAUTH_TOKEN, 0o600)
    except OSError:
        pass
    print(f"[OK] 認証トークン保存: {OAUTH_TOKEN} (0600)")


def fetch_content(service, script_id: str, version_number: Optional[int] = None):
    kwargs = {"scriptId": script_id}
    if version_number is not None:
        kwargs["versionNumber"] = version_number
    return service.projects().getContent(**kwargs).execute()


def fetch_deployments(service, script_id: str):
    page_token = None
    all_depl = []
    while True:
        req = service.projects().deployments().list(scriptId=script_id, pageSize=50, pageToken=page_token)
        resp = req.execute()
        all_depl.extend(resp.get("deployments", []))
        page_token = resp.get("nextPageToken")
        if not page_token:
            break
    return all_depl


def fetch_versions(service, script_id: str):
    page_token = None
    all_ver = []
    while True:
        req = service.projects().versions().list(scriptId=script_id, pageSize=50, pageToken=page_token)
        resp = req.execute()
        all_ver.extend(resp.get("versions", []))
        page_token = resp.get("nextPageToken")
        if not page_token:
            break
    return all_ver


def dump_content(content: dict, out_dir: Path, label: str):
    out_dir.mkdir(parents=True, exist_ok=True)
    files = content.get("files", [])
    for f in files:
        name = f.get("name", "unknown")
        ftype = f.get("type", "SERVER_JS")
        ext = {
            "SERVER_JS": ".gs",
            "HTML": ".html",
            "JSON": ".json",
        }.get(ftype, ".txt")
        source = f.get("source", "")
        safe_name = name.replace("/", "_")
        (out_dir / f"{safe_name}{ext}").write_text(source)
    (out_dir / "__meta.json").write_text(json.dumps({
        "label": label,
        "scriptId": content.get("scriptId"),
        "fileCount": len(files),
        "filenames": [f.get("name") for f in files],
    }, indent=2))
    try:
        os.chmod(out_dir, 0o700)
    except OSError:
        pass
    print(f"[OK] {label}: {len(files)} ファイルを {out_dir}/ に保存")


def main():
    if len(sys.argv) != 2:
        print("Usage: python3 scripts/gas-readonly-fetch.py <SCRIPT_ID>", file=sys.stderr)
        sys.exit(2)
    script_id = sys.argv[1].strip()
    if not script_id or len(script_id) < 20:
        die("SCRIPT_ID が短すぎます. エディタ URL の '/d/<ID>/edit' の ID 部分を渡してください.")

    ensure_dirs()
    creds = get_credentials()
    service = build("script", "v1", credentials=creds, cache_discovery=False)

    print(f"\n=== GAS 読み取り: {script_id[:12]}...{script_id[-6:]} ===")

    # Project metadata
    try:
        proj = service.projects().get(scriptId=script_id).execute()
        print(f"[META] title: {proj.get('title')}")
        print(f"[META] parentId (Sheets): {proj.get('parentId') or '(unattached)'}")
        print(f"[META] createTime: {proj.get('createTime')} updateTime: {proj.get('updateTime')}")
        (NOTES_DIR / f"project-meta-{script_id[:12]}.json").write_text(json.dumps(proj, indent=2))
    except HttpError as e:
        die(f"projects.get 失敗 (スクリプトID または権限不足?): {e}")

    # HEAD editor content
    try:
        head = fetch_content(service, script_id, version_number=None)
        dump_content(head, RAW_DIR / "HEAD-editor", "HEAD (エディタ最新)")
    except HttpError as e:
        die(f"projects.getContent (HEAD) 失敗: {e}")

    # Versions list
    try:
        versions = fetch_versions(service, script_id)
        print(f"[VERSIONS] 全 {len(versions)} 件のバージョンが存在")
        (NOTES_DIR / f"versions-{script_id[:12]}.json").write_text(json.dumps(versions, indent=2))
    except HttpError as e:
        print(f"[WARN] projects.versions.list 失敗: {e}")
        versions = []

    # Deployments list (本番稼働バージョン特定)
    try:
        deployments = fetch_deployments(service, script_id)
        print(f"[DEPLOYMENTS] 全 {len(deployments)} 件のデプロイが存在")
        (NOTES_DIR / f"deployments-{script_id[:12]}.json").write_text(json.dumps(deployments, indent=2))
    except HttpError as e:
        print(f"[WARN] projects.deployments.list 失敗: {e}")
        deployments = []

    # Deployed version numbers (unique)
    deployed_ver_nums = set()
    for d in deployments:
        dc = d.get("deploymentConfig", {})
        vn = dc.get("versionNumber")
        if vn:
            deployed_ver_nums.add(int(vn))
    print(f"[DEPLOYED] アクティブなデプロイ済み versionNumber: {sorted(deployed_ver_nums) or '(なし)'}")

    # Fetch each deployed version's content
    for vn in sorted(deployed_ver_nums):
        try:
            vc = fetch_content(service, script_id, version_number=vn)
            dump_content(vc, RAW_DIR / f"deployed-v{vn}", f"デプロイ済み v{vn}")
        except HttpError as e:
            print(f"[WARN] v{vn} 取得失敗: {e}")

    print("\n=== 完了 ===")
    print(f"保存先: {RAW_DIR}/")
    print("次工程: bash scripts/gas-intake-scan.sh --from-fetch")


if __name__ == "__main__":
    main()
