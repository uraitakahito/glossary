# OpenMetadata を立てる

> **この頁は、前の道具の記録。**2027-01 に、用語集の正本を glossary-server に切り替えた（[この本の頭](index.md)）。OpenMetadata は、止めて片付けるまで残してあるだけで、用語は読まない・直さない。メンバーに渡していた MCP の宣言（`openmetadata`・`openmetadata-write`）は外した（設定には、書く道具を止める・秘密の file を守る、の守りだけが残る）。下の文のうち、MCP の読む口・書く口と、用語を直す手順は、切り替えの前の形。OpenMetadata を片付ける時に、この頁も消す。

用語集の前の道具 OpenMetadata を、手元の Mac の container で立てる。**立てる・止める・版を上げるのは DevOps Engineer メンバー**（環境 `openmetadata`。手続きは「TPM に相談」）。起こす前に、負荷（load 50 の線）を TPM メンバーに相談する。

立てる前に、ai の config の folders に `../glossary` が在るか（`roster start` に宣言の警告が出ないか）を見る。folders に無いうちは、この repo の環境の宣言を guard が読まず、止めない。

2026-12-05 に DevOps Engineer メンバーが下の命令で立て、門を通した（t-4c67 の段 B）。

## 構え

版は OpenMetadata 2.1.1（どの image も arm64 あり）。

| container | image | 役 | memory（`-m`）・CPU |
|---|---|---|---|
| `openmetadata-db.box` | `docker.io/openmetadata/db:2.1.1`（MySQL） | 用語と版・承認の Task。volume `openmetadata-db-data-v1` | 1 GiB・2 |
| `openmetadata-search.box` | `docker.elastic.co/elasticsearch/elasticsearch:9.3.0`（heap 1 GB） | 画面の検索と一覧。volume `openmetadata-search-data-v1` | 2 GiB・2 |
| `openmetadata-migrate.box` | `docker.io/openmetadata/server:2.1.1` の `openmetadata-ops.sh migrate` | DB の表を合わせる。起こすたびに 1 度流れて終わる | 1.5 GiB・2 |
| `openmetadata.box` | `docker.io/openmetadata/server:2.1.1`（heap 1 GB） | 画面と API。`127.0.0.1:8808` → 中の `8585` | 2 GiB・2 |

- network は Apple の `container` の既定の `default`（ほかのサービスの container と同じ）。外（127.0.0.1）に出すのは server の口だけ。DB と検索 engine は `-p` で出さないので、host と LAN には出ない（default にいるほかの container からは届く）。名（`openmetadata-db.box` など）は default の DNS（番地は default の gateway。domain `box`）で引ける。gateway の番地は、container の system を起こし直すと替わりうる（`192.168.64.1` だったのが、2026-12-13 から `192.168.66.1`）ので、`container network inspect default` の `ipv4Gateway` で見る。
- 初めは自前の network `openmetadata` に置いたが、2026-12-05 14:55 JST ごろ、その host の側の bridge（`192.168.68.1`）が消え、server が DB の名を引けなくなった（台帳 #993。消えた訳は分からない）。default の container は無事だったので、同じ日に default へ移した。
- Airflow（ingestion）は外す: `PIPELINE_SERVICE_CLIENT_ENABLED=false`。用語集と承認の Task は、Airflow 無しで動く（下の「門」）。server の log に `PipelineServiceClient is required for DefaultLogStorage` の ERROR が出るが、ingestion を使わないので害は無い。
- Apple の `container` に compose は無いので、公式の `docker/docker-compose-quickstart/docker-compose.yml`（tag `2.1.1-release`）を、container ごとの `container run` に書き直した。
- OpenMetadata の image は Docker Hub（`docker.io/openmetadata/...`）から取る。公式の compose の `docker.getcollate.io/...` は、Apple の `container` が「別の domain の認可 server」として断る（`refusing insecure credential exchange`）。

## 秘密の置き場

どれも repo の外の `~/.config/glossary/`（folder は mode 700・file は 600）に置く。docs・命令の例・ページ・PR・メッセージには値を書かない。

