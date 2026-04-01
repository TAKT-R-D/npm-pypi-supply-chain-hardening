# npm / PyPI Supply Chain Attacks — Response Guide & Hardening Templates (March 2026)

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**Created:** 2026-04-01  
**Audience:** Development teams using PHP / JavaScript・TypeScript / Python

## Quick Start — Copy Templates to Your Project

This repository provides ready-to-use configuration templates. Copy them into your project root:

```bash
# Clone and copy templates
git clone https://github.com/TAKT-R-D/npm-pypi-supply-chain-hardening.git
cp npm-pypi-supply-chain-hardening/templates/CLAUDE.md   your-project/CLAUDE.md
cp npm-pypi-supply-chain-hardening/templates/AGENTS.md   your-project/AGENTS.md
cp npm-pypi-supply-chain-hardening/templates/.npmrc       your-project/.npmrc

# pip.conf goes to your home directory (global)
# macOS / Linux:
cp npm-pypi-supply-chain-hardening/templates/pip.conf ~/.config/pip/pip.conf
# Windows:
# copy npm-pypi-supply-chain-hardening\templates\pip.conf %APPDATA%\pip\pip.ini
```

### What's in the templates

| File                                         | Purpose                                                               | Where to place             |
| -------------------------------------------- | --------------------------------------------------------------------- | -------------------------- |
| [`templates/CLAUDE.md`](templates/CLAUDE.md) | AI agent rules for Claude Code                                        | Project root               |
| [`templates/AGENTS.md`](templates/AGENTS.md) | AI agent rules for Codex / Antigravity / Cursor (cross-tool standard) | Project root               |
| [`templates/.npmrc`](templates/.npmrc)       | npm hardening (`ignore-scripts=true`, `save-exact=true`)              | Project root or `~/.npmrc` |
| [`templates/pip.conf`](templates/pip.conf)   | pip hardening (`require-hashes=true`, `only-binary=:all:`)            | `~/.config/pip/pip.conf`   |

### Not an engineer? Use the guided scan tool

If you or your team members use AI coding tools (Claude Code, Codex, Antigravity, Cursor) but are not familiar with the command line, use the **scan tool for non-engineers** instead:

👉 **[scan-tool-for-non-engineer/](scan-tool-for-non-engineer/README.md)**

It walks you through everything interactively via Claude.ai — no technical knowledge required.

---

## Executive Summary

In the span of roughly two weeks (March 19–31, 2026), multiple coordinated supply chain attacks compromised some of the most widely used open-source packages across the npm and PyPI ecosystems. These attacks share a common pattern: hijacked maintainer accounts publishing malicious versions through official channels, making them indistinguishable from legitimate releases at first glance.

This guide is structured in seven parts:

1. **axios (npm)** — March 31. Compromised maintainer account published versions containing a cross-platform RAT
2. **TeamPCP Campaign (PyPI + GitHub Actions)** — March 19–27. Cascading attacks across Trivy, Checkmarx KICS, LiteLLM, and Telnyx
3. **Remediation** — What to do if compromise is confirmed
4. **Prevention measures** — Applicable across npm, PyPI, Composer, and CI/CD pipelines
5. **Audit your own machine** — Do not wait for official announcements. Proactively scan your dev machine for compromised packages and transitive dependencies
6. **Hardening AI Agent environments** — Prevent AI coding agents (Claude Code, Codex, etc.) from introducing supply chain risks through uncontrolled package installations
7. **Ongoing monitoring and operations** — Lockfile review, SBOM generation, provenance verification, and continuous audit cycles

---

## Part 1: axios npm Compromise

### What Happened

On March 31, 2026 (UTC 00:21–03:15), the npm account of the lead axios maintainer was hijacked, and two malicious versions were published as official packages. axios is the most widely used JavaScript HTTP client library with approximately 100 million weekly downloads.

The attacker stole a long-lived npm access token and published directly to the npm registry, completely bypassing the project's GitHub Actions CI/CD pipeline. The malicious releases lack the OIDC provenance and SLSA build attestations present on all legitimate releases.

### Affected Versions

| Package         | Malicious Versions     | Safe Versions               |
| --------------- | ---------------------- | --------------------------- |
| axios           | **1.14.1**, **0.30.4** | 1.14.0, 0.30.3              |
| plain-crypto-js | **4.2.1**              | — (should not exist at all) |

The malicious versions were removed from npm within approximately 2–3 hours. **Running `npm install axios` now will install a safe version.**

### Attack Flow

1. Attacker hijacked the maintainer's npm account and changed the email to a ProtonMail address
2. ~18 hours earlier, published a clean "decoy" package `plain-crypto-js@4.2.0` to build registry history
3. Injected a RAT dropper via postinstall hook in `plain-crypto-js@4.2.1`
4. Published `axios@1.14.1` (latest tag) and `axios@0.30.4` (legacy tag) using the hijacked account
5. On `npm install`, `plain-crypto-js` was automatically installed and the postinstall script dropped a platform-specific RAT
6. The malware deleted itself and replaced its own `package.json` with a clean decoy to erase forensic traces

**From `npm install` to full compromise: approximately 15 seconds. No user interaction required.**

### Important Note for PHP Projects

Even if your primary stack is PHP, you likely have npm dependencies for frontend tooling (webpack, Vite, Laravel Mix, etc.). The Huntress investigation confirmed that the malware propagated through any package that transitively depended on axios — including a WordPress module found nested deep inside `node_modules`. **Check your JavaScript/TypeScript dependencies even in PHP-centric projects.**

### Impact Assessment

#### Step 1: Check Lockfiles (All OS)

Search your project's `package-lock.json` / `yarn.lock` / `pnpm-lock.yaml`.

