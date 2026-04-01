# =============================================================================
# Supply Chain Security Scanner — Phase 1 (Read-Only) — Windows PowerShell
#
# This script checks for known compromised packages from the March 2026
# supply chain attacks (axios, LiteLLM, Telnyx).
#
# SAFETY GUARANTEES:
#   - This script is READ-ONLY. It does not modify, delete, or create any files.
#   - This script makes NO network connections. It does not download or upload anything.
#   - This script does NOT install any software.
#   - All checks use only: Get-ChildItem, Get-Content, pip show (read-only query),
#     and Get-ItemProperty (registry read).
#
# Supported: Windows PowerShell 5.1+, PowerShell 7+
# =============================================================================

Set-StrictMode -Version Latest
$ErrorActionPreference = "SilentlyContinue"

# ---------------------------------------------------------------------------
# Color output helpers
# ---------------------------------------------------------------------------
function Write-Critical($msg) {
    Write-Host "[CRITICAL] " -ForegroundColor Red -NoNewline
    Write-Host $msg
}

function Write-Warn($msg) {
    Write-Host "[WARNING] " -ForegroundColor Yellow -NoNewline
    Write-Host $msg
}

function Write-Ok($msg) {
    Write-Host "[OK] " -ForegroundColor Green -NoNewline
    Write-Host $msg
}

function Write-Header($msg) {
    Write-Host ""
    Write-Host "=== $msg ===" -ForegroundColor White
}

# ---------------------------------------------------------------------------
# Counters
# ---------------------------------------------------------------------------
$script:Total = 0
$script:Passed = 0
$script:Critical = 0
$script:Warning = 0

function Add-Passed   { $script:Total++; $script:Passed++ }
function Add-Warning  { $script:Total++; $script:Warning++ }
function Add-Critical { $script:Total++; $script:Critical++ }

# =============================================================================
Write-Host "Supply Chain Security Scanner — Phase 1" -ForegroundColor White
Write-Host "Scanning for known compromised packages (March 2026 incidents)..."
Write-Host "This script is read-only. It will not change anything on your machine."
# =============================================================================

# ---------------------------------------------------------------------------
# Check 1: plain-crypto-js in node_modules
# ---------------------------------------------------------------------------
Write-Header "Check 1/8: plain-crypto-js (axios attack malware carrier)"

$foundPlainCrypto = $false
$searchRoots = @(".", $env:USERPROFILE)
foreach ($root in $searchRoots) {
    if (Test-Path $root) {
        $results = Get-ChildItem -Path $root -Recurse -Directory -Filter "plain-crypto-js" -Depth 10 2>$null |
            Where-Object { $_.FullName -like "*node_modules*" } |
            Select-Object -First 20
        if ($results) {
            $foundPlainCrypto = $true
            $results | ForEach-Object { Write-Host $_.FullName }
        }
    }
}

if ($foundPlainCrypto) {
    Write-Critical "plain-crypto-js found in node_modules! This is the malware carrier from the axios attack."
    Add-Critical
} else {
    Write-Ok "plain-crypto-js not found."
    Add-Passed
}

# ---------------------------------------------------------------------------
# Check 2: axios 1.14.1 or 0.30.4 in node_modules
# ---------------------------------------------------------------------------
Write-Header "Check 2/8: axios compromised versions (1.14.1 / 0.30.4)"

$foundBadAxios = $false
foreach ($root in $searchRoots) {
    if (Test-Path $root) {
        $axiosPkgs = Get-ChildItem -Path $root -Recurse -Filter "package.json" -Depth 10 2>$null |
            Where-Object { $_.FullName -like "*node_modules\axios\package.json" } |
            Select-Object -First 20
        foreach ($pkg in $axiosPkgs) {
            $content = Get-Content $pkg.FullName -Raw 2>$null
            if ($content -match '"version"\s*:\s*"(1\.14\.1|0\.30\.4)"') {
                $foundBadAxios = $true
                Write-Critical "Compromised axios found at: $($pkg.FullName)"
            }
        }
    }
}

