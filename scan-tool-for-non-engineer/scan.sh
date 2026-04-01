#!/bin/sh
# =============================================================================
# Supply Chain Security Scanner — Phase 1 (Read-Only)
#
# This script checks for known compromised packages from the March 2026
# supply chain attacks (axios, LiteLLM, Telnyx).
#
# SAFETY GUARANTEES:
#   - This script is READ-ONLY. It does not modify, delete, or create any files.
#   - This script makes NO network connections. It does not download or upload anything.
#   - This script does NOT install any software.
#   - All checks use only: find, grep, cat, pip show (read-only query).
#
# Supported: macOS, Linux (POSIX sh compatible)
# =============================================================================

set -u

# ---------------------------------------------------------------------------
# Color output helpers
# ---------------------------------------------------------------------------
RED='\033[0;31m'
YELLOW='\033[0;33m'
GREEN='\033[0;32m'
BOLD='\033[1m'
RESET='\033[0m'

print_critical() {
  printf "${RED}${BOLD}[CRITICAL]${RESET} %s\n" "$1"
}

print_warning() {
  printf "${YELLOW}${BOLD}[WARNING]${RESET} %s\n" "$1"
}

print_ok() {
  printf "${GREEN}${BOLD}[OK]${RESET} %s\n" "$1"
}

print_header() {
  printf "\n${BOLD}=== %s ===${RESET}\n" "$1"
}

# ---------------------------------------------------------------------------
# Counters
# ---------------------------------------------------------------------------
TOTAL=0
PASSED=0
CRITICAL=0
WARNING=0

check_passed() {
  TOTAL=$((TOTAL + 1))
  PASSED=$((PASSED + 1))
}

check_warning() {
  TOTAL=$((TOTAL + 1))
  WARNING=$((WARNING + 1))
}

check_critical() {
  TOTAL=$((TOTAL + 1))
  CRITICAL=$((CRITICAL + 1))
}

# =============================================================================
printf "${BOLD}Supply Chain Security Scanner — Phase 1${RESET}\n"
printf "Scanning for known compromised packages (March 2026 incidents)...\n"
printf "This script is read-only. It will not change anything on your machine.\n"
# =============================================================================

# ---------------------------------------------------------------------------
# Check 1: plain-crypto-js in node_modules
# ---------------------------------------------------------------------------
print_header "Check 1/7: plain-crypto-js (axios attack malware carrier)"

FOUND_PLAIN_CRYPTO=0
# Search in current directory and home directory for node_modules
for search_root in "." "$HOME"; do
  if [ -d "$search_root" ]; then
    # Use find with limited depth to avoid excessive scanning
    result=$(find "$search_root" -maxdepth 10 -type d -name "plain-crypto-js" -path "*/node_modules/*" 2>/dev/null | head -20)
    if [ -n "$result" ]; then
      FOUND_PLAIN_CRYPTO=1
      printf "%s\n" "$result"
    fi
  fi
done

if [ "$FOUND_PLAIN_CRYPTO" -eq 1 ]; then
  print_critical "plain-crypto-js found in node_modules! This is the malware carrier from the axios attack."
  check_critical
else
  print_ok "plain-crypto-js not found."
  check_passed
fi

# ---------------------------------------------------------------------------
# Check 2: axios 1.14.1 or 0.30.4 in node_modules
# ---------------------------------------------------------------------------
print_header "Check 2/7: axios compromised versions (1.14.1 / 0.30.4)"

FOUND_BAD_AXIOS=0
for search_root in "." "$HOME"; do
  if [ -d "$search_root" ]; then
    # Find axios package.json files in node_modules
    axios_pkgs=$(find "$search_root" -maxdepth 10 -path "*/node_modules/axios/package.json" 2>/dev/null | head -20)
    for pkg in $axios_pkgs; do
      if [ -f "$pkg" ]; then
        version=$(grep -o '"version"[[:space:]]*:[[:space:]]*"[^"]*"' "$pkg" | grep -o '"[0-9][^"]*"' | tr -d '"')
        if [ "$version" = "1.14.1" ] || [ "$version" = "0.30.4" ]; then
          FOUND_BAD_AXIOS=1
          print_critical "Compromised axios $version found at: $pkg"
        fi
      fi
    done
  fi
done

if [ "$FOUND_BAD_AXIOS" -eq 1 ]; then
  check_critical
else
  print_ok "No compromised axios versions found."
  check_passed
fi

# ---------------------------------------------------------------------------
# Check 3: litellm_init.pth (malware auto-execution file)
# ---------------------------------------------------------------------------
print_header "Check 3/7: litellm_init.pth (LiteLLM malware loader)"