```bash
# package-lock.json
grep -r "axios.*1\.14\.1\|axios.*0\.30\.4\|plain-crypto-js" package-lock.json

# yarn.lock
grep -r "axios.*1\.14\.1\|axios.*0\.30\.4\|plain-crypto-js" yarn.lock

# Search across all projects under home directory
# Mac / Linux
find ~ -name "package-lock.json" -exec grep -l "plain-crypto-js" {} \;

# Windows (PowerShell)
Get-ChildItem -Path $HOME -Recurse -Filter "package-lock.json" -ErrorAction SilentlyContinue |
  Select-String -Pattern "plain-crypto-js" | Select-Object -Unique Path
```

#### Step 2: Check node_modules (All OS)

```bash
# Mac / Linux
find ~ -path "*/node_modules/plain-crypto-js" -type d 2>/dev/null

# Windows (PowerShell)
Get-ChildItem -Path $HOME -Recurse -Directory -Filter "plain-crypto-js" -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match "node_modules" }
```

> **Note:** The malware replaces its own `package.json` with a clean copy, so the `plain-crypto-js` folder may appear harmless on inspection. **The folder's existence alone is evidence of compromise.**

#### Step 3: Check OS-specific RAT Artifacts

The malware detects the host OS and drops a platform-specific payload.

**macOS:**

```bash
# Check for RAT binary
ls -la /Library/Caches/com.apple.act.mond

# Check running processes
ps aux | grep -i "com.apple.act.mond"

# Check for suspicious osascript activity (attack chain: osascript → curl → com.apple.act.mond)
ps aux | grep osascript
```

The RAT is saved as `/Library/Caches/com.apple.act.mond`, mimicking Apple's `com.apple.*` naming convention. It is a Mach-O universal binary supporting both x86_64 and ARM64.

**Windows:**

```powershell
# Check for RAT binary (PowerShell copied and disguised as Windows Terminal)
Test-Path "$env:PROGRAMDATA\wt.exe"

# Check registry persistence (MicrosoftUpdate run key)
Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "MicrosoftUpdate" -ErrorAction SilentlyContinue

# Check for temp VBS files
Get-ChildItem $env:TEMP -Filter "*.vbs" -ErrorAction SilentlyContinue

# Check processes (attack chain: node → cmd/cscript → wt.exe)
Get-Process -Name "wt" -ErrorAction SilentlyContinue
```

On Windows, a copy of PowerShell is placed at `%PROGRAMDATA%\wt.exe` to impersonate Windows Terminal. Persistence is established via the registry Run key `MicrosoftUpdate`.

**Linux:**

```bash
# Check for RAT script
ls -la /tmp/ld.py

# Check running processes
ps aux | grep "python3 /tmp/ld.py"

# Check for hidden stage-3 binaries
ls -la /tmp/.*
```

On Linux, a Python RAT is placed at `/tmp/ld.py`. It has no built-in persistence mechanism (cleared on reboot), but additional persistence may be deployed through the RAT itself.

#### Step 4: Check Network IOCs (All OS)

| Type   | Value           |
| ------ | --------------- |
| Domain | `sfrclak.com`   |
| IP     | `142.11.206.73` |
| Port   | `8000`          |

```bash
# Mac / Linux
netstat -an | grep "142.11.206.73"

# Linux — check logs
grep "sfrclak" /var/log/syslog /var/log/messages 2>/dev/null
```

```powershell
# Windows
netstat -an | Select-String "142.11.206.73"
Get-DnsClientCache | Where-Object { $_.Entry -match "sfrclak" }
```

### axios Quick Reference

| Check         | Mac                                     | Windows                            | Linux                    |
| ------------- | --------------------------------------- | ---------------------------------- | ------------------------ |
| RAT Path      | `/Library/Caches/com.apple.act.mond`    | `%PROGRAMDATA%\wt.exe`             | `/tmp/ld.py`             |
| Persistence   | None (runtime only)                     | Registry Run key `MicrosoftUpdate` | None (cleared on reboot) |
| Process Chain | `osascript → curl → com.apple.act.mond` | `node → cmd/cscript → wt.exe`      | `python3 /tmp/ld.py`     |
| C2 Domain     | `sfrclak.com:8000`                      | same                               | same                     |
| C2 IP         | `142.11.206.73`                         | same                               | same                     |

---

## Part 2: TeamPCP Campaign (PyPI + GitHub Actions)

### Overview

Between March 19–27, 2026, a threat group known as TeamPCP executed a cascading series of supply chain attacks. The key insight: each compromise provided credentials that enabled the next attack. One breached dependency led to a chain reaction across five ecosystems in under two weeks.

Google's Threat Intelligence Group has attributed the axios attack (separate from TeamPCP) to a suspected North Korean threat actor tracked as UNC1069.

### Timeline of Compromised Tools

| Date (March 2026) | Target                            | Ecosystem                         | Malicious Versions                                               | Weekly/Monthly Downloads  |
| ----------------- | --------------------------------- | --------------------------------- | ---------------------------------------------------------------- | ------------------------- |
| Mar 19            | **Trivy** (vulnerability scanner) | GitHub Actions, Docker, binary    | v0.69.4, 76 Action tags rewritten                                | Widely used in CI/CD      |
| Mar 23            | **Checkmarx KICS** (IaC scanner)  | GitHub Actions, VS Code (OpenVSX) | `kics-github-action`, `ast-github-action`, `cx-dev-assist 1.7.0` | Enterprise CI/CD          |
| Mar 24            | **LiteLLM** (LLM API proxy)       | PyPI                              | **1.82.7**, **1.82.8**                                           | ~97M/month                |
| Mar 27            | **Telnyx** (telephony SDK)        | PyPI                              | **4.87.1**, **4.87.2**                                           | Python telephony projects |
| Mar 31            | **axios** (HTTP client)           | npm                               | **1.14.1**, **0.30.4**                                           | ~100M/week                |

