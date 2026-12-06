#!/usr/bin/env bash
# main に新しいコミットが入っていたら、public-appserver に反映する（CD）。
# cron から 5 分ごとに呼ぶ想定。手順と、やめ方は docs/deploy.md の「自動反映」。
#
# 1. origin/main を fetch する。前回反映したコミットと同じなら何もしない
# 2. そのコミットの GitHub Actions（CI）がすべて成功しているか確かめる。まだ走っている・失敗したなら反映しない
# 3. git merge --ff-only で取り込む（サーバー上で手で変えたファイルがあれば止まる）
# 4. コード（frontend/ や backend/ の Go、docker/ など）が変わったときだけ docker compose up -d --build で作り直す。
#    backend/seeds/ や docs/ だけの変更なら、取り込むだけで backend が 30 秒以内に読み直す
#
# 記録は リポジトリ直下の .deploy/（git 管理外）に置く:
#   .deploy/deploy.log   何をしたか（直近 1000 行）
#   .deploy/deployed     最後に反映したコミット
#   .deploy/failed       作り直しに失敗したコミット（同じコミットでは作り直しを繰り返さない）
#
# 使い方:
#   scripts/deploy.sh           ふだん（cron）
#   scripts/deploy.sh --force   CI の確認を飛ばし、変更が無くても作り直す（手で直したいとき）

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
BRANCH="${DEPLOY_BRANCH:-main}"
GITHUB_REPO="${GITHUB_REPO:-dice-2004/my_portfolio}"
GITHUB_API="${GITHUB_API:-https://api.github.com}"
COMPOSE="${COMPOSE:-docker compose}"
FORCE=0
[ "${1:-}" = "--force" ] && FORCE=1

cd "$REPO_DIR"
STATE_DIR="$REPO_DIR/.deploy"
mkdir -p "$STATE_DIR"
LOG="$STATE_DIR/deploy.log"

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG"
}

trim_log() {
  if [ -f "$LOG" ] && [ "$(wc -l <"$LOG")" -gt 1000 ]; then
    tail -n 1000 "$LOG" >"$LOG.tmp" && mv "$LOG.tmp" "$LOG"
  fi
}
trap trim_log EXIT

# 前の回がまだ作り直し中なら、この回は何もしない
exec 9>"$STATE_DIR/lock"
if ! flock -n 9; then
  exit 0
fi

if ! git fetch -q origin "$BRANCH"; then
  log "git fetch に失敗しました（ネットワーク？）。次の回にもう一度試します"
  exit 1
fi
target="$(git rev-parse "origin/$BRANCH")"
short="${target:0:7}"

if [ -f "$STATE_DIR/deployed" ]; then
  deployed="$(cat "$STATE_DIR/deployed")"
  first_run=0
else
  # 初めての実行。今のコンテナがどのコミットのものか分からないので、必ず作り直す
  deployed="$(git rev-parse HEAD)"
  first_run=1
fi

if [ "$FORCE" = 0 ] && [ "$first_run" = 0 ] && [ "$target" = "$deployed" ]; then
  exit 0
fi
if [ "$FORCE" = 0 ] && [ -f "$STATE_DIR/failed" ] && [ "$(cat "$STATE_DIR/failed")" = "$target" ]; then
  # 前の回に作り直しで失敗したコミット。次のコミットが来るまで待つ（--force で再挑戦できる）
  exit 0
fi

# ---- CI の結果を確かめる（公開リポジトリなのでトークンは要らない） ----
ci_state() {
  local json statuses conclusions
  json="$(curl -fsS --max-time 20 -H 'Accept: application/vnd.github+json' \
    "$GITHUB_API/repos/$GITHUB_REPO/commits/$target/check-runs?per_page=100")" || { echo unknown; return; }
  statuses="$(printf '%s' "$json" | grep -o '"status": *"[a-z_]*"' | sed 's/.*"\([a-z_]*\)"$/\1/' || true)"
  conclusions="$(printf '%s' "$json" | grep -o '"conclusion": *"[a-z_]*"' | sed 's/.*"\([a-z_]*\)"$/\1/' || true)"
  if [ -z "$statuses" ]; then
    echo pending # CI がまだ始まっていない
  elif printf '%s\n' "$statuses" | grep -qv '^completed$'; then
    echo pending
  elif printf '%s\n' "$conclusions" | grep -qvE '^(success|skipped|neutral)$'; then
    echo failure
  else
    echo success
  fi
}

if [ "$FORCE" = 0 ]; then
  case "$(ci_state)" in
    success) ;;
    pending) exit 0 ;; # 終わるのを次の回に待つ
    failure)
      if [ "$(cat "$STATE_DIR/ci-failed" 2>/dev/null || true)" != "$target" ]; then
        log "$short: CI が失敗しているので反映しません"
        echo "$target" >"$STATE_DIR/ci-failed"
      fi
      exit 0
      ;;
    *)
      log "$short: GitHub に CI の結果を聞けませんでした。次の回にもう一度試します"
      exit 1
      ;;
  esac
fi

# ---- 取り込む ----
if [ "$(git rev-parse --abbrev-ref HEAD)" != "$BRANCH" ]; then
  log "$BRANCH 以外のブランチ（$(git rev-parse --abbrev-ref HEAD)）にいるので止めます"
  exit 1
fi
if ! git merge -q --ff-only "origin/$BRANCH"; then
  log "$short: git merge --ff-only できませんでした。サーバー上で変えたファイルやコミットがないか git status で確かめてください"
  exit 1
fi

# ---- コードが変わったときだけ作り直す ----
needs_build=$FORCE
[ "$first_run" = 1 ] && needs_build=1
if [ "$needs_build" = 0 ]; then
  while IFS= read -r f; do
    case "$f" in
      backend/seeds/* | docs/* | *.md | .github/*) ;;
      *) needs_build=1 ;;
    esac
  done < <(git diff --name-only "$deployed" "$target")
fi

if [ "$needs_build" = 1 ]; then
  log "$short: コードが変わったので作り直します"
  # 作り直しに失敗しても、動いている古いコンテナはそのまま残る
  read -ra compose <<<"$COMPOSE"
  if ! "${compose[@]}" up -d --build --remove-orphans >>"$LOG" 2>&1; then
    log "$short: 作り直しに失敗しました。サイトは前のまま動いています（ログは上）"
    echo "$target" >"$STATE_DIR/failed"
    exit 1
  fi
  log "$short: 反映しました（作り直しあり）"
else
  log "$short: 反映しました（内容だけの変更なので作り直しなし）"
fi
echo "$target" >"$STATE_DIR/deployed"
rm -f "$STATE_DIR/failed"
