# Morph development rules

1. Read this file, the current task in `tasks/`, `docs/STATUS.md` and `git status -sb` on resumption. Preserve existing changes.
2. 静止时像一款克制、精致的 Apple 原生工具，操作时才展现出丰富而自然的动态细节。 不操作时没有视觉负担，一旦使用，就能感受到每个动作都经过设计。 See [product principles](PRODUCT_PRINCIPLES.md).
3. Keep ordinary file actions in place, in a background-resident native macOS app with English product copy. Preserve originals, validate local output and respect Finder, focus and system permissions.
4. The two v0.4 specifications in [the master spec](V04_MASTER_SPEC.md) govern this release. Use [the roadmap](docs/V04_DEVELOPMENT.md) and [requirements ledger](docs/REQUIREMENTS_TRACEABILITY.md). Earlier milestone records describe their own versions.
5. Make routine decisions autonomously. Before major rewrites save a recoverable Git checkpoint. Run real builds, tests and interaction checks, record concrete evidence and limitations, update status and proceed.
6. Use zero-extra-cost tools and local engines. Do not grant system permissions, handle personal files, upload secrets, publish a release or modify system security.
7. Verify the authenticated owner and PRIVATE repository before normal pushes. Sync the v0.3 backlog on its original branch and v0.4 on `codex/v0.4-premium-interaction` only. Follow [sync policy](docs/GITHUB_SYNC_POLICY.md). Preserve all existing branches and history.