| file | 中身 | 使う所 |
|---|---|---|
| `jwt/private_key.der`・`jwt/public_key.der` | JWT の署名の鍵（自分で作った RSA 2048） | server と migrate に読むだけで mount（`/etc/om-jwt`） |
| `openmetadata.env` | `FERNET_KEY`・`JWT_KEY_ID`（公式の既定の値から替えた） | server と migrate の `--env-file` |
| `openmetadata-db.env` | `MYSQL_ROOT_PASSWORD` | DB の `--env-file` |
| `openmetadata-admin-password` | 替えた admin の password | 管理の API・画面 |
| `openmetadata-ceo-password` | HUMAN の利用者 `ceo` の password | 画面で承認する |
| `openmetadata-pm-password` | 前の reviewer の利用者 `pm` の password | 承認の履歴を見る時だけ |
| `openmetadata-writer-password` | 書く利用者 `glossary-writer` の password | 用語を移す・足す時だけ |
| `openmetadata-reader-token` | 読むだけの bot `glossary-reader` の JWT | MCP の読む口（`bin/om-mcp-headers`）。断片の書き出し（`bin/export`）は、glossary-server の読む口を読むので使わない |

server が DB に入る利用者（`openmetadata_user`）の password は、image の既定のままにした（DB は `-p` で出さず、host にも LAN にも出ないため）。替える時は `openmetadata.env` に `DB_USER_PASSWORD` を足し、DB の側の利用者の password も同じに替える。

鍵の作り方（初めの 1 度。`~/.config/glossary/jwt` で）:

```sh
openssl genrsa -out key.pem 2048
openssl pkcs8 -topk8 -inform PEM -outform DER -in key.pem -out private_key.der -nocrypt
openssl rsa -in key.pem -pubout -outform DER -out public_key.der
rm key.pem
chmod 600 private_key.der public_key.der
```

## 起こす

guard の宣言に当たる命令は `roster infra run openmetadata -- <命令>` で打つ。image の pull と migrate の間は、ほかの重い物を入れない。

```sh
# 初めの 1 度
container image pull --platform linux/arm64 docker.io/openmetadata/db:2.1.1
container image pull --platform linux/arm64 docker.elastic.co/elasticsearch/elasticsearch:9.3.0
container image pull --platform linux/arm64 docker.io/openmetadata/server:2.1.1
container volume create openmetadata-db-data-v1
container volume create openmetadata-search-data-v1
# elasticsearch は uid 1000 で動くので、volume の持ち主を替える（しないと failed to obtain node locks で落ちる）
container run --rm -v openmetadata-search-data-v1:/d docker.io/library/alpine:3.20 chown 1000:0 /d

# DB と検索 engine
container run -d --name openmetadata-db.box \
  -v openmetadata-db-data-v1:/var/lib/mysql \
  --env-file ~/.config/glossary/openmetadata-db.env \
  -m 1G -c 2 docker.io/openmetadata/db:2.1.1 --sort_buffer_size=10M
container run -d --name openmetadata-search.box \
  -v openmetadata-search-data-v1:/usr/share/elasticsearch/data \
  -m 2G -c 2 -e discovery.type=single-node -e "ES_JAVA_OPTS=-Xms1024m -Xmx1024m" -e xpack.security.enabled=false \
  docker.elastic.co/elasticsearch/elasticsearch:9.3.0
```

DB が `openmetadata_db` を開け、検索 engine の `_cluster/health` が green か yellow になってから（初めは 15 秒ほど）、migrate と server:

```sh
container exec openmetadata-search.box curl -s localhost:9200/_cluster/health

# migrate（流れて終わる。2 度目からは container delete openmetadata-migrate.box してから）
container run --name openmetadata-migrate.box -m 1536M -c 2 \
  --env-file ~/.config/glossary/openmetadata.env \
  -v ~/.config/glossary/jwt:/etc/om-jwt:ro \
  -e DB_HOST=openmetadata-db.box -e ELASTICSEARCH_HOST=openmetadata-search.box \
  -e PIPELINE_SERVICE_CLIENT_ENABLED=false \
  -e RSA_PUBLIC_KEY_FILE_PATH=/etc/om-jwt/public_key.der -e RSA_PRIVATE_KEY_FILE_PATH=/etc/om-jwt/private_key.der \
  -e "OPENMETADATA_HEAP_OPTS=-Xmx1G -Xms1G" \
  docker.io/openmetadata/server:2.1.1 ./bootstrap/openmetadata-ops.sh migrate

# server
container run -d --name openmetadata.box -p 127.0.0.1:8808:8585 -m 2G -c 2 \
  --env-file ~/.config/glossary/openmetadata.env \
  -v ~/.config/glossary/jwt:/etc/om-jwt:ro \
  -e DB_HOST=openmetadata-db.box -e ELASTICSEARCH_HOST=openmetadata-search.box \
  -e PIPELINE_SERVICE_CLIENT_ENABLED=false \
  -e RSA_PUBLIC_KEY_FILE_PATH=/etc/om-jwt/public_key.der -e RSA_PRIVATE_KEY_FILE_PATH=/etc/om-jwt/private_key.der \
  -e "OPENMETADATA_HEAP_OPTS=-Xmx1G -Xms1G" \
  docker.io/openmetadata/server:2.1.1
```