FOUND_PTH=0
# Search common Python site-packages locations
pth_files=$(find /usr/lib/python* /usr/local/lib/python* "$HOME/.local/lib" "$HOME/.pyenv" "$HOME/.conda" "$HOME/.virtualenvs" /opt/homebrew/lib/python* 2>/dev/null -name "litellm_init.pth" 2>/dev/null | head -10)
if [ -n "$pth_files" ]; then
  FOUND_PTH=1
  printf "%s\n" "$pth_files"
fi

if [ "$FOUND_PTH" -eq 1 ]; then
  print_critical "litellm_init.pth found! This file auto-executes malware when Python starts."
  check_critical
else
  print_ok "litellm_init.pth not found."
  check_passed
fi

# ---------------------------------------------------------------------------
# Check 4: litellm compromised versions (1.82.7 / 1.82.8)
# ---------------------------------------------------------------------------
print_header "Check 4/7: litellm compromised versions (1.82.7 / 1.82.8)"

FOUND_BAD_LITELLM=0
if command -v pip >/dev/null 2>&1; then
  litellm_info=$(pip show litellm 2>/dev/null)
  if [ -n "$litellm_info" ]; then
    litellm_version=$(echo "$litellm_info" | grep -i "^Version:" | awk '{print $2}')
    if [ "$litellm_version" = "1.82.7" ] || [ "$litellm_version" = "1.82.8" ]; then
      FOUND_BAD_LITELLM=1
      print_critical "Compromised litellm $litellm_version is installed!"
    else
      print_ok "litellm is installed (version $litellm_version) — not a compromised version."
    fi
  else
    print_ok "litellm is not installed."
  fi
elif command -v pip3 >/dev/null 2>&1; then
  litellm_info=$(pip3 show litellm 2>/dev/null)
  if [ -n "$litellm_info" ]; then
    litellm_version=$(echo "$litellm_info" | grep -i "^Version:" | awk '{print $2}')
    if [ "$litellm_version" = "1.82.7" ] || [ "$litellm_version" = "1.82.8" ]; then
      FOUND_BAD_LITELLM=1
      print_critical "Compromised litellm $litellm_version is installed!"
    else
      print_ok "litellm is installed (version $litellm_version) — not a compromised version."
    fi
  else
    print_ok "litellm is not installed."
  fi
else
  print_ok "pip not found — skipping litellm check (Python not installed or not in PATH)."
fi

if [ "$FOUND_BAD_LITELLM" -eq 1 ]; then
  check_critical
else
  check_passed
fi

# ---------------------------------------------------------------------------
# Check 5: telnyx compromised versions (4.87.1 / 4.87.2)
# ---------------------------------------------------------------------------
print_header "Check 5/7: telnyx compromised versions (4.87.1 / 4.87.2)"

FOUND_BAD_TELNYX=0
if command -v pip >/dev/null 2>&1; then
  telnyx_info=$(pip show telnyx 2>/dev/null)
  if [ -n "$telnyx_info" ]; then
    telnyx_version=$(echo "$telnyx_info" | grep -i "^Version:" | awk '{print $2}')
    if [ "$telnyx_version" = "4.87.1" ] || [ "$telnyx_version" = "4.87.2" ]; then
      FOUND_BAD_TELNYX=1
      print_critical "Compromised telnyx $telnyx_version is installed!"
    else
      print_ok "telnyx is installed (version $telnyx_version) — not a compromised version."
    fi
  else
    print_ok "telnyx is not installed."
  fi
elif command -v pip3 >/dev/null 2>&1; then
  telnyx_info=$(pip3 show telnyx 2>/dev/null)
  if [ -n "$telnyx_info" ]; then
    telnyx_version=$(echo "$telnyx_info" | grep -i "^Version:" | awk '{print $2}')
    if [ "$telnyx_version" = "4.87.1" ] || [ "$telnyx_version" = "4.87.2" ]; then
      FOUND_BAD_TELNYX=1
      print_critical "Compromised telnyx $telnyx_version is installed!"
    else
      print_ok "telnyx is installed (version $telnyx_version) — not a compromised version."
    fi
  else
    print_ok "telnyx is not installed."
  fi
else
  print_ok "pip not found — skipping telnyx check (Python not installed or not in PATH)."
fi

if [ "$FOUND_BAD_TELNYX" -eq 1 ]; then
  check_critical
else
  check_passed
fi

# ---------------------------------------------------------------------------
# Check 6: OS-specific RAT files
# ---------------------------------------------------------------------------
print_header "Check 6/7: OS-specific RAT files"