if ($foundBadAxios) {
    Add-Critical
} else {
    Write-Ok "No compromised axios versions found."
    Add-Passed
}

# ---------------------------------------------------------------------------
# Check 3: litellm_init.pth (malware auto-execution file)
# ---------------------------------------------------------------------------
Write-Header "Check 3/8: litellm_init.pth (LiteLLM malware loader)"

$foundPth = $false
$pythonPaths = @(
    "$env:LOCALAPPDATA\Programs\Python",
    "$env:APPDATA\Python",
    "$env:USERPROFILE\.pyenv",
    "$env:USERPROFILE\.conda",
    "$env:USERPROFILE\.virtualenvs",
    "C:\Python*",
    "C:\Program Files\Python*"
)

foreach ($searchPath in $pythonPaths) {
    $pthFiles = Get-ChildItem -Path $searchPath -Recurse -Filter "litellm_init.pth" -Depth 10 2>$null |
        Select-Object -First 10
    if ($pthFiles) {
        $foundPth = $true
        $pthFiles | ForEach-Object { Write-Host $_.FullName }
    }
}

if ($foundPth) {
    Write-Critical "litellm_init.pth found! This file auto-executes malware when Python starts."
    Add-Critical
} else {
    Write-Ok "litellm_init.pth not found."
    Add-Passed
}

# ---------------------------------------------------------------------------
# Check 4: litellm compromised versions (1.82.7 / 1.82.8)
# ---------------------------------------------------------------------------
Write-Header "Check 4/8: litellm compromised versions (1.82.7 / 1.82.8)"

$foundBadLitellm = $false
$pipCmd = Get-Command pip -ErrorAction SilentlyContinue
if (-not $pipCmd) { $pipCmd = Get-Command pip3 -ErrorAction SilentlyContinue }

if ($pipCmd) {
    $litellmInfo = & $pipCmd.Source show litellm 2>$null
    if ($litellmInfo) {
        $versionLine = $litellmInfo | Where-Object { $_ -match "^Version:" }
        $version = ($versionLine -split ":\s*")[1].Trim()
        if ($version -eq "1.82.7" -or $version -eq "1.82.8") {
            $foundBadLitellm = $true
            Write-Critical "Compromised litellm $version is installed!"
        } else {
            Write-Ok "litellm is installed (version $version) — not a compromised version."
        }
    } else {
        Write-Ok "litellm is not installed."
    }
} else {
    Write-Ok "pip not found — skipping litellm check (Python not installed or not in PATH)."
}

if ($foundBadLitellm) { Add-Critical } else { Add-Passed }

# ---------------------------------------------------------------------------
# Check 5: telnyx compromised versions (4.87.1 / 4.87.2)
# ---------------------------------------------------------------------------
Write-Header "Check 5/8: telnyx compromised versions (4.87.1 / 4.87.2)"

$foundBadTelnyx = $false
if ($pipCmd) {
    $telnyxInfo = & $pipCmd.Source show telnyx 2>$null
    if ($telnyxInfo) {
        $versionLine = $telnyxInfo | Where-Object { $_ -match "^Version:" }
        $version = ($versionLine -split ":\s*")[1].Trim()
        if ($version -eq "4.87.1" -or $version -eq "4.87.2") {
            $foundBadTelnyx = $true
            Write-Critical "Compromised telnyx $version is installed!"
        } else {
            Write-Ok "telnyx is installed (version $version) — not a compromised version."
        }
    } else {
        Write-Ok "telnyx is not installed."
    }
} else {
    Write-Ok "pip not found — skipping telnyx check (Python not installed or not in PATH)."
}

if ($foundBadTelnyx) { Add-Critical } else { Add-Passed }

# ---------------------------------------------------------------------------
# Check 6: Windows-specific RAT file
# ---------------------------------------------------------------------------
Write-Header "Check 6/8: Windows RAT file"