roster の guard に通す時は、`-v` の左に `~` でなく絶対の path を書く（guard は値を変数や `$(...)` で書くと断る）。

> [!WARNING]
> `-p` には必ず `127.0.0.1:` を書く。`-p 8808:8585` と書くと LAN に開く。

migrate の log の終わりに `Migration Run finished for Version: 2.1.1` と `WorkFlow Completed` が出る。`GlossaryTermApprovalWorkflow not found or error updating` の行は、初めて流した時に出るが、害は無い（承認の workflow は server が起きる時に置く）。

## 確かめる

1. `container list` で `openmetadata.box`・`openmetadata-db.box`・`openmetadata-search.box` が running（`openmetadata-migrate.box` は stopped で終わっている）。3 つが動いていて画面が答えるかは、`roster setup --check` の「通った: openmetadata（…）」でも分かる。
2. `curl -s http://127.0.0.1:8808/api/v1/system/version` が `{"version":"2.1.1",…}` を返す（起きるまで 20 秒ほど）。
3. `lsof -nP -iTCP:8808 -sTCP:LISTEN` が `127.0.0.1:8808` だけを出す（`*:` で始まる行があれば LAN に開いている）。DB（3306）と検索（9200）は host に出ていない。
4. `curl -s http://127.0.0.1:8808/api/v1/system/config/jwks` の鍵（`n`）が、`~/.config/glossary/jwt/public_key.der` の modulus と同じ（公式の鍵のままでない）。
5. 既定の `admin` の password で login すると 401。

2026-12-05 の結果: 1〜5 はみな通った。

## 利用者と bot

| 名 | email（login に使う） | 種類 | 役 | 使う所 |
|---|---|---|---|---|
| `admin` | `admin@open-metadata.org` | 利用者 | 管理 | 立てる・利用者を作る。password は替えた |
| `ceo` | `ceo@open-metadata.org` | 利用者（HUMAN） | `DataConsumer` | 用語集の reviewer。画面の Task で承認する |
| `pm` | `pm@open-metadata.org` | 利用者（前の役職名 Product Manager） | `DataConsumer` | 前の reviewer。承認の履歴（2026-12-25 まで）が、この名で残る。消さない |
| `glossary-writer` | `glossary-writer@open-metadata.org` | **利用者（bot でない）** | `GlossaryWriter`（自前の役。policy `GlossaryWriterPolicy`: `glossaryTerm` に Create・EditDescription・EditDisplayName、`glossary`・`glossaryTerm` に ViewAll。2026-12-05 に EditAll から絞った） | 用語を移す・足す・直す時だけ（戻した間。メンバーは MCP の書く口 `openmetadata-write` でも直す） |
| `glossary-reader` | `glossary-reader@open-metadata.org`（bot なので login しない。token で読む） | bot | `GlossaryReader`（自前の役。policy `GlossaryReaderPolicy`: `glossary`・`glossaryTerm` に ViewAll だけ） | 断片の書き出し・MCP。token は期限なし。読むと 200、書くと 403 |

login は `POST /api/v1/users/login` に `{"email": "<上の email>", "password": "<password を base64 にした物>"}` を送る。password を生のまま送ると 400 になる。`~/.config/glossary/` の password の file は終わりに改行があるので、落としてから base64 にする（改行ごと base64 にすると 401 になる）。書く利用者が無効の間（soft delete）も 401 になる。

> [!WARNING]
> **読む bot に `DataConsumer` も `DefaultBotRole` も付けない。**どちらも方針 `DataConsumerPolicy` を含み、その `DataConsumerPolicy-EditRule` が、どの資源（`All`）にも EditDescription・EditTags・EditGlossaryTerms・EditTier を許す。`DefaultBotRole` は bot を作ると既定で付く。初めは読む bot に `DataConsumer` と `DefaultBotRole` を付けていて、読む token で承認済みの項の説明を直せた（台帳 #1022。bot の直しは承認に回らないので、PM の承認を通らずに正本が替わりうる）。2026-12-05 に役を `GlossaryReader` だけにした。確かめは次の 3 つ:
> - 権限: 読む bot の token で `GET /api/v1/permissions/glossaryTerm/name/castlist.api-request` を読み、許されるのが ViewAll・ViewBasic・ViewCustomFields だけ。
> - 読む: 項の GET が 200。
> - 書く: 同じ文での説明の PATCH・無い項への PATCH・項の POST が、みな 403。
>
> そのとき項の版の履歴（`/api/v1/glossaryTerms/<id>/versions` の `updatedBy`）も見た。直したのは `glossary-writer` と `pm` だけで、読む bot の直しは無かった。

