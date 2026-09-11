# @mengyanggao/infomatrix

Small desktop downloader and launcher for [InfoMatrix](https://github.com/MengyangGao/infomatrix). Requires Node 22+. Supports macOS arm64/x64, Linux x64 and Windows x64.

```bash
npm install -g @mengyanggao/infomatrix
infomatrix
infomatrix --help
infomatrix --version
```

The version of this package selects the matching GitHub Release. Binaries are downloaded only on first launch and cached under `~/.cache/infomatrix-cli/<version>/<platform>-<arch>`. `INFOMATRIX_VERSION` selects another release; `INFOMATRIX_INSTALL_DIR` selects an installation directory. A nonempty directory without this installer's ownership marker is never replaced.

HTTPS downloads and checksums have time/size limits. Extraction rejects unsafe paths and links, and a new install is staged before replacing an owned previous one. SHA256 is checked against the same GitHub release account, not an independent trust root. The package does not remove macOS quarantine or bypass platform signing requirements.

The npm source here is 0.2.0 and requires matching published desktop artifacts before it can be used normally. For local installer tests, run `npm ci && npm test`; fixtures inject an offline transport. Publishing runs only after a reviewed GitHub Release is published. See [release documentation](../../docs/release.md).