### How the Cascade Worked

TeamPCP did not attack each project independently. They compromised Trivy first, a vulnerability scanner that runs inside many projects' CI/CD pipelines. Since Trivy runs with broad access to scan for vulnerabilities, compromising it handed the attacker every credential and secret that the scanner was trusted to touch. From there:

1. **Trivy** → Stole CI/CD secrets and GitHub tokens
2. **Stolen Trivy credentials** → Used to compromise Checkmarx KICS GitHub Actions
3. **Stolen CI/CD credentials** → Used to hijack LiteLLM's PyPI publishing tokens
4. **Same playbook** → Applied to Telnyx's Python SDK

### What to Check — Python Projects

#### LiteLLM (v1.82.7, v1.82.8)

```bash
# Check installed version
pip show litellm 2>/dev/null | grep -i version

# Check for the malicious .pth file (v1.82.8 — executes on Python interpreter startup)
find / -name "litellm_init.pth" 2>/dev/null

# Check pip install history / requirements files
grep -r "litellm" requirements*.txt pyproject.toml setup.py Pipfile 2>/dev/null
```

If you find version 1.82.7 or 1.82.8, treat the environment as fully compromised. Version 1.82.8 is higher risk — its `.pth` file executes automatically when the Python interpreter starts, meaning the malware runs even if you never explicitly import LiteLLM.

**LiteLLM Network IOC:**

| Type      | Value                                                   |
| --------- | ------------------------------------------------------- |
| C2 Domain | `models.litellm.cloud` (typosquat of legitimate domain) |

#### Telnyx (v4.87.1, v4.87.2)

```bash
# Check installed version
pip show telnyx 2>/dev/null | grep -i version

# Both malicious versions execute at import time
grep -r "telnyx" requirements*.txt pyproject.toml setup.py Pipfile 2>/dev/null
```

**Telnyx Network IOC:**

| Type  | Value            |
| ----- | ---------------- |
| C2 IP | `83.142.209.203` |

### What to Check — CI/CD (GitHub Actions)

#### Trivy Actions

```yaml
# VULNERABLE — pinned to tag (tags were overwritten by the attacker)
- uses: aquasecurity/trivy-action@v1

# SAFE — pinned to commit SHA (immutable)
- uses: aquasecurity/trivy-action@a7a829a0e31574e4e2e4af6e8ab3bf4c0a32c371
```

Check your `.github/workflows/*.yml` files for references to:

- `aquasecurity/trivy-action`
- `aquasecurity/setup-trivy`
- `Checkmarx/kics-github-action`
- `Checkmarx/ast-github-action`

If any of these are pinned to a **tag** (e.g., `@v1`, `@latest`) rather than a **commit SHA**, your CI/CD pipeline may have executed malicious code during the attack window.

```bash
# Search all workflow files for affected actions
grep -r "aquasecurity/trivy-action\|aquasecurity/setup-trivy\|Checkmarx/kics-github-action\|Checkmarx/ast-github-action" .github/workflows/
```

---

## Part 3: Remediation (If Compromise Is Confirmed)

**If any IOC is detected from Part 1 or Part 2, treat the machine as fully compromised.**

1. **Isolate the machine from the network immediately**
2. **Re-image (clean install) the machine** — do not attempt in-place remediation
3. **Rotate ALL credentials:**
   - npm tokens
   - PyPI tokens
   - Composer tokens (if stored on the same machine)
   - AWS / GCP / Azure credentials
   - SSH private keys
   - GitHub / GitLab tokens
   - CI/CD secrets
   - All values in `.env` files
   - Database passwords
   - All API keys (including LLM provider keys if using LiteLLM)
   - Kubernetes service account tokens (if applicable)
4. **Audit CI/CD pipelines:** If any builds ran during the exposure windows, rotate those pipeline secrets as well
5. **Review cloud audit logs** for any unauthorized access

---

## Part 4: Prevention Measures

### For npm (JavaScript / TypeScript)

#### Pin Exact Versions

```jsonc
// package.json — use exact versions, not ^ or ~
{
  "dependencies": {
    "axios": "1.14.0", // ← NOT "^1.14.0"
  },
}
```

```bash
# Set npm default to exact versions
npm config set save-exact true
```

#### Enforce Lockfile Discipline

```bash
# In CI/CD, always use npm ci instead of npm install
# npm ci strictly reproduces the lockfile and fails on any discrepancy
npm ci
```

Always commit `package-lock.json` to version control.

#### Disable Lifecycle Scripts

The postinstall hook was the entry point of the axios attack. Disabling lifecycle scripts prevents the dropper from executing even if a malicious package is installed.

```bash
# npm — global setting
npm config set ignore-scripts true

# Or configure in .npmrc
# .npmrc
ignore-scripts=true
```

> **Note:** Some legitimate packages (e.g., `node-sass`, `sharp`, `esbuild`) require postinstall hooks to build native binaries. If `ignore-scripts=true` breaks them, use `npm rebuild <package>` on a per-package basis, or consider pnpm's allowlist approach.

> **Caveat:** `ignore-scripts=true` blocks lifecycle scripts (postinstall, preinstall, install), but these are not the only code execution path during `npm install`. For example, npm can execute Git commands during dependency resolution. The `--allow-git` flag (introduced in npm v11) restricts Git execution paths. Defense should not rely on `ignore-scripts` alone — combine it with version pinning, lockfile enforcement, and pnpm adoption.

#### Set a New-Package Cooldown

