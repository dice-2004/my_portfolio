# 本番の起動と更新

public-appserver（10.10.10.52）の `/opt/docker/my_portfolio` で、root で動かす前提です。
Cloudflare Tunnel はこれまでどおり frontend の 3031 番につなぎます（ポートは変わっていません）。

## 2 つの compose ファイル

| ファイル | 使う場所 | 中身 |
|------|------|------|
| `docker-compose.yml` | 本番（public-appserver） | イメージを作るときに 1 回だけ `next build` と `go build` をして、起動時はビルド済みのものを動かす |
| `docker-compose.dev.yml` | 手元での開発 | ソースをマウントして、保存するたびに自動で作り直す（`npm run dev` と air） |

以前は本番でも、frontend がコンテナを起動するたびに `npm install && npm run build` をしていて、backend は開発用の air で動いていました。

## 更新のしかた

```bash
cd /opt/docker/my_portfolio
git pull
docker compose up -d --build
```

- 作品・経歴・スキル・自己紹介（`backend/seeds/`）だけの変更なら、`git pull` だけで 30 秒以内に反映されます。`--build` は要りません。
- コード（`frontend/`、`backend/` の Go、`docker/`）が変わったときは `docker compose up -d --build` で作り直します。N100 では初回は数分かかり、2 回目からは変わった部分だけを作り直します。
- 作り直しのあいだも古いコンテナは動き続け、入れ替えは数秒です。
- `restart: unless-stopped` を付けたので、サーバーを再起動してもコンテナは自動で上がります。

## 自動反映（CD）

main にマージすると、public-appserver が 5 分おきに確かめて自動で反映します。仕組みは `scripts/deploy.sh` と cron の 1 行だけで、常駐するプログラムや GitHub のトークンは増えません。

1. `git fetch` して、前回反映したコミットから main が進んでいるか確かめる
2. そのコミットの CI（GitHub Actions）がすべて成功しているか、GitHub の公開 API に聞く。走っている途中なら次の回まで待ち、失敗していれば反映しない
3. `git merge --ff-only` で取り込む
4. コード（`frontend/`、`backend/` の Go、`docker/`、`docker-compose.yml` など）が変わったときだけ `docker compose up -d --build` で作り直す。`backend/seeds/`・`docs/`・`*.md` だけの変更なら取り込むだけ（backend が 30 秒以内に読み直す）

マージしてから反映されるまでは、CI が終わるまで（数分）+ 最大 5 分です。作り直しに失敗しても、動いている古いコンテナはそのまま残ります。

### 入れる前の確認（public-appserver で）

次の 4 つを確かめてください。どれかが違ったら、入れる前に教えてください。

```bash
cd /opt/docker/my_portfolio
git status                      # 「On branch main」「nothing to commit」なら OK（手で変えたファイルがあると反映が止まる）
git remote get-url origin       # https://github.com/dice-2004/my_portfolio.git なら OK（パスワードなしで fetch できる）
systemctl is-active cron        # active なら OK
docker compose version          # 結果を教えてください（下の注意を参照）
```

注意: `docker-compose.yml` のビルド設定には、以前 DNS の不具合を避けるために入れた `network: host` があります。新しい Docker Compose ではビルドが「additional privileges requested: pass "--allow=network.host"」で止まることがあります（GitHub Actions で実際に起きた）。`docker compose up -d --build` を手で打ってこのエラーが出たら、教えてください。

### 入れ方

PR #17（本番用イメージ）とこの仕組みが main に入ってから行います。

```bash
cd /opt/docker/my_portfolio
git pull
scripts/deploy.sh --force       # 1 回目は手で動かす。本番用イメージへの切り替えで、N100 では数分かかる
tail -n 20 .deploy/deploy.log   # 「反映しました（作り直しあり）」が出れば OK

cat > /etc/cron.d/portfolio-deploy <<'CRON'
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
*/5 * * * * root /opt/docker/my_portfolio/scripts/deploy.sh >/dev/null 2>&1
CRON
```

### 様子を見る

- `tail -f /opt/docker/my_portfolio/.deploy/deploy.log` に、反映したコミット・CI の失敗・作り直しの失敗が 1 行ずつ残ります（直近 1000 行）。
- 作り直しに失敗したコミットは、次のコミットが来るまで作り直しを繰り返しません。直したいときは `scripts/deploy.sh --force`（CI の確認を飛ばして作り直す）。
- 一時的に止めたいときは `/etc/cron.d/portfolio-deploy` の行頭に `#` を付けます。

### 足したものと、やめ方

| 足したもの | やめ方 |
|------|------|
| `/etc/cron.d/portfolio-deploy`（1 ファイル） | `rm /etc/cron.d/portfolio-deploy` |
| `/opt/docker/my_portfolio/.deploy/`（ログと、最後に反映したコミット。git 管理外） | `rm -rf /opt/docker/my_portfolio/.deploy` |

どちらも消せば、今までどおり手で `git pull` する運用に戻ります。

## データの置き場所

- DB は `backend/data/portfolio.db`（以前と同じ場所）。AI チャット用の埋め込みもここに入っているので、消すと作り直しで Gemini の無料枠を使います。
- Obsidian のノートは今までどおり `.env` の `OBSIDIAN_VAULT_DIR`（手順は [obsidian-sync.md](obsidian-sync.md)）。

## 開発用で動かすとき（手元のマシン）

```bash
docker compose -f docker-compose.dev.yml up
```

frontend: http://localhost:3031 / backend: http://localhost:8031。本番用とコンテナ名が同じなので、同じマシンで両方を同時には動かせません。

## 困ったとき

- 古いコードに戻す: `git checkout <コミット>` してから `docker compose up -d --build`。
- 使わなくなった古いイメージを消す: `docker image prune`（動いているコンテナのイメージは消えません）。
