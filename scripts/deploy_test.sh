#!/usr/bin/env bash
# scripts/deploy.sh のテスト。偽の origin（ローカルの bare リポジトリ）、偽の GitHub API（python の http.server）、
# 偽の docker compose（呼ばれたことを記録するだけ）を使うので、ネットワークも docker も要らない。
#   bash scripts/deploy_test.sh
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)/deploy.sh"
WORK="$(mktemp -d)"
trap 'kill "$API_PID" 2>/dev/null || true; rm -rf "$WORK"' EXIT
cd "$WORK"

export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

# 偽の GitHub API。api/repos/o/r/commits/<sha>/check-runs に返したい JSON を置く
mkdir -p api
PORT=$((20000 + RANDOM % 20000))
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory api >/dev/null 2>&1 &
API_PID=$!
for _ in $(seq 1 50); do curl -fs "http://127.0.0.1:$PORT/" >/dev/null 2>&1 && break; sleep 0.1; done

ci() { # ci <sha> <status> <conclusion>
  mkdir -p "api/repos/o/r/commits/$1"
  printf '{\n  "total_count": 1,\n  "check_runs": [\n    {\n      "name": "frontend",\n      "status": "%s",\n      "conclusion": %s\n    }\n  ]\n}\n' \
    "$2" "$3" >"api/repos/o/r/commits/$1/check-runs"
}

# 偽の docker compose
cat >fake-compose <<'EOS'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
[ "${FAIL_BUILD:-0}" = 1 ] && exit 1
exit 0
EOS
chmod +x fake-compose

git init -q --bare -b main origin.git
git clone -q origin.git dev 2>/dev/null
git -C dev commit -q --allow-empty -m init
git -C dev push -q origin main 2>/dev/null
git clone -q origin.git server
mkdir -p server/scripts && cp "$SRC" server/scripts/deploy.sh

export REPO_DIR="$WORK/server" GITHUB_REPO=o/r GITHUB_API="http://127.0.0.1:$PORT" COMPOSE="$WORK/fake-compose" CALLS="$WORK/calls"
: >"$CALLS"

commit() { # commit <file> → 新しいコミットの sha
  mkdir -p "dev/$(dirname "$1")"
  echo "$RANDOM" >>"dev/$1"
  git -C dev add -A && git -C dev commit -q -m "$1" && git -C dev push -q origin main
  git -C dev rev-parse HEAD
}
run() { bash "$WORK/server/scripts/deploy.sh" "$@" >/dev/null 2>&1 || true; }
builds() { wc -l <"$CALLS" | tr -d ' '; }
head_is() { [ "$(git -C server rev-parse HEAD)" = "$1" ]; }
fail() { echo "NG: $*"; cat server/.deploy/deploy.log; exit 1; }

# 1. 初回は CI が通っていれば必ず作り直す
sha=$(git -C dev rev-parse HEAD); ci "$sha" completed '"success"'
run; [ "$(builds)" = 1 ] || fail "初回に作り直していない"
grep -q -- "up -d --build" "$CALLS" || fail "compose の引数が違う"

# 2. 変更が無ければ何もしない
run; [ "$(builds)" = 1 ] || fail "変更が無いのに作り直した"

# 3. seeds だけの変更は取り込むが作り直さない
sha=$(commit backend/seeds/about.json); ci "$sha" completed '"success"'
run; head_is "$sha" || fail "seeds の変更を取り込んでいない"; [ "$(builds)" = 1 ] || fail "seeds だけなのに作り直した"

# 4. CI が走っている間は取り込まない。終わったら取り込み、コードの変更なので作り直す
sha=$(commit frontend/src/page.tsx); ci "$sha" in_progress null
run; head_is "$sha" && fail "CI が終わる前に取り込んだ"
ci "$sha" completed '"success"'
run; head_is "$sha" || fail "CI が通ったのに取り込んでいない"; [ "$(builds)" = 2 ] || fail "コードの変更で作り直していない"

# 5. CI がまだ始まっていない（結果が無い）ときも取り込まない
sha=$(commit backend/main.go)
run; head_is "$sha" && fail "CI の結果が無いのに取り込んだ"

# 6. CI が失敗したら取り込まない
ci "$sha" completed '"failure"'
run; head_is "$sha" && fail "CI が失敗したのに取り込んだ"
grep -q "CI が失敗" server/.deploy/deploy.log || fail "CI の失敗を記録していない"

# 7. 作り直しに失敗したら deployed を進めず、同じコミットでは繰り返さない。--force で再挑戦できる
sha=$(commit docker/Dockerfile.backend); ci "$sha" completed '"success"'
FAIL_BUILD=1 run; [ "$(builds)" = 3 ] || fail "作り直しを試していない"
[ "$(cat server/.deploy/deployed)" != "$sha" ] || fail "失敗したのに deployed を進めた"
FAIL_BUILD=1 run; [ "$(builds)" = 3 ] || fail "失敗したコミットで作り直しを繰り返した"
run --force; [ "$(builds)" = 4 ] || fail "--force で作り直していない"
[ "$(cat server/.deploy/deployed)" = "$sha" ] || fail "--force の成功を記録していない"

# 8. サーバー上でコミットがあって fast-forward できないときは止まる
git -C server commit -q --allow-empty -m "local"
sha=$(commit frontend/x.ts); ci "$sha" completed '"success"'
run; head_is "$sha" && fail "fast-forward できないのに取り込んだ"
grep -q "ff-only できませんでした" server/.deploy/deploy.log || fail "止まった理由を記録していない"

echo "OK: scripts/deploy.sh のテストがすべて通りました"
