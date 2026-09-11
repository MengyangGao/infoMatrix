# Security

Report vulnerabilities privately to **gao.mengyang@outlook.com** with reproduction steps and affected versions. Avoid placing private feed URLs, tokens, databases or article contents in a public issue. This is a personal project without a guaranteed security response SLA; fixes target the maintained branch.

## Data and network boundaries

The library is local SQLite data, not an encrypted vault. Device filesystem permissions and disk encryption protect it. There is no analytics or crash-reporting service in the app. CloudKit, if enabled on a properly signed Apple build, uploads supported mutation events and their contents to the user's Apple account.

Feeds and webpages are untrusted. The Rust fetch path bounds feed/page bodies to 8 MiB and icons to 512 KiB, handles timeouts, and restricts supplied URLs to HTTP(S). It honors system proxy configuration. This is a personal reader: local/private-network URLs are allowed; it is not a hardened multi-user URL-fetching service. Do not expose the optional API to an untrusted network.

Apple reading HTML is sanitized, uses a restrictive content security policy, disables JavaScript, and blocks remote images by default. Loading remote images or opening a page contacts its publisher and may reveal the device IP. Flutter renders local text. Neither shell guarantees protection against all malicious document/parser bugs.

The optional server binds to loopback by default; remote binds require explicit opt-in and a token. It does not provide TLS termination. Native C ABI calls catch unwind panics and return errors, but memory exhaustion and process aborts are outside that guarantee.

## Distribution

The npm downloader uses HTTPS, checks the release SHA256, rejects unsafe extraction paths/links, and stages replacement before swapping its own installation. Checksums protect integrity relative to the same release account; they are not independent publisher authentication. The installer never needs administrator access.

Release manifests distinguish unsigned, development, ad-hoc, signed and notarized artifacts. Do not describe a preview as store-ready. Keep certificates, profiles, keystores, tokens and personal databases outside Git. GitHub signing helpers use temporary runner storage and cleanup; no signing credentials are supplied with the source.
