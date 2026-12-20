#!/usr/bin/env bash
# Issue の状態を表すラベル（「AI: 」で始まるもの）を、指定した1つに付け替える。ほかのラベルは変えない。
# ai-implement.yml の start ジョブと finish ジョブが使う。
#
# 使い方: set-status.sh <ラベル>
# 使う環境変数: GH_TOKEN、ISSUE_NUMBER、GITHUB_REPOSITORY
set -euo pipefail

status="$1"
path="repos/${GITHUB_REPOSITORY}/issues/${ISSUE_NUMBER}"

labels=$(gh api "$path" --jq '[.labels[].name]')
printf '%s' "$labels" \
  | jq --arg status "$status" '{labels: (map(select(startswith("AI: ") | not)) + [$status])}' \
  | gh api --method PUT "$path/labels" --input - > /dev/null
