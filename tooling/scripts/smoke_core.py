#!/usr/bin/env python3
"""Exercise the real C ABI with an isolated database and loopback RSS/HTML server."""

from __future__ import annotations

import argparse
from contextlib import closing
import ctypes
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sqlite3
import sys
import tempfile
import threading


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    library_name = {"darwin": "libffi_bridge.dylib", "win32": "ffi_bridge.dll"}.get(
        sys.platform, "libffi_bridge.so"
    )
    default_library = (
        Path(__file__).resolve().parents[2] / "core" / "target" / "debug" / library_name
    )
    parser.add_argument("--library", type=Path, default=default_library)
    parser.add_argument("--report", type=Path)
    parser.add_argument(
        "--demo-db",
        type=Path,
        help="Also seed a separate, explicitly selected demo database",
    )
    parser.add_argument(
        "--serve",
        action="store_true",
        help="Keep the fixture server available until interrupted",
    )
    args = parser.parse_args()
    library = ctypes.CDLL(str(args.library.resolve()))
    release = library.infomatrix_core_free_string
    release.argtypes = [ctypes.c_void_p]
    release.restype = None

    def call(name: str, payload: dict | None = None, *, expect_ok: bool = True):
        function = getattr(library, "infomatrix_core_" + name + "_json")
        function.restype = ctypes.c_void_p
        function.argtypes = [] if payload is None else [ctypes.c_char_p]
        ptr = function() if payload is None else function(json.dumps(payload).encode())
        assert ptr, name
        try:
            envelope = json.loads(ctypes.string_at(ptr))
        finally:
            release(ptr)
        assert envelope["ok"] is expect_ok, (name, envelope)
        return envelope["data"] if expect_ok else envelope["error"]

    failures: set[str] = set()
    conditional = []

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path in failures:
                self.send_response(503)
                self.end_headers()
                return
            if self.path == "/favicon.ico":
                self.send_response(204)
                self.end_headers()
                return
            if self.path.startswith("/article"):
                body = (
                    "<html><head><title>Reading offline</title></head><body><article><h1>Reading offline</h1><p>"
                    + "A local reading library keeps saved text and reading state on your device. "
                    * 8
                    + "</p><pre><code>let answer = 42;</code></pre></article></body></html>"
                ).encode()
                mime = "text/html; charset=utf-8"
            else:
                if self.headers.get("If-None-Match") == '"fixture-1"':
                    conditional.append(self.path)
                    self.send_response(304)
                    self.end_headers()
                    return
                title = (
                    "Engineering Journal" if self.path == "/a.xml" else "Open Web Notes"
                )
                body = f"""<rss version="2.0"><channel><title>{title}</title><link>{origin}</link><description>Local test fixtures</description>
                <item><guid>1</guid><title>Building a library that works offline</title><link>{origin}/article{self.path[1]}</link>
                <pubDate>Thu, 10 Sep 2026 09:00:00 +0000</pubDate><description><![CDATA[<p>Keep the source, save useful context, and return when you have time.</p>]]></description></item></channel></rss>""".encode()
                mime = "application/rss+xml"
            self.send_response(200)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("ETag", '"fixture-1"')
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *_):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    origin = f"http://127.0.0.1:{server.server_port}"
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    checks = []
    try:
        meta = call("meta")
        assert meta["api_version"] == 4
        with tempfile.TemporaryDirectory(prefix="infomatrix-core-smoke-") as tmp:
            path = str(Path(tmp) / "library.sqlite")

            def dbcall(name, **payload):
                return call(name, {"db_path": path, **payload})

            created = dbcall(
                "create_entry",
                kind="note",
                source_kind="manual",
                title="Notes",
                content_text="First draft",
            )
            item_id = created["id"]
            dbcall("patch_item_state", item_id=item_id, is_starred=True)
            updated = dbcall(
                "update_note",
                item_id=item_id,
                title="本地优先",
                content_text="离线保存资料\n  保留缩进",
            )
            assert updated["is_starred"] and updated["content_text"].endswith(
                "\n  保留缩进"
            )
            assert len(dbcall("list_entries", q="保存", kind="note")) == 1
            dbcall("delete_entry", item_id=item_id)
            assert dbcall("list_entries", kind="note") == []
            checks.append("note create/edit/search/star/delete through the real C ABI")
            feeds = [
                dbcall("subscribe_input", input_url=origin + path)["feed_id"]
                for path in ["/a.xml", "/b.xml"]
            ]
            entries = dbcall("list_entries")
            assert len(entries) == 2 and len({item["id"] for item in entries}) == 2
            checks.append("equal GUIDs in different subscriptions remain separate")
            selected = dbcall("list_items", feed_id=feeds[0])[0]
            dbcall("fetch_fulltext", item_id=selected["id"])
            dbcall("refresh_feed", feed_id=feeds[0])
            assert (
                "let answer = 42;"
                in dbcall("get_entry", item_id=selected["id"])["content_text"]
            )
            assert "/a.xml" in conditional
            checks.append("HTTP 304 and cached full text retention")
            with closing(sqlite3.connect(path)) as conn, conn:
                conn.execute(
                    "UPDATE feeds SET next_scheduled_fetch_at='2000-01-01T00:00:00Z'"
                )
            failures.add("/a.xml")
            result = dbcall("refresh_due", limit=10)
            assert result["refreshed_count"] == 1 and result["failed_count"] == 1, (
                result
            )
            with closing(sqlite3.connect(path)) as conn, conn:
                count, scheduled = conn.execute(
                    "SELECT failure_count, next_scheduled_fetch_at FROM feeds WHERE id=?",
                    (feeds[0],),
                ).fetchone()
                assert count == 1 and scheduled > "2000-01-01"
            checks.append(
                "one failed feed is recorded and does not abort the due batch"
            )
            failures.clear()
            backup = dbcall("export_backup")["archive_json"]
            restored_path = Path(tmp) / "restored.sqlite"
            preview = call("preview_backup", {"db_path": str(restored_path), "archive_json": backup})
            assert not restored_path.exists()
            assert preview["feeds"] == 2 and preview["entries"] == 2
            call("preview_backup", {"db_path": str(restored_path), "archive_json": "{}"}, expect_ok=False)
            assert not restored_path.exists()
            checks.append("valid and invalid backup previews leave the target database untouched")
            restored = call("restore_backup", {"db_path": str(restored_path), "archive_json": backup})
            assert restored["feeds"] == 2 and restored["entries"] == 2
            restored_detail = call("get_entry", {"db_path": str(restored_path), "item_id": selected["id"]})
            assert "let answer = 42;" in restored_detail["content_text"]
            assert call("list_entries", {"db_path": str(restored_path), "q": "answer"})
            rejected = call("restore_backup", {"db_path": str(restored_path), "archive_json": backup}, expect_ok=False)
            assert "empty library" in rejected
            checks.append("portable backup preserves subscriptions/full text/search and rejects overwriting an existing library")

        if args.demo_db:
            demo = args.demo_db.resolve()
            if demo.exists():
                raise FileExistsError(f"Refusing to replace {demo}")
            demo.parent.mkdir(parents=True, exist_ok=True)

            def demo_call(name, **payload):
                return call(name, {"db_path": str(demo), **payload})

            for suffix in ["/a.xml", "/b.xml"]:
                feed_id = demo_call("subscribe_input", input_url=origin + suffix)[
                    "feed_id"
                ]
                demo_call("update_feed", feed_id=feed_id, auto_full_text=False)
            demo_call(
                "create_entry",
                kind="note",
                source_kind="manual",
                title="A calmer place to read",
                content_text="Capture a thought. Save a useful page. Return to it later.\n\nInfoMatrix keeps the reading library on this device.\n\n- RSS and Atom subscriptions\n- Saved pages with offline text\n- Notes, search and reading state",
            )
            demo_call(
                "create_entry",
                kind="note",
                source_kind="manual",
                title="本地优先的阅读笔记",
                content_text="把阅读与思考放在一起。\n\n订阅、稍后读与随想都保存在本地。\n不必连接云端，也可以继续搜索和编辑。",
            )
            page = demo_call(
                "create_entry",
                kind="bookmark",
                source_kind="web",
                title="Reading offline",
                source_url=origin + "/article",
                canonical_url=origin + "/article",
            )
            demo_call(
                "patch_item_state",
                item_id=page["id"],
                is_saved_for_later=True,
                is_starred=True,
            )
            with closing(sqlite3.connect(demo)) as conn, conn:
                conn.execute(
                    "UPDATE feeds SET next_scheduled_fetch_at='2099-01-01T00:00:00Z'"
                )
            print("Demo database:", demo, flush=True)
        report = {
            "core": meta,
            "checks": checks,
            "fixture_scope": "isolated SQLite and loopback HTTP only",
        }
        if args.report:
            args.report.parent.mkdir(parents=True, exist_ok=True)
            args.report.write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report, indent=2), flush=True)
        if args.serve:
            print("Fixture server:", origin, flush=True)
            threading.Event().wait()
    except KeyboardInterrupt:
        pass
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=2)


if __name__ == "__main__":
    main()
