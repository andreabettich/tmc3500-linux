#!/bin/sh
set -eu

if [ "$#" -ne 4 ]; then
    echo "usage: sh tools/macos-send-job.sh device-uri job-id config.toml job.prn" >&2
    exit 2
fi

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
uri=$1
job_id=$2
config=$3
job=$4
backend=${TMC3500_BACKEND_BIN:-"$root/target/release/tmc3500"}

case "$job_id" in
    ''|*[!A-Za-z0-9_-]*)
        echo "job ID must contain only letters, digits, underscores or hyphens" >&2
        exit 2
        ;;
esac
if [ "${#job_id}" -gt 32 ]; then
    echo "job ID must be at most 32 characters" >&2
    exit 2
fi
if [ ! -x "$backend" ] || [ ! -f "$config" ] || [ ! -r "$config" ] || [ ! -s "$job" ]; then
    echo "missing backend, readable configuration, or nonempty job" >&2
    exit 1
fi

DEVICE_URI="$uri" TMC3500_CONFIG="$config" "$backend" \
    "$job_id" local offline 1 '' "$job"