### 読む bot の役と方針を作る

読む bot を作り直した時・新しい OpenMetadata を立てた時に、admin の token で打つ（login は `POST /api/v1/users/login`。password は base64）。

```sh
API=http://127.0.0.1:8808/api/v1
AUTH="Authorization: Bearer $ADMIN_TOKEN"
# 1. 方針: 用語集と用語集の項を読むだけ
curl -s -X POST -H "$AUTH" -H 'Content-Type: application/json' $API/policies -d '{
  "name": "GlossaryReaderPolicy",
  "description": "用語集と用語集の項を読むだけ（読む bot 用）",
  "rules": [{"name": "GlossaryReaderRule", "resources": ["glossary", "glossaryTerm"], "operations": ["ViewAll"], "effect": "allow"}]
}'
# 2. 役
curl -s -X POST -H "$AUTH" -H 'Content-Type: application/json' $API/roles -d '{
  "name": "GlossaryReader", "description": "用語集を読むだけの役（読む bot）", "policies": ["GlossaryReaderPolicy"]
}'
# 3. 読む bot の役を GlossaryReader だけにする（DataConsumer と DefaultBotRole を外す）
BOT_ID=$(curl -s -H "$AUTH" $API/users/name/glossary-reader | jq -r .id)
ROLE_ID=$(curl -s -H "$AUTH" $API/roles/name/GlossaryReader | jq -r .id)
curl -s -X PATCH -H "$AUTH" -H 'Content-Type: application/json-patch+json' $API/users/$BOT_ID \
  -d "[{\"op\":\"replace\",\"path\":\"/roles\",\"value\":[{\"id\":\"$ROLE_ID\",\"type\":\"role\"}]}]"
# 4. 確かめ（読む bot の token で）: View 系 3 つだけが出る
curl -s -H "Authorization: Bearer $READER_TOKEN" $API/permissions/glossaryTerm/name/castlist.api-request \
  | jq -r '.permissions[] | select(.access=="allow") | .operation'
```

読む bot を新しく作る時は、`authenticationMechanism` の `JWT`（`JWTTokenExpiry: Unlimited`）で利用者を作り、`PUT /api/v1/bots` で bot にする。token は `GET /api/v1/users/auth-mechanism/<id>` の `config.JWTToken` を `~/.config/glossary/openmetadata-reader-token`（600）に書く。作ると `DefaultBotRole` が付くので、続けて上の 3 をする。

> [!IMPORTANT]
> **bot が作った・直した項では、承認の workflow（`GlossaryTermApprovalWorkflow`）が起きない。**項は Draft のままで、reviewer に Task が届かない（server の log に `glossaryTerm-entityCreated` の合図が出ない）。だから書く側は bot でなく、bot でない利用者 `glossary-writer` にした（同じ役で作った項は In Review になる）。bot に書かせ直さない。

### 書く利用者を無効にする・戻す

`glossary-writer` は、**使わない間は無効にしておく**（2026-12-05 の HUMAN の決め。t-w78y の confirm-4 の後に聞き直した）。用語を直す課題のメンバーが【ask-devops】で頼み、直し終えたら無効に戻す。無効は soft delete で、login が 401 になる。次に要る時に戻す（password は同じ）。メンバーの MCP の書く口（`openmetadata-write`。[メンバーが MCP で用語を読む](mcp.md)）も、戻した間だけつながる。無効にすると前の PAT は効かなくなる（戻しても 401 のまま）が、`bin/om-mcp-write-headers` は、OpenMetadata が手元の PAT を断れば作り直すので、戻した後の 1 度目のつなぎから通る（2026-12-10 の t-zpjz・t-2gjz では、断られた PAT を期限まで返し続け、`/mcp` のつなぎ直しを 2 度頼んだ。t-kvkh で直した）。

