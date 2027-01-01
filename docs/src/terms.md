# 用語を書き出す・引く

用語の正本は glossary-server（[本](https://uraitakahito.github.io/glossary-server/)。手元の口は `http://127.0.0.1:8815`）。この repo は、承認済みの用語を書き出してバージョンの tag で出し、使う側の repo はバージョンを決めて引く。

```text
glossary-server（承認済みの項）
   │ bin/export（手元で。読む口。token は要らない）
   ▼
この repo: terms/<用語集>.json（写し）・dist/<用語集>/<name>.md（断片） → PR → merge → tag v<数>
   │ bin/pull（使う側の repo で。バージョンを決めて）
   ▼
使う側の repo: docs/src/glossary/<用語集>.<name>.md → 頁から \{{#include glossary/<用語集>.<name>.md}}
```

## 書き出す（この repo）

用語を足す・直す提案を、HUMAN が glossary-server で承認した後に:

1. `bin/export` を打つ（glossary-server の読む口を読み、`terms/` と `dist/` を書き直す）。書き出す用語集は `glossaries.txt`（1 行に `<用語集>` か `<用語集> <本の頁の URL>`。下の「説明の中のリンク」）。
2. 差を見て PR を出す。写し `terms/<用語集>.json` の差が、承認で変わった物。
3. merge したら、バージョンの tag を打つ（[release を出す](release.md)）。

- 写しに入るのは、承認された項だけ（glossary-server の一覧は、承認された今のバージョンだけを返す。承認待ちの直しは glossary-server の提案で見る。写しの差には出ない）。断片は、その項ごとに書く。写しに無い項（消した・名を替えた）の断片は消す（`--check` は残っていれば差にする）。
- 項の name は `^[a-z0-9][a-z0-9-]*$`（docs の見出しの id と同じ字）だけを受け、親を持つ項（子の項）も受けない。合わない項があれば、何も書かずに 1 で終わる。
- 読む口は token が要らない（token の file は置かない）。
- 断片の頭の行に、項の FQN・項のバージョン・中身の写し（SHA-256 の頭 12 字）を書く。**断片を手で直さない**（直すのは glossary-server の提案で）。CI（`test.yml`）と使う側の検査が、頭の行と中身が合わない断片を見つける。
- `bin/export --check` は、書かずに glossary-server と repo の差を見る（差があれば 1）。GitHub の CI は手元の glossary-server を読めないので、手元で打つ。読む先は `GLOSSARY_SERVER_URL`（既定 `http://127.0.0.1:8815`）。
- 写しは glossary-server の用語の一覧（`/api/glossaries/<用語集>/terms`。100 件ずつ、`nextToken` で続きを読む）から作る。

断片の形:

```markdown
<!-- glossary: castlist.api-request バージョン 0.3 sha256:0123456789ab（書き出した物。直すのは glossary-server の提案で） -->
## API リクエスト {#api-request}

（項の説明。Markdown）

別名: API request・request・リクエスト・回
```

- 見出しの id は項の name。使う側の頁の link（`#api-request`）と、heptascope の項目の `term`（項の URL）の両方が、この name を指す。
- 説明に HTML を入れない（Markdown だけで書く）。

### 説明の中のリンク

説明は、項の頁（項ごとに 1 頁。用語集の画面）と、使う側の本の頁（用語集の項をみな 1 頁に並べる）の両方で読まれる。頁の中の印だけを指すリンク（`#fig-call`）や相対のリンク（`api.md#…`）は、本でしか届かない（t-c3s7）。**正本の説明には、どこから開いても届く形で書く**:

| 指す物 | 正本の説明に書く形 | 本の断片に書き戻す形 |
|---|---|---|
| 同じ用語集の項 | `/glossary/castlist.api-request`（host を書かない。項の頁） | `#api-request` |
| 本の用語集の頁の図・節 | `https://uraitakahito.github.io/castlist/glossary.html#fig-call` | `#fig-call` |
| 本のほかの頁 | `https://uraitakahito.github.io/castlist/api.html#putusage-トークンの使用量` | `api.md#putusage-トークンの使用量` |

- 書き戻すのは `bin/export` で、`glossaries.txt` にその用語集の本の頁（`<用語集> https://…/<頁>.html`、または `/` で終わる `<用語集> https://…/<頁>/`）を書いた用語集だけ。写し `terms/` は正本の説明のまま。項へのリンクは、name が写しに在る項の時だけ書き戻す（項はみな本の同じ頁に並ぶ、を前提にする。使う側は、引いた項をみな同じ頁に include する）。
- 本の頁を書いた用語集の断片は、その本のためだけの物。ほかの repo は引かない。その本は、引く項から指す項もみな引く（見張りは glossary の dist に断片が在るかだけを見るので、本が引いていない項へのリンクには黙る）。
- code span・code block の中の `](…)` も書き戻される（リンクの書き方を code で示す説明は、本では書き戻した形で出る）。
- 印の日本語は字のまま書く（`%E3…` に符号化しない。書き戻しは字のまま前から比べる）。
- `bin/export` は、項の頁で届かないリンク（`#…`・相対）と、本で届かないリンク（書き戻した後に残った `/…`・`127.0.0.1`・`localhost`、断片の無い項を指す `#name`）を stderr に並べる（落とさない）。
- 本の頁が `/` で終わる時（Starlight の頁など。`https://uraitakahito.github.io/roster/glossary/`）は、表の「本の用語集の頁」は `https://…/<頁>/#<印>` の形で、「本のほかの頁」は書き戻さない（その頁そのものを folder とみなすので、ほかの頁は当たらない。full URL のまま断片に残る）。
- 使う側が本の頁の名や folder を替える時は、`glossaries.txt` の URL と、正本の説明の URL も直す。
- 項の頁（`/glossary/<用語集>.<name>`）は、前の道具 OpenMetadata を止めたので、用語集の画面（glossary-view）ができるまで開けない（[この本の頭](index.md)）。書く形は替えない。

## 公開しない用語集

この repo は公開なので、書き出した写し（`terms/`。承認待ちの項も入る）と断片（`dist/`）は、誰でも読める。公開しない repo の用語集は、この repo に書き出さず、**使う側の repo が、自分の中に直に書き出す**。

- 書き出さない用語集の名を `private-glossaries.txt` に書く（1 行に名を 1 つ）。`bin/export` は、書く先がこの repo の時に、次のどちらかで、書かずに 1 で終わる（`--check` も同じ）:
  - `glossaries.txt` に、その名が在る（何も書かない）。
  - 書き出す用語集の項（承認待ちも）の表示名・別名・説明に、その用語集の項の名（`<用語集>.<name>` の形。リンクの先 `/glossary/<用語集>.<name>` も）が出ている（その用語集を書かない）。公開する用語集の説明から、公開しない用語集の項へリンクしない。
- 「書く先がこの repo」かは、path を symlink を解いて見る。`GLOSSARY_ROOT` が無い時のほか、`GLOSSARY_ROOT` がこの repo やその中の folder を指している時、書く先から上へたどって `private-glossaries.txt` を持つ folder が在る時（この repo の別の clone・worktree と、その中。その folder の一覧も合わせて読む）にも、そう見る。
- 止めるのは項の名（`<用語集>.<name>`）の形だけ。表示名や文の写しは止めないので、公開する用語集の説明に書かない。項の名でない字（その用語集の名の後ろに `.` と字が続く file の名など）にも当たるので、止まったら説明を言い換える。
- 使う側の repo は、自分の中の folder に `glossaries.txt`（その用語集の名）を置き、この repo の clone の `bin/export` を `GLOSSARY_ROOT=<その folder の path>` で流す。その folder に `terms/<用語集>.json` と `dist/<用語集>/<name>.md` が書かれる（形・承認済みだけを断片にする決まり・`--check` は、上の「書き出す」と同じ）。バージョンの tag と `bin/pull` は通らない。断片を手で直していないかは、`bin/check-fragments <dist の中の folder>` で見られる。
- この repo の PR・commit の文・試験にも、公開しない用語集の項の名と文を書かない（試験は作り物の名を使う）。

## 引く（使う側の repo）

1. 一覧 `docs/glossary.json` を置く:
   ```json
   {"version": "v1", "dir": "docs/src/glossary", "terms": ["castlist.api-request", "castlist.input-tokens"]}
   ```
2. 使う側の repo の root で、glossary の clone の `bin/pull` を打つ（`<dir>/<用語集>.<name>.md` を書く。一覧から外した項の断片は消す）。
3. 頁から mdBook の `\{{#include glossary/castlist.api-request.md}}` で並べる。
4. CI に検査を足す:
   ```yaml
   jobs:
     glossary:
       uses: uraitakahito/glossary/.github/workflows/check-fragments.yml@v1
       with:
         list: docs/glossary.json
   ```
   引いた断片がバージョンの `dist` と同じか・手で直していないか・一覧の項が全て在るかを見る。新しいバージョンがあれば警告を出す（落とさない）。バージョンを上げるのは、その repo の都合で（一覧の `version` を替えて `bin/pull`）。