npm supports a minimum release age policy that rejects packages published within a configurable window, giving the security community time to detect and remove malicious releases.

```bash
# Reject packages published within the last 72 hours
# Note: the exact CLI key name may vary by npm version.
# Check `npm help config` for the canonical name (e.g., minimumReleaseAge).
npm config set minimumReleaseAge 3d
```

> **Verify this setting on your npm version before deploying.** The feature was introduced in early 2026 and the config key name may differ between npm releases. Run `npm help config | grep -i release` to confirm.

#### Consider Adopting pnpm

pnpm (v10+) provides a build-script approval model where lifecycle scripts from dependencies are blocked by default and must be explicitly approved. This is controlled via the `onlyBuiltDependencies` setting in `package.json` (or `pnpm-workspace.yaml` for monorepos) and the interactive `pnpm approve-builds` command. The axios attack would have been blocked under pnpm's default configuration because `plain-crypto-js` was never allowlisted.

> **Important:** This behavior applies to pnpm v10 and later. Earlier versions may handle lifecycle scripts differently. Verify your pnpm version with `pnpm --version` and consult the pnpm documentation for your specific version's defaults.

#### Verify Provenance

```bash
# Check npm provenance signatures
npm audit signatures
```

Legitimate axios releases include OIDC provenance and SLSA build attestations. The malicious versions had none.

### For PyPI (Python)

#### Pin Exact Versions

```txt
# requirements.txt — use exact versions with hashes
litellm==1.82.6
telnyx==4.87.0

# Or with hash verification for maximum security
litellm==1.82.6 \
  --hash=sha256:<known-good-hash>
```

#### Use `pip install --require-hashes` and `--only-binary`

```bash
# Fails if any package in requirements.txt lacks a hash
pip install --require-hashes -r requirements.txt

# Additionally, restrict to pre-built wheels only (no source builds / no setup.py execution)
pip install --require-hashes --only-binary :all: -r requirements.txt
```

`--require-hashes` ensures every installed package matches a known-good hash. `--only-binary :all:` prevents pip from building packages from source, which eliminates the `setup.py` arbitrary code execution path entirely. These two flags together are the strongest install-time defense pip offers.

#### Lock Dependencies

Use `pip-compile` (from pip-tools) or `poetry.lock` / `pdm.lock` to lock the full dependency tree.

```bash
# pip-tools workflow
pip-compile requirements.in    # generates requirements.txt with pinned versions
pip-sync requirements.txt      # installs exactly what's in the lockfile
```

### For Composer (PHP)

The Composer/Packagist ecosystem was not directly targeted in the March 2026 attacks, but the same supply chain principles apply. PHP projects are also exposed via their npm dependencies for frontend tooling.

#### Pin Exact Versions

```json
{
  "require": {
    "guzzlehttp/guzzle": "7.9.2"
  }
}
```

Avoid `^` and `~` for production deployments.

#### Commit `composer.lock`

```bash
# In CI/CD, use install (not update) to respect the lockfile
composer install --no-dev --no-scripts
```

The `--no-scripts` flag disables post-install scripts — the same attack vector used in the npm compromise.

#### Audit Dependencies

```bash
# Check for known vulnerabilities
composer audit
```

#### Check npm Dependencies in PHP Projects

Many PHP projects include frontend tooling (Laravel Mix, Vite, webpack). **Do not skip the npm checks in Part 1 just because your primary stack is PHP.**

```bash
# Search for plain-crypto-js in PHP project directories
find /path/to/php-projects -name "package-lock.json" -exec grep -l "plain-crypto-js" {} \;
```

### For CI/CD (GitHub Actions)

#### Pin Actions to Commit SHA, Not Tags

This is the single most important CI/CD hardening step. The Trivy attack succeeded because the attacker overwrote version tags — `@v1` suddenly pointed to malicious code. Tags are mutable; commit SHAs are not.

```yaml
# VULNERABLE — tag can be overwritten
- uses: actions/checkout@v4

# SAFE — immutable reference
- uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683 # v4.2.2
```

To find the SHA for a tag:

```bash
# Get the commit SHA for a specific tag
git ls-remote https://github.com/actions/checkout refs/tags/v4.2.2
```