$ratPath = Join-Path $env:PROGRAMDATA "wt.exe"
if (Test-Path $ratPath) {
    Write-Critical "RAT file found: $ratPath"
    Add-Critical
} else {
    Write-Ok "Windows RAT file not found ($ratPath)."
    Add-Passed
}

# ---------------------------------------------------------------------------
# Check 7: Registry persistence check
# ---------------------------------------------------------------------------
Write-Header "Check 7/8: Registry persistence (MicrosoftUpdate key)"

$regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$regValue = Get-ItemProperty -Path $regPath -Name "MicrosoftUpdate" -ErrorAction SilentlyContinue

if ($regValue) {
    Write-Critical "Suspicious registry key found: $regPath\MicrosoftUpdate = $($regValue.MicrosoftUpdate)"
    Add-Critical
} else {
    Write-Ok "No suspicious MicrosoftUpdate registry key found."
    Add-Passed
}

# ---------------------------------------------------------------------------
# Check 8: Package manager safety configuration
# ---------------------------------------------------------------------------
Write-Header "Check 8/8: Package manager safety configuration"

$configOk = $true

# Check .npmrc for ignore-scripts
$npmrcPaths = @(".\.npmrc", "$env:USERPROFILE\.npmrc")
$npmrcFound = $false
foreach ($npmrc in $npmrcPaths) {
    if (Test-Path $npmrc) {
        $content = Get-Content $npmrc -Raw 2>$null
        if ($content -match "ignore-scripts\s*=\s*true") {
            Write-Ok ".npmrc has ignore-scripts=true ($npmrc)."
            $npmrcFound = $true
            break
        } else {
            Write-Warn ".npmrc exists but does not contain ignore-scripts=true ($npmrc)."
            $npmrcFound = $true
            $configOk = $false
            break
        }
    }
}
if (-not $npmrcFound) {
    Write-Warn "No .npmrc found. npm lifecycle scripts are not blocked."
    $configOk = $false
}

# Check pip.conf / pip.ini for require-hashes
$pipConfPath = Join-Path $env:APPDATA "pip\pip.ini"
if (Test-Path $pipConfPath) {
    $content = Get-Content $pipConfPath -Raw 2>$null
    if ($content -match "require-hashes") {
        Write-Ok "pip.ini has require-hashes enabled ($pipConfPath)."
    } else {
        Write-Warn "pip.ini exists but does not contain require-hashes ($pipConfPath)."
        $configOk = $false
    }
} else {
    Write-Warn "No pip.ini found. pip hash verification is not enforced."
    $configOk = $false
}

if ($configOk) { Add-Passed } else { Add-Warning }

# =============================================================================
# Summary
# =============================================================================
Write-Header "Scan Summary"

Write-Host "Total checks: $script:Total"
Write-Host "Passed: $script:Passed" -ForegroundColor Green

if ($script:Warning -gt 0) {
    Write-Host "Warnings: $script:Warning" -ForegroundColor Yellow
}

if ($script:Critical -gt 0) {
    Write-Host "CRITICAL findings: $script:Critical" -ForegroundColor Red
    Write-Host ""
    Write-Host "ACTION REQUIRED:" -ForegroundColor Red
    Write-Host "  1. STOP. Do not continue using this machine for work." -ForegroundColor Red
    Write-Host "  2. Disconnect from the network (turn off Wi-Fi / unplug cable)." -ForegroundColor Red
    Write-Host "  3. Contact your team lead immediately." -ForegroundColor Red
    Write-Host "  4. Do NOT attempt to clean up or fix the issue yourself." -ForegroundColor Red
} else {
    Write-Host ""
    Write-Host "$script:Passed/$script:Total checks passed. No critical findings." -ForegroundColor Green
    if ($script:Warning -gt 0) {
        Write-Host "Some configuration improvements are recommended." -ForegroundColor Yellow
        Write-Host "You can apply protective settings via the INSTRUCTION.md guided process."
    } else {
        Write-Host "Your machine appears clean and well-configured."
    }
}

Write-Host ""
Write-Host "Scan complete."
