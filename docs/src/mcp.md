# メンバーが MCP で用語を読む

用語集の正本 OpenMetadata（[立て方](run.md)）には、公式の MCP の server が組み込まれている（2.1.1 は既定で有効。`http://127.0.0.1:8808/mcp`）。roster が起こすメンバー（TPM メンバーも）は、この MCP で用語を読める。curl と jq で REST API を呼ぶより手が少なく、名を知らなくても意味で探せる。

## つながる仕組み

- この repo の `.claude/roles/config.jsonc` の `mcp.openmetadata` が宣言。ai の config の `folders` に `../glossary` があるので、roster がメンバーを起こすたびに、Claude Code に `--mcp-config` で渡す（roster の docs の設定のページの「メンバーに渡す MCP の server」）。
- token は `bin/om-mcp-headers`（Claude Code の headersHelper）が、つなぐ時に `~/.config/glossary/openmetadata-reader-token`（読むだけの bot `glossary-reader` の JWT。mode 600）から読み、header にして渡す。値は repo・設定・会話・命令の引数に出ない。
- 書く道具（`create_entity`・`patch_entity`・`create_lineage`・`create_test_case`）は、宣言の `deny` で止める。メンバーの道具の一覧に出ない。server の側でも、つなぐのは読むだけの bot（役 `GlossaryReader`）なので、書くと 403（[立て方](run.md)の「利用者と bot」）。守りは、この 2 重。
- 承認（Task を通す）の道具は MCP に無い。承認は今のとおり HUMAN が画面でする。

## 使う

道具の名は `mcp__openmetadata__<道具>`。Claude Code は道具の定めを遅れて読むので、使う時に ToolSearch で `openmetadata` を引く。

| したいこと | 道具 | 例 |
|---|---|---|
| 項 1 つを読む（文・状態・reviewer・別名） | `get_entity_details` | `entityType: "glossaryTerm"`・`fqn: "castlist.api-request"` |
| いくつかの項を 1 度に読む | `get_entity_details` | `entities` に 10 まで |
| 用語集の項を並べる・名で探す | `search_metadata` | `entityType: "glossaryTerm"`・`query: "*"`（説明は縮めて返る。全文は `get_entity_details`） |
| 名を知らずに、意味で探す | `find_context`・`semantic_search` | `query: "トークンの使用量"` |
| 用語の定義と結びを、まとめて読む | `get_concept_context` | `entityType: "glossaryTerm"`・`fqn: "castlist.api-request"` |

- **版（version）と版の履歴は、MCP では読めない。**要る時は、写し `terms/<用語集>.json`（`version` の欄と git の差）か、REST の `GET /api/v1/glossaryTerms/<id>/versions`（読むだけの bot の token を `bin/export` と同じく curl の設定の file で渡す）。
- 状態は `entityStatus`（`Approved`・`In Review`・`Draft`）。docs へ書き出すのは Approved の項だけ（[用語を書き出す・引く](terms.md)）。

## 用語を直す

**今は直せない（切り替えの間の凍結）。**用語集の道具を OpenMetadata から glossary-server に切り替えている間、OpenMetadata の用語は直さない。書く側の server `openmetadata-write` は、メンバーに渡さない（server の宣言を外したので、`roster assign --mcp openmetadata-write` で許しても渡らない。設定には、書く道具を止める・書く利用者の秘密の file を守る、の守りだけを残してある）。直したい用語は、TPM メンバーに伝える（切り替えの後に、glossary-server の提案で出す）。

## つながらない時

`roster hello`（メンバーの名乗り）と `roster start` が、つながらない時に「⚠ 警告: MCP の server につながりません: openmetadata」の枠を出す。`roster mcp check` で同じ確かめができる（0 ならつながる）。

| 枠に出る訳 | 直し方 | 誰が |
|---|---|---|
| `om-mcp-headers: token の file が読めない` | `~/.config/glossary/openmetadata-reader-token` を置く（[立て方](run.md)の「秘密の置き場」。mode 600） | DevOps Engineer メンバー |
| `token の形が合わない` | file に JWT だけを 1 行で書き直す（空白・改行の `\r` を入れない） | DevOps Engineer メンバー |
| `… が 401 を返しました` | token が違う・取り消された。bot `glossary-reader` の token を作り直して file に置く | DevOps Engineer メンバー |
| `… に届きません`・`答えません` | OpenMetadata が止まっている（[立て方](run.md)の「8808 が応えない時」） | DevOps Engineer メンバー（TPM に相談） |
| `headersHelper の file がありません` | この repo の clone が ai の config の `folders` の場所に無い | HUMAN |

メンバーは自分では直さず、TPM メンバーに伝える。直ったら、メンバーを起こし直す（動いているメンバーは Claude Code の `/mcp` でつなぎ直せる）。MCP が使えない間も、メンバーのほかの道具は動く。用語は curl と jq で REST を読める。
