# CLAUDE.md — Supply Chain Security Rules

> **Cross-tool note:** These package management rules also apply to other AI agents.
> An identical `AGENTS.md` is provided in this repository for Codex, Antigravity,
> and Cursor. `AGENTS.md` is the emerging cross-tool standard — Codex,
> Antigravity (v1.20.3+), and Cursor all read it natively.

## Package management

### npm is prohibited. Use pnpm only.

**Do NOT run any of the following commands:**
- `npm install`, `npm i`, `npm ci`, `npm add`
- `yarn install`, `yarn add`
- `npx <package>` (for packages not already installed)

**Instead, always use:**
- `pnpm install` (respects lockfile, lifecycle scripts blocked by default in v10+)
- `pnpm add <package>` (when adding new dependencies)
- `pnpm dlx <package>` (instead of npx)

**Why:** npm executes postinstall scripts by default, which is the primary attack vector in supply chain compromises (e.g., axios March 2026 incident). pnpm v10+ blocks lifecycle scripts by default via the build-script approval model (`onlyBuiltDependencies` / `pnpm approve-builds`).

**If pnpm is not available:** Install it first with `corepack enable && corepack prepare pnpm@latest --activate`. Do NOT fall back to npm.

### Python: pip install requires hashes

**Do NOT run:**
- `pip install <package>` (without lockfile or hashes)
- `pip install -r requirements.txt` (if requirements.txt lacks hashes)

**Instead, always use:**
- `pip install --require-hashes --only-binary :all: -r requirements.txt`
- `pip-sync requirements.txt` (if pip-tools is available)

**Why:** `--require-hashes` ensures every package matches a known-good hash. `--only-binary :all:` prevents source builds, eliminating the `setup.py` arbitrary code execution path.

**When adding a new Python package:** Do not install it directly. Instead, add it to `requirements.in` and notify the human operator to run `pip-compile` and review the output before committing.

### Adding new dependencies requires human approval

**Never add a new package to the dependency tree without explicit human approval.** This applies to both direct and transitive dependencies.

When you need a new package:
1. State which package you need and why
2. Wait for the human to approve
3. The human will add it to the lockfile
4. Only then may you use it

This is a hard rule, not a suggestion. Supply chain attacks exploit the moment of first installation. Human review at this stage is the most effective gate.

## Environment verification

Before running any install command, verify the environment is correctly configured:

```bash
# Verify pnpm is available (not npm)
which pnpm  # should return a path

# Verify .npmrc has ignore-scripts
cat .npmrc  # should contain ignore-scripts=true

# Verify Corepack is encouraging pnpm
cat package.json | grep packageManager  # should show pnpm
```

If any of these checks fail, stop and notify the human operator.
