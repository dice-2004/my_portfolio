# 作業ログ (CHANGELOG)

## Phase 1: 基盤構築 (Week 1)

### [2026-03-21] Docker環境とプロジェクトの初期化
* **ステータス**: 完了
* **作業内容**:
  - `docker/` ディレクトリ and `Dockerfile.backend`, `Dockerfile.frontend`, `docker-compose.yml` の雛形作成完了。
  - バックエンド（Go）の `go mod init` および `gin-gonic/gin` のインストール完了。
  - フロントエンド（Next.js）の `npx create-next-app` インストール完了（Tailwind, TypeScript, App Router構成）。
  - `docker compose` によるコンテナ群のバックグラウンド起動と、バックエンドAPIのヘルスチェック（`/api/health`）の疎通確認が完了。
  - CGO無効環境におけるPure GoなSQLiteドライバ（`modernc.org/sqlite`）の採用と、 `backend/internal/repository/` でDB接続ロジックを管理するアーキテクチャへの理解・確認が完了。
  - `backend/internal/repository/db.go` を作成し、`database/sql` における `sql.Open` と `Ping`（遅延接続の仕組み）の学習と実装が完了。
  - SQLiteの `unable to open database file` エラーに対して、ユーザー自身が `os.ReadDir` と `os.Mkdir` を用いてディレクトリの安全な自動生成ロジックを独自実装し、クラッシュを解決（非常に優秀なアプローチ。後にベストプラクティスへリファクタリング済み）。
  - テーブル設計書（`backend/migrations/001_init.sql`）を作成し、SQLite用の `CREATE TABLE` の定義を実装。
  - `os.ReadFile` および `DB.Exec` を用いて、Goの起動時に独自のマイグレーション関数（`RunMigrations`）を自動実行する仕組みを完成させた。
  - **API実装（Model & Repository層）**: `backend/internal/model/works.go` で構造体（JSONタグ）を定義し、`backend/internal/repository/work.go` にてC言語のポインタ（`&`）の概念を用いた `rows.Scan` によるDBレコード取得処理を実装完了。
  - **API実装（Handler層 & Routing）**: `backend/internal/handler/work.go` を作成し、Ginを使ったJSONレスポンス(`c.JSON`)を実装。`main.go` に `GET /api/works` のルーティングを追加完了。
  - **Seedデータ投入**: `001_init.sql` に `INSERT OR IGNORE` 構文で初期データを挿入し、コンテナ起動時にマイグレーションとして実行。`curl` によるAPIの結合テスト（JSON返却）が完璧に貫通した。
  - **自力でのAPI拡張（最終試験）**: ノーヒントで `skills` テーブルのマイグレーションからルーティングまでの全5層をユーザー自身で追加完了し、`/api/skills` のエンドツーエンド開通に成功。
  - **QueryRowの学習**: 配列ではなく単一のオブジェクト（プロフィール情報）を返すための `database/sql` の機構 `DB.QueryRow` と `?`(プリペアドステートメント)を用いた安全な抽出処理を学習・実装し、`/api/about` を開通。
  - **Phase 1 完全修了**: `/api/timeline` も自力で実装・エラー解消まで完遂し、仕様書に定義されていた4つの主要API（works, skills, about, timeline）が全て稼働状態となった。
  - ユーザーから「Goにおける `if` ステートメント内の変数スコープ」と「関数のコールバック渡し（ルーティング）」についての高度な質問があり、その理解度の深さを確認した。

---