Tools like [StepSecurity's `secure-repo`](https://github.com/step-security/secure-repo) or [`pin-github-action`](https://github.com/mheap/pin-github-action) can automate SHA pinning across all workflow files.

#### Audit Workflow Permissions

```yaml
# Restrict default permissions at the workflow level
permissions:
  contents: read

# Grant additional permissions only where needed
jobs:
  deploy:
    permissions:
      contents: read
      deployments: write
```

#### Protect Secrets with Environment Reviewers

For workflows that access production secrets or publish packages, use GitHub Environments with required reviewers. This adds a human approval gate before any deployment or publish step runs.

```yaml
jobs:
  publish:
    environment:
      name: production # Requires approval from designated reviewers
    steps:
      - uses: actions/checkout@<sha>
      # ...
```

Configure required reviewers in Repository Settings → Environments → production → Required reviewers.

#### Avoid Self-Hosted Runners for Public Repositories

GitHub's security guidance strongly recommends against using self-hosted runners on public repositories. A malicious pull request can execute arbitrary code on your self-hosted runner, gaining access to your network, secrets, and other resources. Use GitHub-hosted runners or just-in-time (JIT) provisioned runners instead.

For private repositories where self-hosted runners are necessary, restrict them to specific workflows and environments, and ensure they are ephemeral (destroyed after each job).

#### Protect Workflow Files with CODEOWNERS

Prevent unauthorized modifications to CI/CD pipeline definitions by adding workflow files to `CODEOWNERS`:

```
# .github/CODEOWNERS
/.github/workflows/   @security-team @devops-lead
```

This ensures that any PR modifying workflow files requires approval from designated owners before merging.

#### Monitor Dependencies with Dependabot and Dependency Review

Enable GitHub's dependency monitoring features to catch compromised or outdated actions and packages:

- **Dependency graph:** Enabled by default. Provides visibility into all direct and transitive dependencies.
- **Dependabot alerts:** Notifies when a dependency has a known vulnerability.
- **Dependabot version updates:** Proposes PRs for dependency updates — but **do not auto-merge these**. Always review the diff manually, especially for actions and packages with lifecycle scripts.
- **Dependency review action:** Add `actions/dependency-review-action` to PRs to block the introduction of known-vulnerable or disallowed packages before they are merged.

```yaml
# Add to your PR check workflow
- uses: actions/dependency-review-action@<sha>
  with:
    fail-on-severity: high
```

#### Restrict Outbound Network Access in CI

If your CI runner makes unexpected outbound connections (e.g., to `sfrclak.com:8000` or `checkmarx.zone`), the attack has succeeded. Use network egress controls to block unauthorized traffic from CI environments.

#### Use `npm ci` and `pip install --require-hashes` in CI

Never use `npm install` or `pip install` with floating versions in CI/CD pipelines. These can resolve to newly published (potentially malicious) versions.

---

## Part 5: Audit Your Own Machine

Not every affected tool will issue an official announcement. For example, Anthropic deprecated the npm version of Claude Code and switched to a native installer — but many tools that transitively depend on axios or other compromised packages may never make such an announcement. **Do not wait for upstream notices. Check your own machine proactively.**

The commands below scan your development machine for compromised packages across all ecosystems — not just within a single project, but across every globally installed tool and every `node_modules` directory on your system. Some of these tools may have been installed months ago and forgotten.

### Quick scan (run these first)

Copy and run the following block. If any command produces output, investigate immediately.

```bash
# ===== npm: compromised packages in global installs =====
echo "=== npm global: axios versions ==="
npm list -g axios 2>/dev/null

echo "=== npm global: plain-crypto-js (should NOT exist) ==="
npm list -g plain-crypto-js 2>/dev/null

# ===== PyPI: compromised packages =====
echo "=== Python: litellm ==="
pip show litellm 2>/dev/null | grep -iE "name|version"

echo "=== Python: telnyx ==="
pip show telnyx 2>/dev/null | grep -iE "name|version"

# ===== Filesystem: malicious artifacts =====
echo "=== plain-crypto-js anywhere under home ==="
find ~ -path "*/node_modules/plain-crypto-js" -type d 2>/dev/null

echo "=== Malicious axios versions anywhere under home ==="
find ~ -path "*/node_modules/axios/package.json" \
  -exec grep -l '"version": "1.14.1"\|"version": "0.30.4"' {} \; 2>/dev/null

# ===== Python: malicious .pth file (LiteLLM v1.82.8) =====
echo "=== litellm_init.pth (should NOT exist) ==="
find ~ -name "litellm_init.pth" 2>/dev/null
```

**Windows (PowerShell) equivalent:**

```powershell
Write-Host "=== npm global: axios versions ==="
npm list -g axios 2>$null

Write-Host "=== npm global: plain-crypto-js (should NOT exist) ==="
npm list -g plain-crypto-js 2>$null

Write-Host "=== Python: litellm ==="
pip show litellm 2>$null | Select-String "Name|Version"

Write-Host "=== Python: telnyx ==="
pip show telnyx 2>$null | Select-String "Name|Version"

Write-Host "=== plain-crypto-js anywhere under home ==="
Get-ChildItem -Path $HOME -Recurse -Directory -Filter "plain-crypto-js" -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match "node_modules" }

Write-Host "=== litellm_init.pth (should NOT exist) ==="
Get-ChildItem -Path $HOME -Recurse -Filter "litellm_init.pth" -ErrorAction SilentlyContinue
```

### Understanding the results

**`npm list -g axios`** shows every globally installed tool that includes axios as a dependency, along with which version. Example output:

```
/usr/local/lib
├─┬ @anthropic-ai/claude-code@2.1.87
│ └── axios@1.14.0          ← safe version, but review if still needed
├─┬ some-cli-tool@3.2.1
│ └─┬ some-dependency@1.0.0
│   └── axios@1.7.9         ← safe
└── (empty)
```

Even if the axios version is safe, this is a good opportunity to ask: "Do I still use this tool? Is there a version that doesn't depend on npm?" In the case of Claude Code, the answer was to switch to a standalone binary installer.

**`npm list -g plain-crypto-js`** — any output at all means your machine was compromised. Follow the remediation steps in Part 3 immediately.

**`pip show litellm`** — if the version is 1.82.7 or 1.82.8, the environment is compromised. If it is any other version, you are safe from this specific attack but should still pin to an exact version.

### Deeper scan (optional, takes longer)

If you want to scan beyond your home directory (e.g., system-wide or external drives):

```bash
# Full system scan for plain-crypto-js (may take several minutes)
sudo find / -path "*/node_modules/plain-crypto-js" -type d 2>/dev/null

# Full system scan for malicious axios versions
sudo find / -path "*/node_modules/axios/package.json" \
  -exec grep -l '"version": "1.14.1"\|"version": "0.30.4"' {} \; 2>/dev/null
```

### What to do with the results

| Finding                               | Action                                                                                                                          |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| `plain-crypto-js` found anywhere      | **Machine is compromised.** Follow Part 3 remediation immediately.                                                              |
| axios 1.14.1 or 0.30.4 found          | **Machine is compromised.** Follow Part 3 remediation immediately.                                                              |
| `litellm_init.pth` found              | **Machine is compromised.** Follow Part 3 remediation immediately.                                                              |
| litellm 1.82.7 or 1.82.8 installed    | **Machine is compromised.** Follow Part 3 remediation immediately.                                                              |
| telnyx 4.87.1 or 4.87.2 installed     | **Machine is compromised.** Follow Part 3 remediation immediately.                                                              |
| axios (safe version) in a global tool | Review whether you still need the tool. Consider alternatives that don't use npm dependency chains (e.g., standalone binaries). |
| No findings                           | Good. Re-run this audit periodically, especially after installing or updating dev tools.                                        |

---

## Part 6: Hardening AI Agent Environments

### Why AI Agents Need Special Attention

AI coding agents (Claude Code, GitHub Copilot, Codex, Antigravity, etc.) routinely execute `npm install`, `pip install`, and other package management commands as part of their normal workflow. This creates a unique risk:

- **Agents execute commands without hesitation.** A human developer might pause at an unfamiliar package name. An agent follows its default behavior and installs whatever is requested.
- **Agents run frequently.** Every coding session may trigger multiple install commands, increasing the window of exposure to a compromised package.
- **Agents use Python heavily.** Even in non-Python projects, agents often spin up Python scripts for data processing, testing, or tooling — pulling in PyPI packages along the way.
- **Node.js-based agents use npm by default.** Unless explicitly configured otherwise, agents that work with JavaScript/TypeScript projects will default to `npm install`, which runs postinstall hooks — the exact attack vector used in the axios compromise.

The defense strategy has two layers: **instruct the agent** (soft control) and **enforce at the environment level** (hard control). Both are necessary — instructions alone can be ignored or misunderstood; environment controls alone don't teach the agent _why_.

### Agent Instruction File Reference

Each AI coding agent reads its instructions from a specific file. The content (rules about npm/pnpm, pip hashes, human approval) is the same across all agents — only the file name and loading behavior differ.

| Agent                    | Instruction File           | Scope & Behavior                                                                                                                                                      |
| ------------------------ | -------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Claude Code**          | `CLAUDE.md`                | Project root → CWD, hierarchical. Also reads `~/.claude/CLAUDE.md` for global defaults.                                                                               |
| **Codex (OpenAI)**       | `AGENTS.md`                | `~/.codex/AGENTS.md` (global) → project root → CWD, merged in order. `AGENTS.override.md` for temporary overrides. Fallback filenames configurable via `config.toml`. |
| **Antigravity (Google)** | `AGENTS.md` or `GEMINI.md` | Native `AGENTS.md` support since v1.20.3. If both exist, `GEMINI.md` takes priority. Also supports `.antigravity/rules/rules.md` and Global Rules via UI.             |
| **Cursor**               | `.cursorrules`             | Project root. Also reads `AGENTS.md` when present.                                                                                                                    |

**Key takeaway: `AGENTS.md` is becoming the cross-tool standard.** As of early 2026, Codex, Antigravity, and Cursor all read `AGENTS.md`. Claude Code has its own `CLAUDE.md` but can also read `AGENTS.md`. The most reliable setup is to maintain both files with identical package management rules.

**Recommended project structure:**

```
project-root/
├── CLAUDE.md              ← Claude Code (primary instruction file)
├── AGENTS.md              ← Codex / Antigravity / Cursor (cross-tool standard)
├── .npmrc                 ← ignore-scripts=true (hard control, agent-independent)
├── package.json           ← "packageManager": "pnpm@10.8.1" (Corepack enforcement)
└── pip.conf               ← Place at ~/.config/pip/pip.conf (global, agent-independent)
```

The package management security rules in `CLAUDE.md` and `AGENTS.md` should be identical — copy the same content into both files. The only differences should be agent-specific features (e.g., Claude Code subagents, Codex sandbox settings).

### Layer 1: Agent Instructions (CLAUDE.md / AGENTS.md)

Add the following rules to your project's `CLAUDE.md` (for Claude Code), `instruction.md`, `.cursorrules`, or equivalent agent configuration file. The key principles:

**npm is prohibited. Use pnpm only.**

```markdown
## Package management

- Do NOT run: npm install, npm i, npm ci, npm add, yarn install, yarn add
- Instead use: pnpm install, pnpm add, pnpm dlx
- Why: npm executes postinstall scripts by default, which is the primary
  attack vector in supply chain compromises. pnpm blocks lifecycle scripts
  by default.
- If pnpm is not available, install it first:
  corepack enable && corepack prepare pnpm@latest --activate
  Do NOT fall back to npm.
```

**pip install requires hashes.**

```markdown
- Do NOT run: pip install <package> (without lockfile or hashes)
- Instead use: pip install --require-hashes -r requirements.txt
- Or: pip-sync requirements.txt (if pip-tools is available)
```

**Adding new dependencies requires human approval.**

```markdown
- Never add a new package to the dependency tree without explicit human approval.
- When you need a new package:
  1. State which package you need and why
  2. Wait for human approval
  3. Human will add it to the lockfile
  4. Only then may you use it
```

A complete sample `CLAUDE.md` and cross-tool `AGENTS.md` are provided in the [`templates/`](templates/) directory of this repository.

### Layer 2: Environment-Level Enforcement

Agent instructions are a soft control — the agent _should_ follow them but might not in every case. Environment-level settings are a hard control that applies regardless of what the agent decides to do.

#### .npmrc (project root or ~/.npmrc)

```ini
# Block all lifecycle scripts (postinstall, preinstall, install).
# This is the single most effective defense.
ignore-scripts=true

# Pin all new dependencies to exact versions.
save-exact=true

# Always generate and commit package-lock.json.
package-lock=true
```

Even if an agent runs `npm install` despite being told to use pnpm, `ignore-scripts=true` will prevent postinstall hooks from executing.

#### pip.conf (~/.config/pip/pip.conf or %APPDATA%\pip\pip.ini)

```ini
[install]
# Require hash verification for all packages.
require-hashes = true

# Use wheels only (no setup.py execution).
only-binary = :all:
```

This causes `pip install` to fail unless the requirements file includes hash entries — preventing the agent from installing unverified packages.

#### Corepack: Encourage pnpm, Discourage npm

Corepack is a Node.js built-in tool that manages package manager versions per project. By setting `packageManager` in `package.json`, Corepack can warn or error when a different package manager is used.

**Important caveat:** npm is not shimmed by Corepack by default. Setting `packageManager: "pnpm@10.8.1"` strongly encourages pnpm usage and may produce warnings or errors when npm is used, but it does **not** guarantee that npm is completely blocked in all environments. Treat `packageManager` as a strong operational signal, not a hard security boundary. Complement it with `.npmrc` (`ignore-scripts=true`) and CI-level checks (e.g., a pre-commit hook or CI step that rejects `package-lock.json` changes) for defense in depth.

**Step 1: Enable Corepack**

```bash
corepack enable
```

**Step 2: Set pnpm as the project's package manager**

```bash
# This adds "packageManager": "pnpm@x.y.z" to package.json
corepack use pnpm@latest
```

Or manually add to `package.json`:

```json
{
  "packageManager": "pnpm@10.8.1"
}
```

**Step 3: Add CI-level enforcement**

Because Corepack alone does not guarantee npm is blocked, add an explicit check in CI:

```yaml
# In your CI workflow
- name: Reject npm usage
  run: |
    if [ -f package-lock.json ]; then
      echo "ERROR: package-lock.json detected. This project uses pnpm."
      exit 1
    fi
```

**Important:** Corepack must be enabled on every developer machine and CI runner. Add `corepack enable` to your onboarding documentation and CI setup scripts.

### Layer 3: pnpm Build-Script Approval (v10+)

pnpm v10 introduced a build-script approval model. Lifecycle scripts from dependencies are blocked by default and must be explicitly approved. There are two ways to manage this:

**Option A: `onlyBuiltDependencies` in `package.json`**

```json
{
  "pnpm": {
    "onlyBuiltDependencies": ["sharp", "esbuild", "prisma"]
  }
}
```

**Option B: Interactive approval via CLI**

```bash
# pnpm will prompt you to approve each package that wants to run lifecycle scripts
pnpm approve-builds
```

For monorepos, these settings can also be placed in `pnpm-workspace.yaml`.

Only the packages listed in `onlyBuiltDependencies` (or approved via CLI) will have their lifecycle scripts executed. Everything else — including any future malicious package — will be blocked.

> **Version note:** This behavior is specific to pnpm v10+. Earlier pnpm versions may not block lifecycle scripts by default. Verify your version with `pnpm --version`.

### Summary: Defense in Depth

| Layer                                                | What it does                                                                             | Protects against                                                  |
| ---------------------------------------------------- | ---------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| Agent instructions (CLAUDE.md / AGENTS.md)           | Tells the agent to use pnpm, require hashes, request human approval                      | Agent choosing the wrong tool or installing packages autonomously |
| .npmrc `ignore-scripts=true`                         | Blocks lifecycle scripts (postinstall, etc.) system-wide                                 | Malicious postinstall hooks executing during npm install          |
| pip.conf `require-hashes=true` + `only-binary=:all:` | Blocks unverified pip install; prevents source builds                                    | Agent installing unverified or tampered Python packages           |
| Corepack `packageManager`                            | Strongly encourages pnpm; discourages npm (not a hard block — complement with CI checks) | Agent defaulting to npm despite pnpm being the project standard   |
| pnpm `onlyBuiltDependencies` (v10+)                  | Allowlists specific packages for lifecycle scripts via approval model                    | Malicious postinstall in any non-approved package                 |
| Human-in-the-Loop for new deps                       | Human reviews and approves before lockfile changes                                       | Zero-day supply chain attacks at the moment of first installation |

No single layer is sufficient. The combination ensures that even if one control fails, the others catch it.

---

## Part 7: Ongoing Monitoring and Operations

Prevention measures are not a one-time setup. Without continuous monitoring, the controls described in Parts 4 and 6 will drift and degrade over time.

### Lockfile Changes Require PR Review

Every change to `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `requirements.txt`, `poetry.lock`, or `composer.lock` must be reviewed in a pull request. Lock files are the last line of defense — they determine exactly which package versions are installed. Treat lockfile diffs with the same scrutiny as code changes.

Configure branch protection rules to require at least one approval on PRs that modify lockfiles.

### New Dependency Approval Process

Do not let Dependabot or Renovate auto-merge dependency updates. Configure them to open PRs only, and require manual review of the diff before merging. Pay particular attention to:

- New transitive dependencies appearing in the lockfile
- Version jumps that skip multiple patch releases
- Dependencies that suddenly add lifecycle scripts (postinstall, etc.)

### SBOM Generation

Generate a Software Bill of Materials (SBOM) on every build. This provides an auditable record of exactly which packages were included. When the next supply chain incident occurs, you can immediately query your SBOM database to determine which builds, environments, and deployments are affected.

```bash
# Using syft (supports npm, pip, composer, and more)
syft dir:. -o spdx-json > sbom.json

# Using cdxgen
cdxgen -o bom.json
```

Integrate SBOM generation into your CI pipeline and store SBOMs alongside build artifacts.

### Provenance and Attestation Verification

Regularly verify that dependencies have valid provenance and attestation metadata. GitHub's artifact attestations provide cryptographic proof linking a package to a specific build workflow and commit.

```bash
# npm: verify provenance signatures
npm audit signatures

# GitHub: verify artifact attestations
gh attestation verify <artifact> --owner <org>
```

If a package that previously had provenance suddenly publishes a version without it (as happened with axios), treat this as a high-priority alert.

### Periodic Audit Cycle

Establish a regular cadence for dependency auditing:

```bash
# Run weekly or on every CI build
npm audit --audit-level=high
pip-audit
composer audit
```

Review the results — do not just pipe them to a log file and forget.

---

## Summary: Affected Packages Quick Reference

### npm (JavaScript / TypeScript)

| Package         | Malicious Versions | Safe Versions       | C2                 |
| --------------- | ------------------ | ------------------- | ------------------ |
| axios           | 1.14.1, 0.30.4     | 1.14.0, 0.30.3      | `sfrclak.com:8000` |
| plain-crypto-js | 4.2.1              | — (remove entirely) | same               |

### PyPI (Python)

| Package | Malicious Versions | Safe Versions     | C2                     |
| ------- | ------------------ | ----------------- | ---------------------- |
| litellm | 1.82.7, 1.82.8     | 1.82.6 or earlier | `models.litellm.cloud` |
| telnyx  | 4.87.1, 4.87.2     | 4.87.0 or earlier | `83.142.209.203`       |

### GitHub Actions

| Action                         | Attack Method             | Mitigation        |
| ------------------------------ | ------------------------- | ----------------- |
| `aquasecurity/trivy-action`    | 76 of 77 tags overwritten | Pin to commit SHA |
| `aquasecurity/setup-trivy`     | All 7 tags overwritten    | Pin to commit SHA |
| `Checkmarx/kics-github-action` | Tags overwritten          | Pin to commit SHA |
| `Checkmarx/ast-github-action`  | Tags overwritten          | Pin to commit SHA |

### Prevention Checklist

| Measure                               | npm                    | PyPI                               | Composer           | CI/CD                       |
| ------------------------------------- | ---------------------- | ---------------------------------- | ------------------ | --------------------------- |
| Pin exact versions                    | `save-exact true`      | `==` in requirements               | Remove `^` / `~`   | —                           |
| Commit lockfile                       | `package-lock.json`    | `requirements.txt` / `poetry.lock` | `composer.lock`    | —                           |
| Use lockfile-only install             | `npm ci`               | `pip-sync`                         | `composer install` | All of the above            |
| Disable install scripts               | `ignore-scripts=true`  | `--only-binary :all:`              | `--no-scripts`     | All of the above            |
| Require hashes                        | —                      | `--require-hashes`                 | —                  | Enforce in CI               |
| New-package cooldown                  | `minimumReleaseAge`    | Manual policy                      | Manual policy      | —                           |
| Pin to commit SHA                     | —                      | —                                  | —                  | `@<sha>` not `@v1`          |
| Audit regularly                       | `npm audit`            | `pip-audit`                        | `composer audit`   | Review workflow permissions |
| Verify provenance                     | `npm audit signatures` | Check SLSA / Sigstore              | —                  | Require provenance          |
| PR review for lockfiles               | Required               | Required                           | Required           | Branch protection           |
| SBOM generation                       | `syft` / `cdxgen`      | `syft` / `cdxgen`                  | `syft` / `cdxgen`  | Per build                   |
| CODEOWNERS for workflows              | —                      | —                                  | —                  | `.github/CODEOWNERS`        |
| Environment reviewers                 | —                      | —                                  | —                  | Required for publish/deploy |
| No self-hosted runners (public repos) | —                      | —                                  | —                  | Use GitHub-hosted or JIT    |
| Dependency review action              | —                      | —                                  | —                  | `dependency-review-action`  |

---

## References

**axios:**

- [StepSecurity Analysis](https://www.stepsecurity.io/blog/axios-compromised-on-npm-malicious-versions-drop-remote-access-trojan)
- [Wiz Blog](https://www.wiz.io/blog/axios-npm-compromised-in-supply-chain-attack)
- [Huntress Analysis](https://www.huntress.com/blog/supply-chain-compromise-axios-npm-package)
- [Elastic Security Labs](https://www.elastic.co/security-labs/axios-one-rat-to-rule-them-all)
- [Snyk Blog](https://snyk.io/blog/axios-npm-package-compromised-supply-chain-attack-delivers-cross-platform/)
- [SOCRadar IOC / Remediation Guide](https://socradar.io/blog/axios-npm-supply-chain-attack-2026-ciso-guide/)
- [SANS Institute](https://www.sans.org/blog/axios-npm-supply-chain-compromise-malicious-packages-remote-access-trojan)

**TeamPCP Campaign:**

- [Kaspersky — Trivy, LiteLLM, Checkmarx Analysis](https://www.kaspersky.com/blog/critical-supply-chain-attack-trivy-litellm-checkmarx-teampcp/55510/)
- [Datadog Security Labs — LiteLLM and Telnyx](https://securitylabs.datadoghq.com/articles/litellm-compromised-pypi-teampcp-supply-chain-campaign/)
- [Palo Alto Unit 42 — TeamPCP Brief](https://unit42.paloaltonetworks.com/teampcp-supply-chain-attacks/)
- [ReversingLabs — TeamPCP Cascade](https://www.reversinglabs.com/blog/teampcp-supply-chain-attack-spreads)
- [Arctic Wolf — TeamPCP Campaign](https://arcticwolf.com/resources/blog/teampcp-supply-chain-attack-campaign-targets-trivy-checkmarx-kics-and-litellm-potential-downstream-impact-to-additional-projects/)
