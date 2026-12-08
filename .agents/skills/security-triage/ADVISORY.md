# Writing a Puma security advisory

`scripts/publish-lint advisory FILE` checks the title, sections and metadata; its `--help` gives the layout. This file covers what it can't check.

Take tone and depth from Puma's published GHSAs, such as GHSA-2vqw-3mp8-cgmx and GHSA-qpgp-93vx-g8v8. Write as if the patched versions have already shipped. The reader is a Puma user who has seen nothing but this advisory.

- **Title:** `<Feature or component> <does what wrong> [leading to <impact>]`, as in "PROXY protocol v1 parser allows remote memory exhaustion".
- **Impact lede:** a reader who stops after the first sentence knows whether to act. It says what an attacker can do and what it costs the application; the rest says who is affected, as in "Clients can spoof their source IP when `set_remote_address proxy_protocol: :v1` is on and connections are persistent."
- **Details block:** everything a reader uses to check reachability in their own deployment: what Puma does, what it should do, what an attacker sends, an example request with Puma's response or log output, and the proxies tested.
- **Configurations:** the exact config that enables the bug. For an optional feature, say when it was added, with a link.
- **Patches:** one patched version per supported major. A config change that upgrading requires gets its own paragraph with example config.
- **Possible breakage:** the legitimate traffic or config the fix now rejects.
- **CVSS:** score the default config, unless only a non-default config is affected; then score that config and name it in Impact.
- **CWE:** smuggling is CWE-444. Resource exhaustion is CWE-400, or CWE-770 for a missing limit. Header injection is CWE-113. Spoofing is CWE-290 or CWE-345.

Once exploitability is proven, don't hedge about it. Say what is and isn't affected.