FOUND_RAT=0
OS_TYPE=$(uname -s)

case "$OS_TYPE" in
  Darwin)
    # macOS RAT location
    if [ -f "/Library/Caches/com.apple.act.mond" ]; then
      FOUND_RAT=1
      print_critical "RAT file found: /Library/Caches/com.apple.act.mond"
    else
      print_ok "macOS RAT file not found (/Library/Caches/com.apple.act.mond)."
    fi
    ;;
  Linux)
    # Linux RAT location
    if [ -f "/tmp/ld.py" ]; then
      FOUND_RAT=1
      print_critical "RAT file found: /tmp/ld.py"
    else
      print_ok "Linux RAT file not found (/tmp/ld.py)."
    fi
    ;;
  *)
    print_warning "Unknown OS ($OS_TYPE). Skipping OS-specific RAT check."
    ;;
esac

if [ "$FOUND_RAT" -eq 1 ]; then
  check_critical
else
  if [ "$OS_TYPE" != "Darwin" ] && [ "$OS_TYPE" != "Linux" ]; then
    check_warning
  else
    check_passed
  fi
fi

# ---------------------------------------------------------------------------
# Check 7: npm/pip configuration (informational)
# ---------------------------------------------------------------------------
print_header "Check 7/7: Package manager safety configuration"

CONFIG_OK=1

# Check .npmrc for ignore-scripts
if [ -f ".npmrc" ]; then
  if grep -q "ignore-scripts=true" ".npmrc" 2>/dev/null; then
    print_ok ".npmrc has ignore-scripts=true in the current directory."
  else
    print_warning ".npmrc exists but does not contain ignore-scripts=true."
    CONFIG_OK=0
  fi
elif [ -f "$HOME/.npmrc" ]; then
  if grep -q "ignore-scripts=true" "$HOME/.npmrc" 2>/dev/null; then
    print_ok "~/.npmrc has ignore-scripts=true."
  else
    print_warning "~/.npmrc exists but does not contain ignore-scripts=true."
    CONFIG_OK=0
  fi
else
  print_warning "No .npmrc found. npm lifecycle scripts are not blocked."
  CONFIG_OK=0
fi

# Check pip.conf for require-hashes
PIP_CONF=""
if [ -f "$HOME/.config/pip/pip.conf" ]; then
  PIP_CONF="$HOME/.config/pip/pip.conf"
elif [ -f "/etc/pip.conf" ]; then
  PIP_CONF="/etc/pip.conf"
fi

if [ -n "$PIP_CONF" ]; then
  if grep -q "require-hashes" "$PIP_CONF" 2>/dev/null; then
    print_ok "pip.conf has require-hashes enabled ($PIP_CONF)."
  else
    print_warning "pip.conf exists but does not contain require-hashes ($PIP_CONF)."
    CONFIG_OK=0
  fi
else
  print_warning "No pip.conf found. pip hash verification is not enforced."
  CONFIG_OK=0
fi

if [ "$CONFIG_OK" -eq 0 ]; then
  check_warning
else
  check_passed
fi

# =============================================================================
# Summary
# =============================================================================
print_header "Scan Summary"

printf "Total checks: %d\n" "$TOTAL"
printf "${GREEN}Passed: %d${RESET}\n" "$PASSED"

if [ "$WARNING" -gt 0 ]; then
  printf "${YELLOW}Warnings: %d${RESET}\n" "$WARNING"
fi

if [ "$CRITICAL" -gt 0 ]; then
  printf "${RED}${BOLD}CRITICAL findings: %d${RESET}\n" "$CRITICAL"
  printf "\n"
  printf "${RED}${BOLD}ACTION REQUIRED:${RESET}\n"
  printf "${RED}  1. STOP. Do not continue using this machine for work.${RESET}\n"
  printf "${RED}  2. Disconnect from the network (turn off Wi-Fi / unplug cable).${RESET}\n"
  printf "${RED}  3. Contact your team lead immediately.${RESET}\n"
  printf "${RED}  4. Do NOT attempt to clean up or fix the issue yourself.${RESET}\n"
else
  printf "\n${GREEN}${BOLD}%d/%d checks passed. No critical findings.${RESET}\n" "$PASSED" "$TOTAL"
  if [ "$WARNING" -gt 0 ]; then
    printf "${YELLOW}Some configuration improvements are recommended.${RESET}\n"
    printf "You can apply protective settings via the INSTRUCTION.md guided process.\n"
  else
    printf "Your machine appears clean and well-configured.\n"
  fi
fi

printf "\nScan complete.\n"
