#!/usr/bin/env bash
set -euo pipefail

# mixture of gpt4,5, copilot and local qwen3 - this has been a table layout a fiasco.  but it works!

#jcuff@midnight shabench % ./copilot2.gpt5.sh --difficulty 1 --hosts localhost,localhost.x86_64,amdmini,pishare,linuxmini
#+==================================================================================================+
#|                                                                                                  |
#|                                 Cross-Platform SHA512 Benchmark                                  |
#|                          Block Size: 1M   Count: 1024   Difficulty: 1x                           |
#|                                                                                                  |
#+==================================================================================================+
#→ Running on localhost            ✔ : 1-core 1.94 s, 10-core 3.27 s
#→ Running on localhost.x86_64     ✔ : 1-core 1.70 s, 10-core 2.34 s
#→ Running on amdmini              ✔ : 1-core 2.01 s, 16-core 4.67 s
#→ Running on pishare              ✔ : 1-core 7.41 s, 4-core 10.51 s
#→ Running on linuxmini            ✔ : 1-core 5.63 s, 1-core 5.76 s
#+-------------------------------------+----------------+------------------+------------------------+
#| System                              | 1-core(s)      | Max-core(s)      | Scaling Eff(%)         |
#+-------------------------------------+----------------+------------------+------------------------+
#| localhost                           |           1.94 |             3.27 |                 590.00 |
#| ARM64 - Apple M4                    |                |                  |                        |
#+-------------------------------------+----------------+------------------+------------------------+
#| localhost.x86_64                    |           1.70 |             2.34 |                 720.00 |
#| x86_64 (Rosetta) - Apple M4         |                |                  |                        |
#+-------------------------------------+----------------+------------------+------------------------+
#| amdmini                             |           2.01 |             4.67 |                 688.00 |
#| x86_64 - AMD Ryzen 9 6900HX with    |                |                  |                        |
#| Radeon Graphics                     |                |                  |                        |
#+-------------------------------------+----------------+------------------+------------------------+
#| pishare                             |           7.41 |            10.51 |                 280.00 |
#| aarch64 - Cortex-A72                |                |                  |                        |
#+-------------------------------------+----------------+------------------+------------------------+
#| linuxmini                           |           5.63 |             5.76 |                  97.00 |
#| unknown - Unknown                   |                |                  |                        |
#+-------------------------------------+----------------+------------------+------------------------+
#|                                     Winner: localhost.x86_64                                     |
#|                               Legend: Fastest Best Scaling Slower                                |
#+==================================================================================================+


# ───────────── CONFIGURABLE WIDTH ─────────────
TABLE_WIDTH=100

