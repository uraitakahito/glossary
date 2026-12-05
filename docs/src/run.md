# OpenMetadata を立てる

用語集の正本 OpenMetadata を、手元の Mac の container で立てる。**立てる・止める・版を上げるのは DevOps Engineer 担当**（環境 `openmetadata`。手続きは「TPM に相談」）。起こす前に、負荷（load 50 の線）を TPM 担当に相談する。

立てる前に、ai の config の folders に `../glossary` が在るか（`roster start` に宣言の警告が出ないか）を見る。folders に無いうちは、この repo の環境の宣言を guard が読まず、止めない。

この頁は、立てる前の見立て（t-4c67 の plan-4 の段 B）。起こし方の命令と確かめた結果は、立てた DevOps Engineer 担当が書き足す。

## 構え

版は OpenMetadata 2.1.1（どの image も arm64 あり）。

| container | image | 役 |
|---|---|---|
| `openmetadata-db.box` | `openmetadata/db:2.1.1`（MySQL） | 用語と版・承認の Task。volume `openmetadata-db-data-v1` |
| `openmetadata-search.box` | `elasticsearch:9.3.0`（heap 1 GB が既定） | 画面の検索と一覧。volume `openmetadata-search-data-v1` |
| `openmetadata-migrate.box` | `openmetadata/server:2.1.1` の `openmetadata-ops.sh migrate` | DB の表を合わせる。起こすたびに 1 度流れて終わる |
| `openmetadata.box` | `openmetadata/server:2.1.1`（heap 1 GB が既定） | 画面と API。`127.0.0.1:8808` → 中の `8585` |

- network は `openmetadata`。外（127.0.0.1）に出すのは server の口だけ。DB と検索 engine は出さない。
- Airflow（ingestion）は外す: `PIPELINE_SERVICE_CLIENT_ENABLED=false`。用語集には要らない見込み。
- Apple の `container` に compose は無いので、公式の `docker/docker-compose-quickstart/docker-compose.yml` を、container ごとの `container run` に書き直す。

## 初めの確かめ（門）

画面・用語集・承認の Task が Airflow 無しで動くかは、確かめていない（推し）。起こしたら初めに:

1. 用語集を 1 つ作り、reviewer を Product Manager の利用者にする。
2. 書く bot で項を 1 つ作る（In Review になる）。
3. Product Manager の役の者が、画面の Task で承認する（Approved になる）。

通らなければ、そこで止めて、足す container（ingestion）と memory・負荷を書き直し、TPM 担当に相談し直す。

## 守り

- 既定の admin（`admin@open-metadata.org` / `admin`）の password を替える。
- 公式の compose は repo に入っている RSA 鍵（`conf/private_key.der`）を JWT の署名に使う。自分で作った鍵に替える。
- bot は 2 つ:
  - 読むだけの bot（役 `DataConsumer`）: 断片の書き出しが使う。
  - 書く bot（用語集の項を作り直せる役）: 用語を移す・足す時だけ。移し終えたら token を取り消し、次に要る時に作り直す。
- 秘密（bot の token・替えた admin の password・自分で作る JWT の鍵（private と public））は、どれも repo の外の `~/.config/glossary/`（folder は mode 700・file は 600。例 `openmetadata-reader-token`・`openmetadata-writer-token`）に置き、container には mount か file から読む env で渡す。公式の compose の `conf/private_key.der` を repo の下に作って置き替えない。docs・命令の例・ページ・PR には値を書かない。
