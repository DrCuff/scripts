#!/bin/bash

# ─────────────────────────────────────────────
#  Colors
# ─────────────────────────────────────────────
RED=$'\033[31m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
CYAN=$'\033[36m'
BOLD=$'\033[1m'
RESET=$'\033[0m'

# ─────────────────────────────────────────────
#  Parameters
# ─────────────────────────────────────────────
BS=1024k
COUNT=10k
REMOTE_HOST="amdmini"

# ─────────────────────────────────────────────
#  Helpers
# ─────────────────────────────────────────────
term_width=80
inner=$((term_width - 2))

repeat() { local c="$1" n="$2"; printf "%${n}s" "" | tr ' ' "$c"; }

print_box_top()    { printf "+%s+\n" "$(repeat '=' $inner)"; }
print_box_rule()   { printf "+%s+\n" "$(repeat '-' $inner)"; }
print_box_bottom() { printf "+%s+\n" "$(repeat '=' $inner)"; }

print_box_line() {
  local text="$1"
  local len=${#text}
  ((len>inner)) && text="${text:0:inner}" && len=${#text}
  local left=$(( (inner - len)/2 ))
  local right=$(( inner - len - left ))
  printf "|%*s%s%*s|\n" "$left" "" "$text" "$right" ""
}

color_wrap() { local color="$1"; shift; printf "%b%s%b" "$color" "$*" "$RESET"; }

# ─────────────────────────────────────────────
#  Header Banner
# ─────────────────────────────────────────────
clear
printf "%b" "$BOLD$CYAN"
print_box_top
print_box_line "Cross-Platform SHA512 Benchmark"
print_box_line "Apple Silicon (ARM & Rosetta) vs AMD"
print_box_rule
print_box_line "Block Size: $BS   Count: $COUNT"
print_box_line "Hash: sha512sum   Mode: Single Run"
print_box_bottom
printf "%b\n" "$RESET"
echo "Legend: 🚀 Fastest   💨 Middle   🐢 Slowest"
echo

# ─────────────────────────────────────────────
#  Local machine info (ARM64 + Rosetta x86_64)
# ─────────────────────────────────────────────
printf "%b=== Local Machine Info ===%b\n" "$BOLD$CYAN" "$RESET"

CPU_MODEL_ARM=$(sysctl -n machdep.cpu.brand_string)
CORE_COUNT_ARM=$(sysctl -n hw.physicalcpu)
printf "CPU: %s (%s cores)\n" "$CPU_MODEL_ARM" "$CORE_COUNT_ARM"

CPU_MODEL_X86=$(arch -x86_64 sysctl -n machdep.cpu.brand_string 2>/dev/null)
CORE_COUNT_X86=$(arch -x86_64 sysctl -n hw.physicalcpu 2>/dev/null)
printf "Rosetta Emulation CPU: %s (%s cores)\n\n" "$CPU_MODEL_X86" "$CORE_COUNT_X86"

# ─────────────────────────────────────────────
#  Remote AMD machine info (robust)
# ─────────────────────────────────────────────
printf "%b=== Remote Machine Info (%s) ===%b\n" "$BOLD$CYAN" "$REMOTE_HOST" "$RESET"

REMOTE_LSCPU=$(ssh "$REMOTE_HOST" "lscpu")

REMOTE_MODEL=$(echo "$REMOTE_LSCPU" | awk -F: '/Model name/ {gsub(/^ +| +$/,"",$2); print $2}')
CORES_PER_SOCKET=$(echo "$REMOTE_LSCPU" | awk -F: '/[Cc]ore\(s\) per socket/ {gsub(/^ +| +$/,"",$2); print $2}')
SOCKETS=$(echo "$REMOTE_LSCPU" | awk -F: '/Socket/ {gsub(/^ +| +$/,"",$2); print $2}')
[ -z "$SOCKETS" ] && SOCKETS=1

REMOTE_CORES=$(( CORES_PER_SOCKET * SOCKETS ))
printf "CPU: %s (%s cores)\n\n" "$REMOTE_MODEL" "$REMOTE_CORES"

# ─────────────────────────────────────────────
#  Benchmarks (one run each)
# ─────────────────────────────────────────────
printf "💻 %bRunning ARM64 benchmark...%b\n" "$YELLOW" "$RESET"
ARM64_TIME=$(/usr/bin/time -p sh -c "dd if=/dev/zero bs=$BS count=$COUNT status=none | sha512sum >/dev/null" 2>&1 | awk '/real/{print $2}')
printf " → ARM64 %bdone%b (%ss)\n\n" "$GREEN" "$RESET" "$ARM64_TIME"

printf "💻 %bRunning x86_64 (Rosetta) benchmark...%b\n" "$YELLOW" "$RESET"
X86_TIME=$(/usr/bin/time -p sh -c "dd if=/dev/zero bs=$BS count=$COUNT status=none | arch -x86_64 sha512sum >/dev/null" 2>&1 | awk '/real/{print $2}')
printf " → x86_64 Rosetta %bdone%b (%ss)\n\n" "$GREEN" "$RESET" "$X86_TIME"

printf "🖥️  %bRunning AMD benchmark (remote)...%b\n" "$YELLOW" "$RESET"
AMD_TIME=$(ssh "$REMOTE_HOST" "/usr/bin/time -p sh -c \"dd if=/dev/zero bs=$BS count=$COUNT status=none | sha512sum >/dev/null\"" 2>&1 | awk '/real/{print $2}')
printf " → AMD remote %bdone%b (%ss)\n\n" "$GREEN" "$RESET" "$AMD_TIME"

# ─────────────────────────────────────────────
#  Ranking
# ─────────────────────────────────────────────
FASTEST=$(printf "%s\n%s\n%s\n" "$ARM64_TIME" "$X86_TIME" "$AMD_TIME" | sort -n | head -n1)
SLOWEST=$(printf "%s\n%s\n%s\n" "$ARM64_TIME" "$X86_TIME" "$AMD_TIME" | sort -n | tail -n1)

rank_for() {
  local t="$1"
  if [[ "$t" == "$FASTEST" ]]; then
    echo "$GREEN" "FASTEST" "🚀"
  elif [[ "$t" == "$SLOWEST" ]]; then
    echo "$RED" "SLOWEST" "🐢"
  else
    echo "$YELLOW" "MIDDLE" "💨"
  fi
}

# ─────────────────────────────────────────────
#  ASCII Table (fits 80 cols)
# ─────────────────────────────────────────────
border="+--------------------------------+------------+-----------+"

printf "%b=== Benchmark Results ===%b\n" "$BOLD$CYAN" "$RESET"
echo "$border"
printf "| %-30s | %-10s | %-9s |\n" "System" "Time(s)" "Rank"
echo "$border"

print_row() {
  local sys="$1" t="$2"
  read -r color label emoji < <(rank_for "$t")
  printf "| %-30s | " "$sys"
  printf "%b%10s%b | " "$color" "$t" "$RESET"
  printf "%-9s |\n" "$label"
}

print_row "Apple Silicon ARM64"   "$ARM64_TIME"
print_row "Apple Silicon x86_64" "$X86_TIME"
print_row "AMD Remote"           "$AMD_TIME"

echo "$border"
echo

# ─────────────────────────────────────────────
#  Winner Line
# ─────────────────────────────────────────────
winner_system=""
if [[ "$FASTEST" == "$ARM64_TIME" ]]; then winner_system="Apple Silicon ARM64"
elif [[ "$FASTEST" == "$X86_TIME" ]]; then winner_system="Apple Silicon x86_64"
else winner_system="AMD Remote"; fi

printf "%bWinner:%b %s 🚀\n" "$BOLD" "$RESET" "$winner_system"

