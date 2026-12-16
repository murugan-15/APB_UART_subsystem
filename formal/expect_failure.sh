#!/usr/bin/env bash
set -u
if [ "$#" -ne 5 ]; then
  echo "usage: expect_failure.sh <job-dir> <config.sby> <top> <source-file> <line>" >&2
  exit 2
fi
dir=$1
config=$2
top=$3
source_file=$4
line=$5
if sby -f -d "$dir" "$config" prove; then
  echo "UNEXPECTED PASS: $config"
  exit 1
else
  rc=$?
fi
if [ "$rc" -ne 2 ]; then
  echo "UNEXPECTED SBY EXIT $rc: $config"
  exit 1
fi
if ! grep -Eq "Assert failed in ${top}: ${source_file}:${line}[.]" "$dir/logfile.txt"; then
  echo "WRONG ASSERTION: $config did not fail at ${top}:${source_file}:${line}"
  exit 1
fi
if ! grep -q '^FAIL' "$dir/status"; then
  echo "MISSING FAIL STATUS: $config"
  exit 1
fi
echo "EXPECTED FAILURE: $config at ${top}:${source_file}:${line}"
