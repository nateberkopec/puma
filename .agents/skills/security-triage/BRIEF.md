# Pitching a claim

The maintainer knows Puma's Ruby code well. Assume no deep knowledge of HTTP, TLS, or the RFCs: where a call depends on protocol mechanics, explain them from first principles in a few plain sentences, with a byte-level example.

Don't draft replies to the reporter: the maintainer writes those.

## Sections, in order

1. **What the report alleges**, without judging it yet.
2. **Background**: only the mechanics the rest needs.
3. **Evidence**: the exact commands and trimmed output, on `main` and each affected release.
4. **Scope**: the attacker, the reachable path with file:line references, and the quoted `governance/SECURITY.md` clause. For DoS, a cost table: attacker effort, Puma's work or retained resource, who else is hit, how long it lasts, how Puma recovers, and any existing limit on the path.
5. **Versions**: the commit and PR that introduced the bug, and the affected releases.
6. **CVSS 4.0**: the vector, with one line of reasoning per metric. Skip it if the claim is out of scope.
7. **What would change the call**: the evidence that would flip it, and whether you have tested it.
8. **Recommendation**: close, public bug, or advisory, in one line, then why.
9. **Links**: built only from IDs you have.

For several claims, open with a table ordered from easiest decision to hardest.
