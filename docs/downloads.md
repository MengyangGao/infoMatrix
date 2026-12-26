# InfoMatrix 0.3.0 · 下载与安装

InfoMatrix 把订阅、保存的网页和随想放在本机。无需账号，可离线搜索已保存的正文。首次获取网页和刷新订阅需要联网。

**[打开 GitHub 下载页](https://github.com/MengyangGao/infoMatrix/releases/tag/preview-0.3.0-2)** · [查看版本变更](../CHANGELOG.md) · [源代码与构建](../README.md#quick-start)

这是面向试用者的预览版。桌面端支持中文界面，安装前先看下表的系统和签名说明。普通用户无需下载源码、清单以及所有平台的附件。

| 设备 | 选择一个文件 | 安装与限制 |
| --- | --- | --- |
| Apple 芯片或 Intel Mac，macOS 14 及以上 | [DMG](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-macos.dmg) 或 [ZIP](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-macos.zip) | 打开磁盘映像或解压，将应用拖到“应用程序”。只有本地临时签名，未经 Apple 公证，系统可能阻止打开。若被阻止，请使用源码构建或等待公证版。 |
| Windows x64 | [便携版 ZIP](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-windows-x64.zip) | 解压整个文件夹，运行 InfoMatrix.exe。保留同目录的 DLL 和 data 文件夹。此包未经发布者签名。 |
| Ubuntu 24.04 x64 | [DEB](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-linux-x64.deb) 或 [tar.gz](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-linux-x64.tar.gz) | 在下载目录执行 `sudo apt install ./InfoMatrix-linux-x64.deb`。免安装版解压后运行 `./InfoMatrix-linux/InfoMatrix`，同样需要 GTK 和兼容的 glibc。 |
| Android 7.0 及以上 | [正式密钥签名 APK](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.apk) | 用于直接下载安装。旧测试版使用不同签名，切换前请先阅读下方备份说明。 |
| iOS 开发者 | [模拟器 ZIP](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-iOS-simulator.zip) | 仅支持 Xcode 模拟器。解压后使用 `xcrun simctl install booted InfoMatrix-iOS.app`。目前没有 iPhone 真机安装包。 |

## Android 安装与签名核验

首次安装请选择 `InfoMatrix-android-release.apk`。旧的 `-preview.apk` 和测试 AAB 仅供开发验证。APK 使用长期发布密钥签名，产品仍处于 0.3.0 预览阶段，尚未上架应用商店。

两种签名不能互相覆盖。已安装 0.3.0 测试版时，请先导出完整 JSON 到应用外的位置，再通过恢复入口检查备份计数并取消。确认保留了可用副本再切换版本。不要卸载存有唯一数据的旧版。若旧版仅支持 OPML，导出的订阅不含随想和阅读进度。

- [APK 校验清单](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.SHA256SUMS) · [公钥证书](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.cer) · [签名记录](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.json)
- 发布证书 SHA-256 为 `d2e974869d5927f85af67727d3a22df4964690f517c0013826b934ca34c7e99a`。校验时请使用 `apksigner verify --verbose --print-certs InfoMatrix-android-release.apk`，无需安装证书。

## 初次使用

1. 打开应用，在订阅输入框粘贴 RSS、Atom、JSON Feed 或网站地址。网站提供多个订阅时，选择需要的频道。
2. 无需连接任何服务也可以先写一条随想。用正文里的中文词语搜索，给重要条目加星或放入稍后读。
3. 要离线阅读网页，请先联网获取全文。只保存链接不保证离线时能读到正文。
4. 在更多操作中选择 **资料库备份与恢复**，导出 JSON，保存在可信位置。订阅、文章、随想、阅读状态和同步记录均可能含有私密信息，备份未经加密。

## 升级和迁移

- 从 0.1.5 升级前，先退出所有正在使用这个资料库的应用，复制整个资料库目录，包括可能存在的 WAL 和 SHM 文件，妥善保留原件。旧版的 OPML 只能迁移订阅。数据库升级为单向操作。
- 桌面旧库通常位于用户主目录的 `.infomatrix/infomatrix.db`。新库默认位于 macOS 的 `~/Library/Application Support/InfoMatrix`、Windows 的 `%LOCALAPPDATA%\InfoMatrix` 或 Linux 的 `${XDG_DATA_HOME:-~/.local/share}/InfoMatrix`。显式配置的 `INFOMATRIX_DB_PATH` 优先。
- 从 0.3.0 迁移到新设备时，先从旧设备导出 JSON。新设备上请在添加任何内容或修改设置前打开恢复功能。程序会在内存中试恢复并展示条目数。确认后才写入空资料库。取消、文件损坏或目标库已有数据时均不会合并或替换现有内容。
- 备份上限为 64 MiB 和 20 万行数据库记录。迁移后检查订阅分组、全文、随想及星标，核实无误再处理原设备。较大资料库请参阅[完整备份说明](data-model.md#data-directories-and-backups)。

## 验证下载

下载页为每个平台提供 `.SHA256SUMS` 和 `.manifest.json`。使用以下命令之一，核对下载文件的摘要与对应清单。摘要能帮助发现下载损坏，不能替代发布者证书。

```bash
# macOS
shasum -a 256 InfoMatrix-macos.dmg
# Linux
sha256sum InfoMatrix-linux-x64.deb
```

```powershell
Get-FileHash -Algorithm SHA256 .\InfoMatrix-windows-x64.zip
```

出现问题时，可[提交问题](https://github.com/MengyangGao/infoMatrix/issues/new)并附系统版本、安装包文件名和复现步骤。请勿上传个人资料库、订阅密钥或完整备份。

## 用 Homebrew 安装 macOS 预览版

首次安装用下面两条命令。这个第三方 tap 直接指向 InfoMatrix 源码仓库，第二条命令指定单个软件包。无需另行安装 GitHub CLI 或登录 GitHub。

```bash
brew tap mengyanggao/infomatrix https://github.com/MengyangGao/infoMatrix.git
brew install --cask mengyanggao/infomatrix/infomatrix@preview
```

安装前先备份资料库。预览版和稳定版都使用 `InfoMatrix.app`，只能保留一个。若“应用程序”中已有手动安装版，先核对版本与备份，避免强制覆盖。这个渠道不会替代 Apple 的公证。若系统拦截启动，可先用源码构建或等待公证版本。

已通过 Homebrew 安装后，可在新版本发布时更新。

```bash
brew update
brew upgrade --cask mengyanggao/infomatrix/infomatrix@preview
```

以下命令只卸载预览版应用，不要求清除资料库。

```bash
brew uninstall --cask mengyanggao/infomatrix/infomatrix@preview
```

不带 `@preview` 的 `infomatrix` 仍为旧稳定版。已升级的资料库不支持直接降级。预览版验证记录见 [Homebrew 安装测试](https://github.com/MengyangGao/infoMatrix/actions/runs/51893087522)。
