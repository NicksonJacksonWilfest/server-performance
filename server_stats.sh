#!/usr/bin/env bash
# /Users/distrodev/IT/devOps/scripting/server_performance/server_stats.sh
# Portable Linux script to show basic server performance stats

set -euo pipefail

human() {
    # convert bytes to human readable form
    bytes=$1
    awk -v b="$bytes" 'BEGIN{
        suf[0]="B"; suf[1]="KB"; suf[2]="MB"; suf[3]="GB"; suf[4]="TB"; suf[5]="PB";
        i=0;
        while(b>=1024 && i<5){ b/=1024; i++ }
        if(b==int(b)) printf("%d %s", int(b), suf[i]);
        else printf("%.1f %s", b, suf[i]);
    }'
}

cpu_usage() {
    # read aggregated cpu fields, wait 1s and compute used %
    read -r _ user nice system idle iowait irq softirq steal < /proc/stat
    total1=$((user+nice+system+idle+iowait+irq+softirq+steal))
    idle1=$((idle + iowait))
    sleep 1
    read -r _ user nice system idle iowait irq softirq steal < /proc/stat
    total2=$((user+nice+system+idle+iowait+irq+softirq+steal))
    idle2=$((idle + iowait))
    totald=$((total2 - total1))
    idled=$((idle2 - idle1))
    used=$((totald - idled))
    if [ "$totald" -le 0 ]; then
        echo "0.0%"
    else
        awk -v u="$used" -v t="$totald" 'BEGIN{ printf("%.1f%%", (u*100)/t) }'
    fi
}

mem_usage() {
    # use /proc/meminfo: MemTotal and MemAvailable (kB)
    mem_kb_total=$(awk '/MemTotal/ {print $2}' /proc/meminfo)
    mem_kb_avail=$(awk '/MemAvailable/ {print $2}' /proc/meminfo)
    mem_kb_used=$((mem_kb_total - mem_kb_avail))
    total_bytes=$((mem_kb_total * 1024))
    used_bytes=$((mem_kb_used * 1024))
    pct=$(awk -v u="$mem_kb_used" -v t="$mem_kb_total" 'BEGIN{ if(t==0) print "0.0"; else printf("%.1f", (u*100)/t) }')
    echo "$(human "$used_bytes") used / $(human "$total_bytes") total (${pct}%)"
}

disk_usage() {
    # aggregate df across mounted filesystems, exclude tmpfs & devtmpfs
    # use 1-byte blocks for accurate sums (df -B1), -P for consistent columns
    if df -B1 -x tmpfs -x devtmpfs -P . >/dev/null 2>&1; then
        # parse df output summing columns 2=size,3=used,4=avail
        # print each value on its own line and read into an array for robustness
        mapfile -t vals < <(df -B1 -x tmpfs -x devtmpfs -P | awk 'NR>1 {size+=$2; used+=$3; avail+=$4} END{print size+0; print used+0; print avail+0}')
        total_size=${vals[0]:-0}
        total_used=${vals[1]:-0}
        total_avail=${vals[2]:-0}
    else
        # fallback: without -B1 (rare)
        mapfile -t vals < <(df -x tmpfs -x devtmpfs -P | awk 'NR>1 {size+=$2; used+=$3; avail+=$4} END{print size+0; print used+0; print avail+0}')
        total_size=${vals[0]:-0}
        total_used=${vals[1]:-0}
        total_avail=${vals[2]:-0}
        # df without -B1 gives 1K blocks, convert to bytes
        total_size=$((total_size * 1024))
        total_used=$((total_used * 1024))
        total_avail=$((total_avail * 1024))
    fi

    pct=$(awk -v u="$total_used" -v t="$total_size" 'BEGIN{ if(t==0) print "0.0"; else printf("%.1f", (u*100)/t) }')
    echo "$(human "$total_used") used / $(human "$total_size") total (${pct}%)"
}

top_procs_by_cpu() {
    echo "Top 5 processes by CPU:"
    # header + top5
    ps -eo pid,pcpu,pmem,user,comm --sort=-pcpu | head -n 6
}

top_procs_by_mem() {
    echo "Top 5 processes by MEM:"
    ps -eo pid,pcpu,pmem,user,comm --sort=-pmem | head -n 6
}

# Output
printf "CPU Usage: %s\n" "$(cpu_usage)"
printf "Memory: %s\n" "$(mem_usage)"
printf "Disk: %s\n" "$(disk_usage)"
echo
top_procs_by_cpu
echo
top_procs_by_mem

exit 0