### Phase 2: フロントエンド基盤 & UI実装 の進捗
  - **Docker内部ネットワークの連携**: `NEXT.js` の `app/page.tsx` (Server Component) から `http://backend:8080` をフルパス指定でFetchし、Goで作ったJSONデータをブラウザ上に描画することに成功（フロントエンドとバックエンドの邂逅）。
  - **Glassmorphismの適用**: `globals.css` にバックグラウンドのグラデーションを設定し、Tailwind CSSを用いて `bg-white/10 backdrop-blur-md` などのすりガラス効果をカードとテキストに実装し、初期状態の可視化に成功した。
  - **Reactコンポーネントの基礎**: 複雑で長いデザイン（HTML/CSS）の塊を、`Props`（プロパティ）を受け取れる再利用可能な部品 `<GlassCard>` (src/components/GlassCard.tsx) に切り出し、全く異なるAPIレスポンス(`skills`)へも流用（再利用）することに成功。
  - **方針変更**: フロントエンドのレイアウト・CSS装飾といった「本来の学習の核（Next.jsの強力な機能）ではない部分」の記述をAIへ委任し、開発速度とデザイン品質をブーストする「高効率化フェーズ」へ移行。
  - **軌道修正**: ユーザーの的確な指摘により、DESIGN.mdで未着手だったTask（GitHub Actionsバックアップ、共通ヘッダー/フッター、ページ分割等）を補完する作業に回帰。
  - **Phase 2 完全修了**: AIを活用した効率化開発により、`/works`, `/about`, `/contact`, さらにカスタムエラーページ `not-found.tsx (404)` の作成を完了し、モダンなルーティングと要件を全てクリアした。

---

*※ これにより、「Phase 2: フロントエンド基盤 & UI実装」の全タスクが完全コンプリートとなりました。*

### Phase 3: 認証・編集機能 の進捗
  - **Ed25519公開鍵暗号の導入**: バックエンドに `backend/scripts/generate-keys.go` を作成し、`crypto/ed25519` パッケージを用いてパスワード不要の認証基盤となる「秘密鍵・公開鍵」ペアの作成を完遂。
  - **署名検証・JWT発行基盤の構築**: `Challenge-Response` 認証API群（`/challenge`, `/verify`, `/register`）をサーバーに実装し、テストスクリプトによりEd25519の署名付与とサーバー側での数学的検証、さらに「1時間の有効期限を保持するJWTトークン（入館証）」の発行に完璧に成功した。
  - **開発方針の最終シフト**: 認証フローという極めて難易度の高い概念の成立を機に、「AIがソースコードを書き、丁寧に概念を解説し、ユーザーがソースと解説を読んで理解（Code Reading）する」というスタイルへの完全移行を決定。これにより開発は全速力（フルスピード）となる。

### Phase 4: コンテンツ管理基盤 ＆ 全体デザイン刷新 の進捗
  - **CRUD基盤の完全実装**: バックエンドに `works`, `skills`, `timeline`, `about` 全ての追加・更新・削除APIを追加し、強力なJWTミドルウェアによる保護を適用した。
  - **管理画面のコンプリート**: フロントエンドに全ての専用管理画面（`/admin/works`, `/admin/skills`, `/admin/timeline`, `/admin/about`）を作成。遅延ロード（dynamic import）を用いた Markdown エディタの搭載や、スライダーUIの適用など、極めてリッチな体験を実現させた。
  - **至高のUIデザイン改修**: **「おしゃれな感じ」** という要件を達成するため、トップページ（`/`）、アバウトページ（`/about`）、作品一覧（`/works`）を全面的に作り直し。最新のガラスエフェクト（Glassmorphism）、光る背景グラデーション、流线型のタイムライン装飾を加え、さらに独自作成の `<MarkdownRenderer />` (react-markdownを使用) コンポーネントを通すことで、**今までテキストのベタ打ちだった自己紹介や作品詳細が、極上のタイポグラフィ（Markdown装飾付き）で美しく描画される** ようにした。

  