> [!WARNING]
> **戻した間は、書く利用者で承認を飛ばせる道が 1 つ残る。**項を作る時の中身に reviewers に自分を書くと、承認の workflow が項をすぐ Approved にする（作った人が reviewer なので自分で承認した扱い。役を絞っても、作る権限は reviewers の欄を見ない。2026-12-05。台帳 #1052）。だから MCP の書く口では項を作る `create_entity` を止め、戻す間はできるだけ短くする。REST で項を作る時は reviewers を書かない。workflow でこの自動の承認を外せるかは、別の課題で調べる。

```sh
# admin の token で（login は POST /api/v1/users/login。password は base64）
curl -s -H "Authorization: Bearer $ADMIN_TOKEN" http://127.0.0.1:8808/api/v1/users/name/glossary-writer   # id を見る
curl -s -X DELETE -H "Authorization: Bearer $ADMIN_TOKEN" http://127.0.0.1:8808/api/v1/users/<id>         # 無効にする
curl -s -X PUT -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d '{"id":"<id>"}' http://127.0.0.1:8808/api/v1/users/restore                                          # 戻す
```

2026-12-05 に、無効で login が 401・戻すと 200 になるのを確かめた。

### 項を消す・戻す

名を替えた・要らなくなった項は、admin の token で 1 つずつ消す（書く利用者 `glossary-writer` の役は消す操作を持たない）。**消すのは戻せる消し方（soft delete）だけ**にし、`hardDelete=true` は使わない。消した項は一覧と名での GET から消え、次の `bin/export` が断片を消す（[用語を書き出す](terms.md)）。

消す前に、ほかの項の説明・関係から、その項へのリンク（`/glossary/<用語集>.<name>`）が無いのを見る（在れば、先にその項を直して承認を通す）。項の JSON の全部を控えの file に写しておく。

```sh
# admin の token で（login は POST /api/v1/users/login。password は base64）
curl -s -H "Authorization: Bearer $ADMIN_TOKEN" http://127.0.0.1:8808/api/v1/glossaryTerms/name/<用語集>.<name>   # id を見る
curl -s -X DELETE -H "Authorization: Bearer $ADMIN_TOKEN" \
  'http://127.0.0.1:8808/api/v1/glossaryTerms/<id>?hardDelete=false&recursive=false'                       # 消す（戻せる）
curl -s -X PUT -H "Authorization: Bearer $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d '{"id":"<id>"}' http://127.0.0.1:8808/api/v1/glossaryTerms/restore                                    # 戻す
```

- 消した項は、名での GET が 404 になり、`?include=deleted` を付けると `"deleted": true` で引ける（状態と版は消す前のまま）。2026-12-25 に、AI-110 で消した `apps.pagetray`（message-records に名を替えた前の項）で、読む bot の token で確かめた。
- 戻す命令（`PUT /api/v1/glossaryTerms/restore`）は、OpenMetadata 2.1.1 の API の定義（`/swagger.json` の「Restore a soft deleted glossary term」。中身は `id` だけ）で確かめた。戻したことはまだ無い。

### 承認の Task を読む

承認の Task（項の承認待ち）は `GET /api/v1/tasks` で読む（`aboutEntity=<用語集>.<name>`・`statusGroup=open` などで絞れる。承認は下の「初めの確かめ（門）」の 3 の `POST /api/v1/tasks/<id>/resolve`）。2.1.1 の API に `/api/v1/feed` は無く、`feed?type=Task` は 404 になる。読む bot の token では、Task は読めない（403。役が用語集と項だけを読む）ので、`ceo` か admin で読む。2026-12-25 に API の定義と、読む bot の 403・`feed` の 404 を確かめた。

## 初めの確かめ（門）

2026-12-05 の結果:

1. 用語集 `gate-check`（門の確かめ）を作り、reviewer を `pm` にした。→ 通った。
2. 書く利用者 `glossary-writer` で項 `gate-term-writer` を作った。→ 25 秒ほどで In Review になり、`pm` に承認の Task が届いた。
   - 初めは書く bot で作ったが、Draft のままだった（上の IMPORTANT）。
3. `pm` が Task を承認した（API の `POST /api/v1/tasks/<id>/resolve` に `{"resolutionType":"Approved"}`。画面の Task の承認と同じ）。→ 項は Approved になった。

Airflow（ingestion）は足さなくてよい。

門で作った用語集 `gate-check` は、確かめの後に項ごと消した（段 C で移す本当の用語に混ざらないように）。

## memory と負荷

2026-12-05、立てた後に `container stats --no-stream` で見た値:

