#!/usr/bin/env bash
# 只读环境预检查：不安装、不提权、不登录、不改变 Git 仓库。
set -u
printf 'Morph read-only preflight\n'
printf 'Working directory: %s\n' "$PWD"
for name in uname sw_vers xcodebuild xcrun swift git gh brew; do
  if command -v "$name" >/dev/null 2>&1; then
    printf '[present] %s: %s\n' "$name" "$(command -v "$name")"
  else
    printf '[missing] %s\n' "$name"
  fi
done
printf '\nOS: '; uname -s
printf 'CPU: '; uname -m
if command -v sw_vers >/dev/null 2>&1; then sw_vers; fi
if command -v xcodebuild >/dev/null 2>&1; then xcodebuild -version 2>&1 || true; fi
if command -v git >/dev/null 2>&1; then git status -sb 2>&1 || true; git remote -v 2>&1 || true; fi
if command -v gh >/dev/null 2>&1; then gh auth status 2>&1 || true; fi
