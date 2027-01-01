# メンバーが MCP で用語を読む・提案する

用語集の server glossary-server（`http://127.0.0.1:8815`）には、MCP の口 `/mcp` が在る（[glossary-server の本の「MCP の口」](https://uraitakahito.github.io/glossary-server/mcp.html)）。roster が起こすメンバー（TPM メンバーも）は、この MCP で用語を読める。TPM メンバーが許したメンバーは、用語を作る・直す提案も出せる。

## つながる仕組み

- この repo の `.claude/roles/config.jsonc` の `mcp.glossary-server`（読む）と `mcp.glossary-server-write`（提案を出す）が宣言。班の config の `folders` に `../glossary` があるので、roster がメンバーを起こすたびに、Claude Code に `--mcp-config` で渡す（roster の docs の設定のページの「メンバーに渡す MCP の server」）。
- 読む口は token が要らない。roster は http の server に headersHelper を求めるので、空の header を出す `bin/glossary-mcp-headers` を置いてある。
- 書く道具は `propose_term`（提案を出す）だけで、読む側の宣言の `deny` で止める。メンバーの道具の一覧に出ない。
- 承認・却下・取り下げの道具は MCP に無い。承認は、HUMAN が glossary-server の CLI でする（[glossary-server の本の「CLI」](https://uraitakahito.github.io/glossary-server/cli.html)）。

## 使う

道具の名は `mcp__glossary-server__<道具>`。Claude Code は道具の定めを遅れて読むので、使う時に ToolSearch で `glossary-server` を引く。

| したいこと | 道具 | 例 |
|---|---|---|
| 項を読む（表示名・説明・別名・版。1 度に 10 まで） | `get_term` | `terms: ["castlist.api-request"]`（無い項は `notFound` に返る） |
| 用語集の項を名の順に並べる | `search_terms` | `glossary: "castlist"` |
| 名・表示名・別名・説明から探す | `search_terms` | `q: "トークン"`（`glossary` で絞れる） |
| 提案を見る（承認待ち・決めの付いた物） | `list_proposals` | `glossary: "castlist"`・`status: "pending"` |

- 読む口が返すのは、承認された今の版だけ。承認待ちの直しは `list_proposals` で見る。
- 一覧は `maxResults`（100 まで）と `nextToken` でページを送る。
- 探すのは字の一致で、意味では探せない。
- 版の履歴は MCP では読めない。要る時は REST の `GET /api/glossaries/<用語集>/terms/<用語>/revisions`（token は要らない）か、写し `terms/<用語集>.json` の git の差。

## 用語を直す（提案を出す）

TPM メンバーが `roster assign <Key> … --mcp glossary-server-write` で許したメンバーにだけ、提案を出す側の server `glossary-server-write` が渡る（`roster hello` に「書く MCP: glossary-server-write（TPM メンバーが許した…）」の行が出る）。許されていないメンバーは提案を出さない（直す課題なら、TPM メンバーに許しを頼む）。

- **提案だけでは、何も替わらない**: 読む口の文が替わるのは、HUMAN が承認した時（版が 0.1 上がる）。docs への書き出し（`bin/export`）も、承認された文だけを読む。
- **作る・直す・消す・戻すのどれも提案で出せる**（`kind` は `term_create`・`term_update`・`term_delete`・`term_restore`）。用語集の表示名と説明を直す提案は MCP に無い（要る時は TPM メンバーに伝える）。
- token: `bin/glossary-mcp-write-headers` が、つなぐ時に共用の書く利用者 `glossary-writer` の password の file で IdP にサインインし、access token（寿命 1 時間）を取る。手元の控えは、期限まで 5 分より長く、glossary-server が受ける間だけ使い回す（受けるかは、helper が動くたびに、今の主体を読む GET `/api/caller` を 1 度呼んで見る。401 なら取り直す。届かない時と 401 でない誤りの時は、手元の控えを返す）。値は `~/.config/glossary-server/writer/` の file にだけあり、メンバーの Bash と Read からは roster が止める（設定の `protect`）。
- 守り: `glossary-writer` が持つのは、用語集ごとの編集（提案を出す・自分の提案を取り下げる）だけ。承認の権限は無く、出した者は自分の提案を承認できない（glossary-server が断る）。誰が出したかは、どのメンバーの提案も `glossary-writer` と記録されるので、`note` に自分の session の名を書く。

手順（3 手）:

1. 今を読む: `mcp__glossary-server__get_term`（`terms: ["<用語集>.<用語>"]`）。今の `version`・`displayName`・`description`・`synonyms` を控える。
2. 提案を出す: `mcp__glossary-server-write__propose_term`。

   | 引数 | 書く物 |
   |---|---|
   | `id` | 自分で決めた提案の id（UUID など。英数字・`_`・`-` の 8〜64 字）。答えを受け取れなかった時は、同じ id・同じ中身で送り直す |
   | `glossary`・`term`・`kind` | 用語集の名・用語の名（FQN の後ろの部分）・提案の種類 |
   | `baseVersion` | 手順 1 で読んだ `version`（作る提案には書かない） |
   | `displayName`・`description`・`synonyms` | 作る・直す提案に書く。直す提案は 3 つとも書く（変えない欄は、今の値をそのまま） |
   | `reason`・`note` | 提案の訳と、名乗り（session の名・課題の Key） |

3. 承認待ちになったのを見る: `mcp__glossary-server__list_proposals`（`glossary`・`term`・`status: "pending"`）に自分の `id` が出たのを見てから、「提案を出した（id）」と報告する。承認は HUMAN がするので、TPM メンバーに id を伝える。

- **間違えて出した時**: 取り下げの道具は MCP に無い。id を TPM メンバーに伝える（HUMAN が却下するか、出し直した提案の方を承認する）。
- 承認の前に、ほかの提案が同じ用語を先に替えると、もとにした版が古くなり、承認の時に断られる（409）。手順 1 から出し直す。

## つながらない時

`roster hello`（メンバーの名乗り）と `roster start` が、つながらない時に「⚠ 警告: MCP の server につながりません: glossary-server」の枠を出す。`roster mcp check` で同じ確かめができる（0 ならつながる）。

| 枠に出る訳 | 直し方 | 誰が |
|---|---|---|
| `… に届きません`・`答えません` | glossary-server が止まっている（[glossary-server の本の「動かす」](https://uraitakahito.github.io/glossary-server/run.html)） | DevOps Engineer メンバー（TPM に相談） |
| `headersHelper の file がありません` | この repo の clone が、班の config の `folders` の場所に無い | HUMAN |
| `glossary-mcp-write-headers: … の file が読めない` | 下の表の file を置く（mode 600） | DevOps Engineer メンバー |
| `glossary-mcp-write-headers: 書く利用者でサインインできない` | password か app client の id が違う・IdP の app client が password のサインインを許していない | DevOps Engineer メンバー |
| `glossary-mcp-write-headers: IdP（…）に届かない` | IdP が止まっている | DevOps Engineer メンバー（TPM に相談） |
| 道具が `401 Unauthorized` を返す | token が切れたか、断られた。Claude Code が headersHelper を動かし直して 1 度打ち直し、helper が token を取り直すので、ふつうは通る。続く時は `/mcp` でつなぎ直す。それでも続けば TPM メンバーに伝える | メンバー |
| 道具が `403 Forbidden` を返す | `glossary-writer` に、その用語集の編集が付いていない（authzdesk の画面で付ける） | HUMAN |
| 道具が `503` を返す | glossary-server に書く口の設定が渡っていないか、authzdesk に届かない | DevOps Engineer メンバー |

メンバーは自分では直さず、TPM メンバーに伝える。直ったら、メンバーを起こし直す（動いているメンバーは Claude Code の `/mcp` でつなぎ直せる）。MCP が使えない間も、メンバーのほかの道具は動く。用語は curl と jq で REST（`http://127.0.0.1:8815/api/glossaries/<用語集>/terms`）を読める。

## 秘密の置き場

どれも repo の外・mode 600。メンバーの Bash と Read からは roster が止める（設定の `protect`）。

| file | 中身 | 置く・書くのは |
|---|---|---|
| `~/.config/glossary-server/writer/glossary-writer-password` | 書く利用者 `glossary-writer` の password | DevOps Engineer メンバー |
| `~/.config/glossary-server/writer/glossary-writer-client-id` | IdP の app client `glossary-server-writer` の id（秘密ではない。1 行） | DevOps Engineer メンバー |
| `~/.config/glossary-server/writer/glossary-writer-token` | access token と期限の控え | `bin/glossary-mcp-write-headers` |
| `~/.config/glossary-server/glossary-cli-token.json` | 承認する人の CLI の控え | glossary-server の CLI（HUMAN のサインイン） |
| `~/.config/glossary-server/server/glossary-authzdesk-key` | glossary-server が authzdesk に訊く鍵 | DevOps Engineer メンバー |

## 切り替えの間（OpenMetadata の MCP）

前の道具 OpenMetadata（[立て方](run.md)）の MCP の宣言 `mcp.openmetadata`（読むだけ。`bin/om-mcp-headers` が `~/.config/glossary/openmetadata-reader-token` から token を読む）は、切り替えが済むまで残してある。用語を読む・直すのは、上の glossary-server の道具でする。OpenMetadata には書かない（書く側の宣言は外した）。