| container | 使う量 / 上限 |
|---|---|
| `openmetadata-search.box` | 1.79 GiB / 2 GiB |
| `openmetadata.box` | 1.31 GiB / 2 GiB |
| `openmetadata-db.box` | 0.90 GiB / 1 GiB |

- 立てる間の load は 6 以下（pull・migrate とも）。
- 検索 engine は上限に近い（heap 1 GB の外に、OS の file cache と JVM の外の memory を使う）。用語が数千を越える・画面の検索が遅い・container が落ちる（`container list` で stopped、log に `OutOfMemoryError` か kill の跡）時は、`-m 3G` と `ES_JAVA_OPTS=-Xms1536m -Xmx1536m` に上げる（heap は `-m` の半分ほどにとどめる）。DB も 1 GiB の上限近くなので、落ちる時は `-m 2G` にする。上げる時は TPM メンバーに相談する（手続き「TPM に相談」）。

## 止める・起こし直す

止まった時（host を起こし直した後など）は、HUMAN が、自分の terminal で、TPM メンバーを起こす folder（ai）に移って `roster setup` を打つ。止まっている物だけを、DB → 検索 → server の順に、前の物が答えるのを待って起こし、終わりに `http://127.0.0.1:8808/api/v1/system/health` が 200 を返すかを見る（宣言は `.claude/roles/config.jsonc` の `infra.openmetadata` の `start`・`ready`・`healthz`）。ほかのサービスの止まっている物も、一緒に起こす。

- 見るだけなら `roster setup --check`（どのメンバーも打てる）。止まっていれば「8. 設定が宣言した container（openmetadata）: 止まっている（起こす: …）」と出る。
- 起こすだけで、作らない・版を上げない。container が無い時は、上の「起こす」で作る。
- 「受け付けない: <名>」と出て止まったら、その container の log を見る。直した後にもう 1 度打つと、続きから起こす。

DevOps Engineer メンバーが、手入れで止めて起こし直す時は、次を打つ（`roster infra run openmetadata -- <命令>`）。

```sh
container stop openmetadata.box openmetadata-search.box openmetadata-db.box
container start openmetadata-db.box
container start openmetadata-search.box
container start openmetadata.box       # DB と検索が答えてから
```

起こした後は「確かめる」をする。版を上げる時は、新しい image で migrate を流し直してから server を起こす。

版を上げた後は、MCP の書く道具が、みな `.claude/roles/config.jsonc` の `mcp.openmetadata.deny` にあるかを見る（メンバーは、deny に書いた名の道具だけを止める。名が変わる・増えると止めが外れる。[メンバーが MCP で用語を読む](mcp.md)）。下の 1 行が出す名（`readOnlyHint` が `true` でない道具）が、みな deny にあればよい。足りなければ deny を直す PR を出す。

```sh
(umask 077; bin/om-mcp-headers | jq -r '"Authorization: " + .Authorization' > "$TMPDIR/om.hdr")
curl -s -H @"$TMPDIR/om.hdr" -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
  -X POST http://127.0.0.1:8808/mcp -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' \
  | jq -r '.result.tools[] | select(.annotations.readOnlyHint != true) | .name'
rm "$TMPDIR/om.hdr"
```

### 8808 が応えない時

1. `container list` で 3 つが running かを見る。止まっていれば `roster setup` で起こす（上の「止める・起こし直す」）。
2. server の log に `UnknownHostException: openmetadata-db.box`（DB の名を引けない）が続くかを見る: `container logs openmetadata.box 2>&1 | grep -c UnknownHost`。
3. 名引きと host の側の bridge を見る（番地は default の gateway。替わりうるので、初めの行で引く）。`dig` が番地を返し、`ifconfig` の行が出れば正常:

   ```sh
   gw=$(container network inspect default | jq -r '.[0].status.ipv4Gateway')
   dig +short @"$gw" openmetadata-db.box
   ifconfig | grep "inet $gw "
   ```

4. 番地が返らない・bridge が無い時は、3 つを止めて、DB・検索・server の順に起こし直す（上の `stop` と `start`）。DB を起こすと bridge と DNS が戻る（#993 では、これで戻った）。volume は消さない（承認の履歴は DB にだけある）。
5. 起こし直したら「確かめる」をし、用語集の項の状態（Approved など）が残っているかを見る。
6. default の bridge が消えた時は、ほかのサービス（画面の lightboard・castlist など）も止まる。その時は TPM メンバーに相談する（ほかの container も起こし直しが要る）。