* **発生したエラーとユーザーからの指摘・修正履歴**:
  1. **【エラー】Docker Build時のDNSタイムアウト (`i/o timeout` on `10.255.255.254:53`)**
     - **原因**: ユーザー環境（WSL2 / Docker Desktop）において、Alpine Linuxベース（musl libc）内での `go install` (ビルド時) の名前解決が失敗する特有のネットワークバグが発生した。
     - **ユーザーからの指摘**: 他プロジェクト（GitChat）ではAlpineでも動作していた。
     - **AIの分析・気付き**: ユーザーの言う通り、別プロジェクトでは `npm install` 等を `Dockerfile` 内の `RUN` (ビルド時) ではなく `CMD` (コンテナ起動時) に設計していたため、Docker内ネットワーク特有の遮断を回避できていたことが判明した。非常に鋭い洞察！
     - **修正アクション**: 将来の安定性も考慮し、ベースイメージを `golang:1.26.1-alpine` からDebian系の `golang:1.26.1-bookworm` (Node.js側は `bookworm-slim` ) に変更するとともに、`docker-compose.yml` の `build` セクションに `network: host` を追記して回避。無事バックエンドの初期化に成功。

  2. **【エラー】Next.js初期化時のディレクトリ競合とDNSタイムアウト**
     - **原因**: 独自の匿名ボリュームによる `node_modules` フォルダの先行生成と、再びOS層のDNSタイムアウト（`ENOTFOUND registry.npmjs.org`）が発生。
     - **修正アクション**: `docker compose` のビルドフェーズを介さず、ピュアな `docker run` でホストネットワーク（`--network host`）を強制指定して `create-next-app` を実行。これによりNext.jsの全てのソースコードの生成に成功した。

  3. **【改善】docker-compose.yml の配置場所の最適化**
     - **ユーザーからの指摘**: `-f docker/docker-compose.yml` の指定が毎回必要になるのは面倒であるため、直接 `docker compose up` で起動できないか。
     - **修正アクション**: 非常に真っ当で実用的な指摘。開発者体験（DX）向上のため、`docker-compose.yml` を `docker/` ディレクトリからプロジェクトのルート (`/) に移動させ、内部のビルドコンテキストパス等を修正した。同時に `DESIGN.md` のディレクトリ構成図も更新した。

---

### Phase 5: UI/UX 刷新およびインタラクティブ演出の強化 の進捗
  - **方針転換とクリーンアップ**: ポートフォリオの独自性を追求するため、外部デバイス依存の AR/XR 機能および 3D 表現（Three.js）を廃止。関連するコード (`HeroScene`, `ARButton` 等) を完全に物理削除し、2D ウェイトのリッチな UI 刷新へと舵を切った。
  - **基盤デザインの再構築**: 3D モデルに代わって、CSS による「オーロラグラデーション背景」と「ノイズテクスチャ」をヒーローセクションに導入。3D の奥行き感ではなく、レイヤー構造と透明度による「デジタルな奥行き」を追求。
  - **仕様の再定義**: 3D 実装タスクを除外し、Framer Motion を用いた詳細なマイクロインタラクションの実装を主軸に据えた [UI_REFINEMENT_SPEC.md](file:///home/dice/programs/my_portfolio/docs/UI_REFINEMENT_SPEC.md) を策定。
  - **トップページのリセット**: 3D ロジックへの依存を断ち切り、ピュアな React コンポーネントとして Hero セクションを再構築。次ステップでアニメーションとグラデーションの強化を行う準備を完了。

---

### Phase 6: Terminal Mono x Simulation 3D の統合適用 の進捗
  - **方針の定義と確認**: ユーザーの要望である「Glass Dark」「Terminal Mono (ターミナル風美学)」「Simulation 3D (奥行きと透け感)」を組み合わせた新UI仕様書を策定。SVGアイコンデータの修正に伴い、`dice.svg` のページ内統合を含めた改修を実行。
  - **`globals.css` の拡張**: `.glass-panel` クラスを新設。`backdrop-blur-16px` と `box-shadow` を駆使し、深い黒とガラスが重なる特有の「透け感・反射」を共通CSSとして定義した。
  - **トップページの3Dパララックス演出**: `page.tsx` に `framer-motion` の `useScroll` と `useTransform` を導入。スクロールに連動して奥のグリッドや発光球体（Lime Green / Cyan）がゆっくり移動するパララックス（視差）効果を実装し、疑似的な3D空間・奥行きを演出した。
  - **アイコン (dice.svg) の完全統合**:
    1. **Favicon**: `layout.tsx` の `metadata.icons` に追加し、ブラウザタブでサイコロが表示されるよう構成。
    2. **ヘッダー**: `Header.tsx` の左上にあるターミナルアイコンを `dice.svg` に差し替え、ブランドとしての統一感を向上。
    3. **Heroセクション & 自己紹介パネル**: `page.tsx` 内の特大タイトル (DICE ARCHIVE) の直後や、Identificationパネルのアバター箇所にアイコンを配置し、アイデンティティを確立。
  - **制作物タイルのリファイン**: 基本のレイアウトを維持しつつ、親コンテナを先述の `.glass-panel` に変更。ホバー時にライムグリーンに発光し、手前に浮き上がる（Z軸移動）エフェクトを適用し、Glass Dark空間との融合を果たした。

---

### Phase 7: データベース自動復元・シード管理の整備およびクリーンアップ の進捗
* **ステータス**: 完了
* **作業内容**:
  - **DB復元トラブルシュートと原因分析**: データベース喪失時の書き込み権限エラー（Docker root権限問題）およびパス相違（コンテナ内 `/app` 階層ズレ）の原因分析と評価を実施。
  - **Goネイティブでの自動シード機能の実装**: 外部Python環境に依存せず、Goバックエンド起動時に `001_init.sql` によるスキーマ適用とシードデータの全自動投入（`repository.SeedData()`）を行うアーキテクチャへと刷新。
  - **シード用データの `backend/seeds/` ディレクトリ一元管理**:
    - `backend/seeds/` フォルダを新設し、Markdown（`works_unified.md`）と各種JSONデータ（`users.json`, `about.json`, `skills.json`, `timeline.json`）を統合配置。
    - ハードコーディングされていた初期データ（管理者公開鍵・スキル設定等）を排除し、JSONファイル参照へリファクタリング。
  - **経歴（Timeline）データの完全整備**:
    - 学歴、部活動（HxS副部長）、KC3運営、インターン（ゆめみ/Sky）、技育博（サイバーエージェント賞）などの全11項目の経歴情報を `backend/seeds/timeline.json` として構造化し、画面およびDBへの自動初期化を実装完了。
  - **管理者 Ed25519 鍵ペアの更新**: ユーザーが生成した新 Public Key（`tLn/Pjooba3IOnYxkPq6Uz9fX8AS9YMTvmSIZwfL1pA=`）を `users.json` に適用し、DBへの反映を完了。
  - **不要・旧世代ファイルのクリーンアップ**:
    - ルート直下の重複・過去データファイル（`apply_migration_002.py`, `works_unified.md`, `blashup data.md`, `data.md`, `rowdata.md`）および旧Python同期スクリプト群（`sync_unified_works.py` 等）を一括削除し、保守しやすいディレクトリ構造に整理完了。

---

### Phase 8: パフォーマンス最適化 (ISR / SSG化) の進捗
* **ステータス**: 完了
* **作業内容**:
  - **`DYNAMIC_SERVER_USAGE` の解消とISR化**: 
    - `page.tsx`, `works/[id]/page.tsx`, `works/post-detail-placeholder/[id]/page.tsx` において、`cache: 'no-store'`（アクセスのたびに動的SSR描画を強制する設定）を削除。
    - `next: { revalidate: 60 }`（60秒間隔のISRキャッシュ）へと最適化。
  - **表示速度およびサーバー負荷の改善**:
    - これまでアクセスごとに発生していた Node.js のHTML再生成および Go API / SQLite へのリクエストをカットし、静的キャッシュから即座に表示される爆速レスポンスを実現。
    - N100 Mini PC の CPU/メモリリソースの消費量を劇的に削減。
  - **コンテナ起動順序の制御 (Healthcheck)**:
    - 静的ページ生成（`next build`）実行時の API 接続エラー（`ECONNREFUSED`）を防ぐため、`docker-compose.yml` 内の `backend` サービスに `/api/health` を監視する `healthcheck` を追加。
    - `wget` のデフォルト (`--spider` による HEAD リクエスト) が Gin の `GET` 限定ルーティングで 404 となっていた原因を分析し、`GET` リクエスト (`-O /dev/null`) を送信するコマンドへ修正完了。
    - `frontend` の `depends_on` に `condition: service_healthy` を設定し、Go API サーバーが起動完了するまでフロントエンドのビルドを待機させる依存関係を構成。
  - **Air 設定のモダン化**:
    - `backend/.air.toml` 内の非推奨パラメータ `bin` を `entrypoint` 形式へ更新し、起動ログの警告を解消。
  - **経歴（Timeline）の期間表記対応 (A案)**:
    - シードデータ `backend/seeds/timeline.json` の `event_date` を単発年月から期間表記（例: `2023.04 - 2027.03` や `2025.01 - Present`）へ更新。
    - `frontend/src/app/HomeClient.tsx` の日付レンダリング部を直接表示に最適化。

---

### [2026-10-17] トップの文言を整える（リデザイン後）
* **ステータス**: 完了（PR #7 をマージ）
* **作業内容**:
  - トップの紹介文を「ハッカソンでPLを務めつつ、イベント運営や機械学習の研究にも取り組んでいる学生エンジニアです。」に変更（`frontend/src/content/profile.ts`）。検索結果用の説明文（`layout.tsx`）も同じ方向に合わせた。
  - AI チャットパネル下部の「今日の残り N 回」の表示をやめた。回数制限そのもの（1 日 400 回、IP ごとの上限）はバックエンドで引き続き効く。
  - 連絡先の「お仕事やインターンのご相談は」を「ご連絡は」に変更。
  - （同日 追加）紹介文にコンピュータ部の副部長を足した。
  - スキルをヒアリングと作品の技術スタックから書き直した（言語 / Web / 機械学習・画像処理 / インフラ・DB / そのほか の 5 分類、熟練度の % はもともと画面に出ていないので外した）。
  - 自己紹介（`backend/seeds/about.json`）の下書きを入れた。研究（ViT-Core の精度・速度改善、論理異常）、PL・技育博の受賞、HxS 副部長、KC3 運営を含む。AI チャットもこの文を資料として使う。
  - （同日 追加）PL の文を「最近はチーム開発ではチームリーダーを引き受けることが多く」に直した。dice さんの claude.ai のメモリから書き出してもらった内容をもとに、スキル（Bash、Tailscale、GitHub Actions、Raspberry Pi、Claude Code など）と自己紹介（エッジデバイス向けの研究、yorimichi のリーダー、自宅サーバーでのセルフホスト、部内 LT 会）を足した。機械学習は実装経験を誇張しない方針。研究ライブラリは「まだ特にない」ので載せない。
* **次にやること**:

---

### [2026-10-17] CLI パネルを本物の CLI に近づける
* **ステータス**: 完了（PR #9 をマージ）
* **作業内容**:
  - コマンドをスラッシュコマンドにした（`/help` `/whoami` `/works` `/open <n>` `/awards` `/skills` `/clear` `/exit`）。`/` で始まらない入力は AI への質問。`help` だけは `/` なしでも動く。
  - `/` を打つと入力欄の上にコマンドの候補が出る。↑↓ で選び、Tab で補完、Enter で実行、Esc で候補だけ閉じる。
  - パネル左端のつまみをドラッグすると横幅が変わる（PC のみ、360px〜画面の 70%）。幅はブラウザに覚え、ダブルクリックで元に戻す。← → キーでも変えられる。
  - パネル左上のアイコンをドット絵にした。候補は `frontend/src/components/cli/sprites.json` に並べてあり（型と読み込みは `sprites.ts`）、ページを開くたびにランダムで 1 つ選ぶ。いまの候補は dice の愛車 Kawasaki Ninja 400 だけ。試作したヘルメットとサイコロのキャラは `frontend/src/components/cli/sprites-unused.json` に残してあり、どこからも読み込んでいない。AI が考え中のあいだはフレームが切り替わって動く（バイクはホイールが回る）。
  - 新しい案は `sprites.json` に 1 件足すだけで候補に入る。JSON は import で読み込むのでビルド時に取り込まれ、通信は増えない（1 文字 = 1 ドット、`.` は透明、色は palette で決める）。
  - 使われていなかった Next.js 初期の `app/favicon.ico`（三角形）を消し、ファビコンを `dice.svg` に一本化した。
  - 作品・受賞・スキルの一覧を、全角文字の幅に頼らず崩れない書き方にした。
* **次にやること**:
  - dice さんと、ほかに再現する CLI の要素（回答を少しずつ表示する、考え中の表示、@ で作品を指定する など）を決める。
  - アイコンの案を増やすときは `sprites.json` に足す。

---

### [2026-10-17] 上のメニューからなめらかにスクロールする
* **ステータス**: 完了（PR #10 をマージ）
* **作業内容**:
  - 上のメニュー（作品・経歴・スキル・連絡先）を押すと、その場所まで一瞬で飛ぶのではなく、なめらかにスクロールするようにした（`globals.css` の `scroll-behavior: smooth`）。
  - OS で「視差効果を減らす」などを有効にしている人には、これまでどおり一瞬で移動する。
  - 作品ページなど別のページへの移動ではスクロールのアニメーションを挟まない（`layout.tsx` の `data-scroll-behavior="smooth"`。Next.js 16 の仕組み）。

---

### [2026-10-17] スキル一覧の添削
* **ステータス**: 完了（PR #12 をマージ）
* **作業内容**:
  - dice さんの添削どおり、Kotlin、Bash、React、Tailwind CSS、YOLO、Notion API、Gemini API をスキル一覧から外した（`backend/seeds/skills.json`）。
  - 「Proxmox VE / LXC」を「Proxmox」に、「Arduino / M5Stack」を「M5Stack」にした。空になった分類はない。
  - 作品ページの技術スタックはその作品で使ったものなので、そのまま残している。

---

### [2026-10-17] 本番の起動方法とフロントエンドのテスト
* **ステータス**: PR 作成済み（dice さんの確認待ち）
* **作業内容**:
  - 本番用の `docker-compose.yml` をビルド済みイメージで動かす形にした。frontend は `next build` をイメージを作るときに 1 回だけ行い（`output: "standalone"`）、backend は Go のバイナリ 1 つで動く（air を使わない）。クラウドで試したところ、ビルド済みなら `docker compose up -d` から 6 秒で表示できた。
  - 作品などのファイル（`backend/seeds`）はイメージに焼かずにマウントしているので、今までどおり `git pull` だけで 30 秒以内に反映される（クラウドで 15 秒で反映されるのを確認）。DB は以前と同じ `backend/data/` に残る。
  - 開発用（ホットリロード）は `docker-compose.dev.yml` に分けた（`docker compose -f docker-compose.dev.yml up`）。
  - トップのページをビルド時ではなくアクセス時に作るようにした（`layout.tsx` の `connection()`）。イメージはバックエンドの無い場所でビルドするので、ビルド時に作ると中身が空のページが配られるため。API の結果は 60 秒キャッシュするのは変わらない。
  - backend の healthcheck は wget の代わりに `server healthcheck` を使う。
  - 手順は `docs/deploy.md`。
  - フロントエンドのテストを足した。Vitest で作品説明の分解（`portfolio.ts`）と CLI のコマンド（`commands.ts`）、Playwright でトップ・作品ページ・CLI パネルの操作と、axe による文字のコントラスト（4.5:1）の確認。PC とスマホの 2 画面で動かす。CI で毎回走る。本番イメージのビルドも CI で確かめる。
  - （2026-12-06 追加）main を取り込み、`AGENTS.md` は main の新しい版をそのまま使った（このファイルは指示なしに編集しない決まりのため。テストのコマンドの追記は提案として残す）。

---

### [2026-12-06] main へのマージで本番に自動反映する（CD）
* **ステータス**: PR #17 に追加（dice さんの確認待ち。サーバーへの設定はまだ）
* **作業内容**:
  - 方法の選択（cron / self-hosted runner / Watchtower）に答えが無かったので、おすすめの cron にした。常駐するプログラムも GitHub のトークンも増えず、サーバーに足すのは `/etc/cron.d/portfolio-deploy` の 1 ファイルだけ。
  - `scripts/deploy.sh` を足した。5 分おきに main を確かめ、そのコミットの CI がすべて成功しているときだけ `git merge --ff-only` で取り込む。コードが変わったときだけ `docker compose up -d --build` で作り直し、`backend/seeds/` や文書だけなら取り込むだけ。作り直しに失敗しても古いコンテナは動き続け、同じコミットで作り直しを繰り返さない。記録は `.deploy/deploy.log`（git 管理外）。
  - `scripts/deploy_test.sh` で、偽の origin・偽の GitHub API・偽の docker compose を使って 8 通りの動き（初回、変更なし、seeds だけ、CI 実行中、CI 未開始、CI 失敗、作り直しの失敗と --force、fast-forward できない）を確かめる。CI でも shellcheck と一緒に走る。
  - 入れ方・確認・やめ方は `docs/deploy.md` の「自動反映（CD）」。
* **次にやること**:
  - dice さんが public-appserver で「入れる前の確認」の 3 つを確かめ、PR のマージ後に cron を入れる。

---

## 残りのタスク（2026-10-17 洗い出し）

話題ごとに別のスレッドと PR で進める（軽量化と整理: 1〜3 / SEO と共有画像: 6・9・10 / 作品の見せ方: 5・7・8 / CLI 追加機能: 14。4 は dice さんが確認する）。終わったら上に作業ログを足し、ここから消す。

### A. すぐやりたい（不具合・運用の穴）
1. **ファビコン `dice.svg` が約 10MB**。初回表示でタブのアイコンのために 10MB を読み込む。小さい SVG / PNG に作り直す。
2. **使っていないファイルの整理**。毎日の DB バックアップ（`.github/workflows/backup.yml`。self-hosted runner 前提で中身はダミー。DB は `backend/seeds/` から作り直せるので不要）、`docs/DATABASE_RECOVERY_SPEC.md` と `backend/scripts/inspect_db.py`（削除済みの users テーブルや管理者鍵の話が残っている）、`frontend/public/` の Next.js 初期の SVG 5 つ。
3. **README が古い**。ガラスモーフィズム・Framer Motion・Shadcn・公開鍵暗号など今は無いものを紹介していて、AI チャットや CLI パネルの説明が無い。clone の URL も仮のまま。
4. **ノートだけに書いてある内容を AI チャットに聞く確認**（public-appserver で PR #6 以降の frontend を再デプロイしてから）。

### B. 就活向けの中身
5. **作品のスクリーンショット・デモ動画**。`image_url` の欄はあるが、どの作品にも画像が無く、画面にも出していない。上位の作品から画像を入れて一覧と詳細に出す。
6. **SNS で共有したときの画像（OG 画像）**。`summary_large_image` を指定しているのに画像が無い。Next.js の `opengraph-image` で作る。
7. **作品の並びと絞り込み**。20 件が同じ重みで並ぶので、代表作 3〜4 件を目立たせる、技術で絞り込む など。
8. GitHub が「未記載」の作品 2 件の扱い（説明を足すか、載せないか）。

### C. 品質（SEO・速さ・保守）
9. `sitemap.xml` と `robots.txt` を Next.js の `sitemap.ts` / `robots.ts` で出す。
10. `middleware.ts` は Next.js 16 で `proxy.ts` に名前が変わった（今は全リクエストのログを出すだけ）。移すか消す。

### D. CLI パネルの追加機能（アイデア）
14. 回答を少しずつ表示する（ストリーミング）、✻ の考え中表示、`@作品名` で作品を指定、`/open` の Tab 補完、Ctrl+L / Ctrl+C、履歴の保存、Shift+Enter で改行。