# ───────────── COLORS ─────────────
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[31m'
CYAN=$'\033[36m'
BOLD=$'\033[1m'
RESET=$'\033[0m'
GRAY=$'\033[90m'

# ────────── COLUMN WIDTHS ──────────
SYSTEM_COL_WIDTH=35
CORE_COL_WIDTH=14
MAXCORE_COL_WIDTH=16
# For 4 columns, interior formula: sum(widths) = TABLE_WIDTH - (3*N + 1), N=4 -> subtract 13
EFF_COL_WIDTH=$((TABLE_WIDTH - 13 - SYSTEM_COL_WIDTH - CORE_COL_WIDTH - MAXCORE_COL_WIDTH))

repeat() { local c="$1" n="$2"; printf "%${n}s" "" | tr ' ' "$c"; }

print_full_border() {
    printf "+%s+\n" "$(repeat '=' $((TABLE_WIDTH-2)))"
}

# table border uses segments of (col_width + 2) dashes so that "+----+----+...+" aligns with "| <col> |"
print_table_border() {
    printf "+"
    repeat "-" $((SYSTEM_COL_WIDTH + 2))
    printf "+"
    repeat "-" $((CORE_COL_WIDTH + 2))
    printf "+"
    repeat "-" $((MAXCORE_COL_WIDTH + 2))
    printf "+"
    repeat "-" $((EFF_COL_WIDTH + 2))
    printf "+\n"
}

print_centered_row() {
    local msg="$1"
    # strip ANSI for centering
    local plain=$(echo -e "$msg" | sed 's/\x1b\[[0-9;]*m//g')
    local pad_left=$(( (TABLE_WIDTH-2 - ${#plain}) / 2 ))
    local pad_right=$(( TABLE_WIDTH-2 - pad_left - ${#plain} ))
    printf "|%*s%s%*s|\n" "$pad_left" "" "$msg" "$pad_right" ""
}

print_banner_box() {
    print_full_border
    print_centered_row ""
    print_centered_row "Cross-Platform SHA512 Benchmark"
    print_centered_row "Block Size: $block_size   Count: $count   Difficulty: ${difficulty}x"
    print_centered_row ""
    print_full_border
}

print_table_header() {
    printf "| %-*s | %-*s | %-*s | %-*s |\n" \
        $SYSTEM_COL_WIDTH "System" \
        $CORE_COL_WIDTH "1-core(s)" \
        $MAXCORE_COL_WIDTH "Max-core(s)" \
        $EFF_COL_WIDTH "Scaling Eff(%)"
}

# prints a single data row; t1_colored, max_colored, eff_colored may include ANSI
print_table_row_color() {
    local sys="$1"
    local t1_plain="$2"
    local max_plain="$3"
    local eff_plain="$4"
    local t1_color="${5:-}"
    local max_color="${6:-}"
    local eff_color="${7:-}"

    # Ensure padding uses plain text widths, but print with colors if provided.
    printf "| %-*s | %b%*s%b | %b%*s%b | %b%*s%b |\n" \
        $SYSTEM_COL_WIDTH "$sys" \
        "$t1_color" $CORE_COL_WIDTH "$t1_plain" "$RESET" \
        "$max_color" $MAXCORE_COL_WIDTH "$max_plain" "$RESET" \
        "$eff_color" $EFF_COL_WIDTH "$eff_plain" "$RESET"
}

# wrap_or_truncate: word-wrap to width, but if a single word > width, hard-break it
wrap_or_truncate() {
    local text="$1"
    local width="$2"
    local line=""
    local word

    # normalize whitespace
    text=$(echo -e "$text" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')

    for word in $text; do
        if (( ${#word} > width )); then
            # flush current line
            if [[ -n "$line" ]]; then
                printf "%s\n" "$line"
                line=""
            fi
            # hard-break the long word
            local w="$word"
            while (( ${#w} > width )); do
                printf "%s\n" "${w:0:width}"
                w="${w:width}"
            done
            line="$w"
        else
            if [[ -z "$line" ]]; then
                line="$word"
            elif (( ${#line} + 1 + ${#word} <= width )); then
                line="$line $word"
            else
                printf "%s\n" "$line"
                line="$word"
            fi
        fi
    done

    if [[ -n "$line" ]]; then
        printf "%s\n" "$line"
    fi
}

print_table_folded() {
    local arch="$1"
    local model="$2"
    # combine arch and model lines; preserve order
    local combined="$arch"
    # if model is non-empty, add separator
    if [[ -n "$model" ]]; then
        combined="$combined - $model"
    fi

    # read wrapped lines into array safely
    mapfile -t lines < <(wrap_or_truncate "$combined" "$SYSTEM_COL_WIDTH")

    for l in "${lines[@]}"; do
        printf "| %b%-*s%b | %*s | %*s | %*s |\n" \
            "$GRAY" $SYSTEM_COL_WIDTH "$l" "$RESET" \
            $CORE_COL_WIDTH "" \
            $MAXCORE_COL_WIDTH "" \
            $EFF_COL_WIDTH ""
    done
}

# ──────── ARGUMENT PARSING ────────
if [[ $# -lt 2 ]]; then
    echo "Usage: $0 --difficulty <int> --hosts <comma-separated host list>"
    exit 1
fi

difficulty=""
hosts_raw=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --difficulty) difficulty="$2"; shift 2 ;;
        --hosts) hosts_raw="$2"; shift 2 ;;
        *) echo "Unknown argument: $1"; exit 1 ;;
    esac
done

if ! [[ "$difficulty" =~ ^[0-9]+$ ]]; then
    echo "Error: --difficulty must be an integer"
    exit 1
fi

block_size="1M"
base_count=1024
count=$((base_count * difficulty))

# ──────── SYSTEM DETECTION ───────────── (unchanged)
get_local_info() {
    local arch="$1"
    local model="" out_arch="" cores=""
    if [[ "$arch" == "arm64" ]]; then
        model=$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "Apple Silicon")
        out_arch="ARM64"
        cores=$(sysctl -n hw.physicalcpu 2>/dev/null || echo "1")
    elif [[ "$arch" == "x86_64" ]]; then
        model=$(arch -x86_64 sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "Rosetta x86_64")
        out_arch="x86_64 (Rosetta)"
        cores=$(arch -x86_64 sysctl -n hw.physicalcpu 2>/dev/null || echo "1")
    else
        model=$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "Unknown")
        out_arch="$arch"
        cores=$(sysctl -n hw.physicalcpu 2>/dev/null || echo "1")
    fi
    echo "${model:-Unknown}|${out_arch:-Unknown}|${cores:-1}"
}

get_remote_info() {
    local host="$1"
    lscpu_out=$(ssh "$host" "lscpu" 2>/dev/null || echo "")
    model=$(echo "$lscpu_out" | awk -F: '/Model name/ {gsub(/^ +| +$/,"",$2); print $2}')
    arch=$(echo "$lscpu_out" | awk -F: '/Architecture/ {gsub(/^ +| +$/,"",$2); print $2}')
    cores=$(echo "$lscpu_out" | awk -F: '/^CPU\(s\)/ {gsub(/^ +| +$/,"",$2); print $2}')
    [[ -z "$model" ]] && model="Unknown"
    [[ -z "$arch" ]] && arch="Unknown"
    [[ -z "$cores" ]] && cores="1"
    echo "$model|$arch|$cores"
}

# ──────── BENCHMARKING ───────────── (unchanged)
run_single_core() {
    local host="$1" is_rosetta="$2" is_remote="$3"
    local hash_cmd workload
    if [[ "$is_remote" == "true" ]]; then
        hash_cmd="sha512sum"
        workload="dd if=/dev/zero bs=$block_size count=$count status=none | $hash_cmd >/dev/null"
        ssh "$host" "/usr/bin/time -p sh -c '$workload'" 2>&1 | awk '/real/{print $2}'
    else
        if [[ "$is_rosetta" == "true" ]]; then
            hash_cmd="sha512sum"
            workload="dd if=/dev/zero bs=$block_size count=$count status=none | arch -x86_64 $hash_cmd >/dev/null"
        elif [[ "$(uname)" == "Darwin" ]]; then
            hash_cmd="shasum -a 512"
            workload="dd if=/dev/zero bs=$block_size count=$count status=none | $hash_cmd >/dev/null"
        else
            hash_cmd="sha512sum"
            workload="dd if=/dev/zero bs=$block_size count=$count status=none | $hash_cmd >/dev/null"
        fi
        /usr/bin/time -p sh -c "$workload" 2>&1 | awk '/real/{print $2}'
    fi
}

run_multi_core() {
    local host="$1" is_rosetta="$2" is_remote="$3" cores="$4"
    local hash_cmd workload
    [[ "$cores" -lt 1 ]] && cores=1
    if [[ "$is_remote" == "true" ]]; then
        hash_cmd="sha512sum"
        workload="dd if=/dev/zero bs=$block_size count=$count status=none | $hash_cmd >/dev/null"
        ssh "$host" "
        START=\$(date +%s.%N)
        for ((i=1; i<=$cores; i++)); do sh -c '$workload' & done
        wait
        END=\$(date +%s.%N)
        echo \$(echo \$END - \$START | bc -l)
        " 2>/dev/null | head -n1
    else
        if [[ "$is_rosetta" == "true" ]]; then
            hash_cmd="sha512sum"
            workload="dd if=/dev/zero bs=$block_size count=$count status=none | arch -x86_64 $hash_cmd >/dev/null"
        elif [[ "$(uname)" == "Darwin" ]]; then
            hash_cmd="shasum -a 512"
            workload="dd if=/dev/zero bs=$block_size count=$count status=none | $hash_cmd >/dev/null"
        else
            hash_cmd="sha512sum"
            workload="dd if=/dev/zero bs=$block_size count=$count status=none | $hash_cmd >/dev/null"
        fi
        local start=$(date +%s.%N)
        for ((i=1; i<=$cores; i++)); do sh -c "$workload" & done
        wait
        local end=$(date +%s.%N)
        echo "scale=2; $end - $start" | bc
    fi
}

# ───────────── BANNER ─────────────
print_banner_box

# ───────────── BENCHMARK PROGRESS ─────────────
IFS=',' read -ra hosts <<< "$hosts_raw"
declare -a results

for host_entry in "${hosts[@]}"; do
    host="${host_entry%%.*}"
    variant="${host_entry#*.}"
    [[ "$host_entry" == "$host" ]] && variant=""
    is_remote="false"
    is_rosetta="false"
    arch=""
    model=""
    cores=""

    # Detect system info
    if [[ "$host" == "localhost" ]]; then
        local_arch=$(uname -m)
        if [[ "$variant" == "x86_64" ]]; then
            is_rosetta="true"
            IFS='|' read -r model arch cores <<< "$(get_local_info "x86_64")"
        else
            IFS='|' read -r model arch cores <<< "$(get_local_info "$local_arch")"
        fi
        [[ -z "$model" ]] && model="Unknown"
        [[ -z "$arch" ]] && arch="$local_arch"
        [[ -z "$cores" ]] && cores="1"
    else
        is_remote="true"
        IFS='|' read -r model arch cores <<< "$(get_remote_info "$host")"
        [[ -z "$model" ]] && model="Unknown"
        [[ -z "$arch" ]] && arch="Unknown"
        [[ -z "$cores" ]] && cores="1"
    fi

    # Run benchmarks
    printf "→ Running on ${CYAN}${BOLD}%-20s${RESET} ..." "$host_entry"
    t1=$(run_single_core "$host" "$is_rosetta" "$is_remote")
    tm=$(run_multi_core "$host" "$is_rosetta" "$is_remote" "$cores")
    t1=$(printf "%.2f" "$t1")
    tm=$(printf "%.2f" "$tm")
    eff=$(echo "scale=2; ($t1 / $tm) * $cores * 100" | bc -l)
    eff=$(printf "%.2f" "$eff")
    printf "\r→ Running on ${CYAN}${BOLD}%-20s${RESET} ${GREEN}✔${RESET} : 1-core ${YELLOW}%.2f s${RESET}, %d-core ${YELLOW}%.2f s${RESET}\n" \
        "$host_entry" "$t1" "$cores" "$tm"

    # Truncate system name to fit columns (single-line name)
    system_name="$host_entry"
    if [[ ${#system_name} -gt $SYSTEM_COL_WIDTH ]]; then
        system_name="${system_name:0:$((SYSTEM_COL_WIDTH-3))}..."
    fi

    results+=("$system_name|$arch|$model|$t1|$cores|$tm|$eff")
done

# ───────────── TABLE ─────────────
print_table_border
print_table_header
print_table_border

best_1core=$(printf "%s\n" "${results[@]}" | awk -F'|' '{print $4}' | sort -n | head -n1)
worst_1core=$(printf "%s\n" "${results[@]}" | awk -F'|' '{print $4}' | sort -n | tail -n1)

best_maxcore=$(printf "%s\n" "${results[@]}" | awk -F'|' '{print $6}' | sort -n | head -n1)
worst_maxcore=$(printf "%s\n" "${results[@]}" | awk -F'|' '{print $6}' | sort -n | tail -n1)

best_eff=$(printf "%s\n" "${results[@]}" | awk -F'|' '{print $7}' | sort -nr | head -n1)
worst_eff=$(printf "%s\n" "${results[@]}" | awk -F'|' '{print $7}' | sort -n | head -n1)

for row in "${results[@]}"; do
    IFS='|' read -r system arch model t1 cores tm eff <<< "$row"

    # default (no color)
    t1_color="$RESET"; max_color="$RESET"; eff_color="$RESET"

    # mark fastest/slowest for 1-core
    if [[ "$t1" == "$best_1core" ]]; then
        t1_color=$GREEN
    elif [[ "$t1" == "$worst_1core" ]]; then
        t1_color=$RED
    fi

    # mark fastest/slowest for multi-core
    if [[ "$tm" == "$best_maxcore" ]]; then
        max_color=$GREEN
    elif [[ "$tm" == "$worst_maxcore" ]]; then
        max_color=$RED
    fi

    # best scaling (yellow) and worst scaling (red)
    if [[ "$eff" == "$best_eff" ]]; then
        eff_color=$YELLOW
    elif [[ "$eff" == "$worst_eff" ]]; then
        eff_color=$RED
    fi

    # print row using plain values + color prefixes
    print_table_row_color "$system" "$t1" "$tm" "$eff" "$t1_color" "$max_color" "$eff_color"
    print_table_folded "$arch" "$model"
    print_table_border
done

# ────────────── SUMMARY & LEGEND ──────────────
winner_system=$(printf "%s\n" "${results[@]}" | awk -F'|' -v val="$best_1core" '$4==val{print $1; exit}')
print_centered_row "Winner: $winner_system"
print_centered_row "Legend: ${GREEN}Fastest${RESET} ${YELLOW}Best Scaling${RESET} ${RED}Slower${RESET}"
print_full_border
