# Supply Chain Security Scan Tool — For Non-Engineers

## What is this?

A simple scan tool for **anyone who uses AI coding tools** (Claude Code, OpenAI Codex, Google Antigravity, Cursor, etc.) on their computer.

In March 2026, several popular software packages were compromised. If your AI tool installed one of these packages in the background, your machine may be at risk — even if you never typed a single command yourself.

This tool does two things:

1. **Checks if your machine is already affected** (takes about 1 minute)
2. **Applies protective settings** to prevent future problems (optional, with your confirmation)

## Recommended: Use with Claude.ai (guided, interactive)

The easiest way to use this tool is to let Claude guide you through the entire process interactively.

### Step 1: Set up a Claude.ai Project

1. Go to [claude.ai](https://claude.ai) and create a new **Project**
2. Open the Project's **Knowledge** settings
3. Add the following files from this repository as Knowledge:
   - `INSTRUCTION.md` — the guide that tells Claude how to help you
   - `scan.sh` (Mac/Linux) or `scan.ps1` (Windows) — the scan script
   - `README.md` — this file

### Step 2: Start a conversation

Open a new chat in the Project and say something like:

> I'd like to run the supply chain security scan on my machine.

Claude will:
- Explain what the scan script does and verify it is safe to run
- Ask a few questions about your setup
- Walk you through Phase 1 (scan) one step at a time
- Guide you through Phase 2 (applying protective settings) with your permission at each step
- Run the scan again at the end to confirm everything is in place
- Provide a full summary with undo instructions

**No technical knowledge required.** Claude will explain every step in plain language.

---

## Alternative: Run the script manually

If you prefer to run the scan script directly without the Claude.ai guided flow:

```bash
# Mac / Linux
curl -fsSL https://raw.githubusercontent.com/TAKT-R-D/npm-pypi-supply-chain-hardening/main/scan-tool-for-non-engineer/scan.sh | bash

# Or, if you have already cloned the repository
cd npm-pypi-supply-chain-hardening/scan-tool-for-non-engineer
bash scan.sh
```

<details><summary>Windows (PowerShell)</summary>

```powershell
# Download and run
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/TAKT-R-D/npm-pypi-supply-chain-hardening/main/scan-tool-for-non-engineer/scan.ps1" -OutFile "$env:TEMP\scan.ps1"
powershell -ExecutionPolicy Bypass -File "$env:TEMP\scan.ps1"
```

</details>

The script runs Phase 1 (scan) automatically and prints a color-coded result. Phase 2 (applying protective settings) is not included in the script — use the Claude.ai guided flow above for that.

## What happens when you run it

The tool runs in two phases. **Phase 1 runs automatically. Phase 2 asks for your permission before each step.**

### Phase 1: Check your machine (automatic)

The tool scans your computer for known compromised packages. It checks:

| What it looks for                       | Why                                                                                             |
| --------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `plain-crypto-js` in any project folder | This package was the malware carrier in the axios attack                                        |
| `axios` version 1.14.1 or 0.30.4        | These specific versions contained malware                                                       |
| `litellm_init.pth` file                 | This file auto-executes malware when Python starts (LiteLLM attack)                             |
| `litellm` version 1.82.7 or 1.82.8      | These versions were compromised                                                                 |
| `telnyx` version 4.87.1 or 4.87.2       | These versions were compromised                                                                 |
| OS-specific malware files               | Mac: `/Library/Caches/com.apple.act.mond`, Windows: `%PROGRAMDATA%\wt.exe`, Linux: `/tmp/ld.py` |

**The tool only reads files. It does not delete, modify, or send anything during Phase 1.**

#### What the results mean

- 🔴 **CRITICAL** — Compromised package or malware found. **Stop immediately, disconnect from the network, and contact your team lead.** Do not try to fix it yourself.
- 🟡 **WARNING** — A potentially risky configuration was found (e.g., a safe version of axios exists in a global tool). Review recommended.
- 🟢 **OK** — Check passed.

### Phase 2: Apply protective settings (with your permission)

If Phase 1 finds no critical issues, the tool offers to apply protective configuration files. **It asks you (y/n) before each step.** You can say "n" to skip any step.

#### What each file does — and what it may break

##### `.npmrc` → Blocks dangerous install scripts

|                                    |                                                                                                                                                                                                                         |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **What it does**                   | Prevents packages from running automatic scripts during installation. This is the exact mechanism the axios attack used to install malware.                                                                             |
| **What may stop working**          | Setup scripts given to you by an engineer that rely on `npm install`. Some packages that need to download or build platform-specific components during installation (e.g., `sharp`, `puppeteer`, `prisma`, `electron`). |
| **What to do if something breaks** | Tell your engineer. They can fix it by running `npm rebuild <package-name>` for the specific package that needs it.                                                                                                     |
| **Where it is placed**             | Your project's root folder (e.g., `~/your-project/.npmrc`)                                                                                                                                                              |
| **If the file already exists**     | The tool **appends** the security settings to your existing file. Your current settings are preserved. If `ignore-scripts=true` is already present, it skips this step.                                                 |

##### `pip.conf` → Requires package verification

|                                    |                                                                                                                                                                                                                                         |
| ---------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **What it does**                   | Requires all Python packages to pass hash verification before installation, and blocks packages that need to be compiled from source code. This prevents tampered packages from being installed.                                        |
| **What may stop working**          | Any `pip install <package>` command will fail unless the package list includes hash verification. If an engineer gave you a setup script that uses `pip install -r requirements.txt`, it will fail if that file doesn't include hashes. |
| **What to do if something breaks** | Tell your engineer. They can update `requirements.txt` to include hashes, or you can temporarily remove `pip.conf` (see "How to undo" below).                                                                                           |
| **Where it is placed**             | `~/.config/pip/pip.conf` (Mac/Linux) or `%APPDATA%\pip\pip.ini` (Windows). This is a global setting — it affects all Python projects on your machine.                                                                                   |
| **If the file already exists**     | The tool **appends** the security settings to your existing file. Your current settings are preserved. If `require-hashes` is already present, it skips this step.                                                                      |

##### `CLAUDE.md` / `AGENTS.md` → Rules for AI agents

|                                    |                                                                                                                                                                                                                                                                                                            |
| ---------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **What it does**                   | Tells AI coding tools to use safer practices: use `pnpm` instead of `npm`, require hash verification for Python packages, and ask for your permission before adding new packages.                                                                                                                          |
| **What may stop working**          | Your AI agent will refuse to run `npm install` and will suggest `pnpm install` instead. It will also pause and ask for confirmation before adding new packages to your project. If your project doesn't have `pnpm` set up, the agent may not be able to install packages until an engineer configures it. |
| **What to do if something breaks** | Follow the agent's suggestions. If you're unsure, ask your engineer.                                                                                                                                                                                                                                       |
| **Where it is placed**             | Your project's root folder. `CLAUDE.md` is for Claude Code. `AGENTS.md` is for Codex, Antigravity, Cursor, and other tools.                                                                                                                                                                                |
| **If the file already exists**     | The tool **appends** the security rules to the end of your existing file. Your current rules are preserved. It does not overwrite.                                                                                                                                                                         |

## How to undo any changes

The tool marks everything it adds with a comment line, so you can easily identify and remove just the added section.

**If the file was newly created by the tool** — simply delete it:

| To undo   | Delete this file           | Command (Mac/Linux)           |
| --------- | -------------------------- | ----------------------------- |
| .npmrc    | `<your-project>/.npmrc`    | `rm <your-project>/.npmrc`    |
| pip.conf  | `~/.config/pip/pip.conf`   | `rm ~/.config/pip/pip.conf`   |
| CLAUDE.md | `<your-project>/CLAUDE.md` | `rm <your-project>/CLAUDE.md` |
| AGENTS.md | `<your-project>/AGENTS.md` | `rm <your-project>/AGENTS.md` |

**If the tool appended to an existing file** — open the file in a text editor and delete everything between the markers:

```
# --- supply-chain-hardening (added by scan tool) ---
... (remove everything in this block) ...
# --- /supply-chain-hardening ---
```

<details><summary>Windows (PowerShell) — delete newly created files</summary>

| To undo   | Delete this file           | Command                                  |
| --------- | -------------------------- | ---------------------------------------- |
| .npmrc    | `<your-project>\.npmrc`    | `Remove-Item <your-project>\.npmrc`      |
| pip.conf  | `%APPDATA%\pip\pip.ini`    | `Remove-Item "$env:APPDATA\pip\pip.ini"` |
| CLAUDE.md | `<your-project>\CLAUDE.md` | `Remove-Item <your-project>\CLAUDE.md`   |
| AGENTS.md | `<your-project>\AGENTS.md` | `Remove-Item <your-project>\AGENTS.md`   |

</details>

After removing the added content, the previous behavior is restored immediately. No restart is needed.

## What this tool does NOT do

- ❌ It does **not** delete any files from your computer (Phase 1 is read-only)
- ❌ It does **not** send any data to the internet
- ❌ It does **not** install any software
- ❌ It does **not** modify your existing project code
- ❌ It does **not** fix a compromised machine — if malware is found, human intervention is required
- ❌ It does **not** cover CI/CD pipelines (GitHub Actions, etc.) — that is for engineers to handle separately

## Frequently Asked Questions

**Q: I don't use npm or Python. Do I still need to run this?**
A: If you use any AI coding tool (Claude Code, Codex, Antigravity, Cursor), yes. These tools may install npm or Python packages in the background without telling you.

**Q: The scan found something marked CRITICAL. What do I do?**
A: Stop what you're doing. Disconnect from the network (turn off Wi-Fi or unplug the cable). Contact your team lead immediately. Do not try to clean it up yourself — the machine needs to be rebuilt from scratch.

**Q: Something stopped working after I applied the templates. What do I do?**
A: Undo the change (see "How to undo" above), then tell your engineer what happened. They can adjust the settings to allow the specific package that needs it while keeping the protection in place.

**Q: Do I need to run this again later?**
A: The Phase 1 scan is a one-time check for the March 2026 incidents. The Phase 2 templates provide ongoing protection. If new supply chain attacks are discovered, an updated version of this tool may be released.

**Q: I ran the scan and everything was green. Am I safe?**
A: Your machine is not affected by the known March 2026 attacks, and the templates will help protect against similar future attacks. No tool can guarantee 100% safety, but these measures significantly reduce your risk.

## Disclaimer

This tool is provided **as-is, with no warranties of any kind**.

- We do not guarantee that this tool will detect all threats or protect against all attacks.
- We are not responsible for any damage, data loss, or disruption caused by using this tool or following its instructions.
- The configuration changes applied in Phase 2 may cause some software to stop working. Always follow the undo instructions if something breaks.
- If your machine is already compromised, this tool cannot fix it. Professional incident response is required.

By using this tool, you accept that you do so at your own risk.

This software is released under the [MIT License](../LICENSE). In plain terms: you are free to use, copy, and share it, but the authors are not liable for anything that goes wrong.

---

## Related resources

- [Full guide (for engineers)](../README.md)
- [Templates directory](../templates/)
- [GitHub repository](https://github.com/TAKT-R-D/npm-pypi-supply-chain-hardening)
