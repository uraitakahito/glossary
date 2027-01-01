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

TPM メンバーが `roster assign <Key> … --mcp openmetadata-write` で許したメンバーにだけ、書く側の server `openmetadata-write` が渡る（`roster hello` に「書く MCP: openmetadata-write（TPM メンバーが許した…）」の行が出る）。許されていないメンバーは直さない（直す課題なら、TPM メンバーに許しを頼む）。

- **つながるのは、書く利用者を戻した間だけ**: `glossary-writer` は使わない間は無効（[立て方](run.md)の「書く利用者を無効にする・戻す」）。直す前に【ask-devops】で戻してもらい、済んだら無効に戻してもらう。無効の間は、書く側の headersHelper が「login できない」で落ち、`roster hello` に警告が出る（書く道具は使えない）。戻してもらった後にメンバーを起こすか、Claude Code の `/mcp` でつなぎ直す。
- **直すだけ**: 書く側でも `create_entity`（項を作る）は止めてある。項を作る時に reviewers に自分を書くと、承認の workflow が項をすぐ Approved にした（2026-12-05。台帳 #1052）。新しい項が要る時は、TPM メンバーに伝える（今の道: 書く利用者で REST、reviewers を書かずに作る。作るのは DevOps Engineer メンバーで、作る中身の JSON をメンバーが書いて渡し、DevOps が 1 回の手の中で「reviewers が無いのを確かめる → 書く利用者を戻す → POST → In Review を見る → 無効に戻す」を済ませる。2026-12-06 の t-a2h6 の項 `castlist.actor`）。

- token: `bin/om-mcp-write-headers` が、つなぐ時に書く利用者 `glossary-writer` の password の file で login し、期限 1 時間の PAT を作る。手元の PAT は、期限まで 10 分より長く、OpenMetadata が受ける間だけ使い回す（受けるかは、helper が動くたびに（つなぐ時と、道具が 401・403 を受けた時）、今の利用者を読む GET `/api/v1/users/loggedInUser` を 1 度呼んで見る。作り直す時は、錠を取った後にもう 1 度呼ぶ。401 なら作り直す。届かない時と 401 でない誤りの時は、手元の PAT を返す）。作り直す時は、前の PAT を取り消す。値は `~/.config/glossary/` の file にだけあり、メンバーの Bash と Read からは roster が止める（設定の `protect`）。
- 道具が 401 になった時（1 時間を過ぎた・ほかの許したメンバーが作り直した・書く利用者を無効にして戻した）は、Claude Code が headersHelper を動かし直し、新しい header で 1 度だけ打ち直す（Claude Code は helper を、つなぐ時と、道具が 401・403 を受けた時に動かす。結果は持たない）。helper が上のとおり作り直すので、そのまま通る。打ち直しも落ちた時（書く利用者が無効の間など）だけ、Claude Code の `/mcp` でつなぎ直す。
- 守り: 書く口で使えるのは、説明と表示名を直す `patch_entity` だけ（`create_entity` は止めてある）。役 `GlossaryWriter` も、用語集を作る・reviewer を替える・消す、はできない（状態は承認の workflow だけが替える）。直した項は、用語集の reviewer（`ceo`）の承認に回る。

手順（3 手）:

1. 今を読む: `mcp__openmetadata__get_entity_details`（`entityType: "glossaryTerm"`・`fqn`）。
2. 直す: `mcp__openmetadata-write__patch_entity`（`entityType: "glossaryTerm"`・`fqn`・`patch: "[{\"op\":\"replace\",\"path\":\"/description\",\"value\":\"…\"}]"`）。直せるのは説明（`/description`）と表示名（`/displayName`）だけ。
3. 承認に回ったのを見る: 1〜2 分後に、手順 1 と同じ道具で `entityStatus` が `In Review` になったのを見てから、「承認に回した」と報告する。2 分待っても `Approved` のままなら、TPM メンバーに知らせる（承認を飛ばしたおそれ）。

- 説明は承認の前にすぐ替わる（版の履歴に残る）。docs への書き出し（`bin/export`）は Approved の項しか断片にしないので、承認まで docs は前の文のまま。
- **間違えて書いた時**: 前の文（`terms/<用語集>.json` の `description`、か REST の `GET /api/v1/glossaryTerms/<id>/versions/<版>`）で、もう 1 度 `patch_entity` する。その直しも承認に回るので、HUMAN は戻した方を承認する。

## つながらない時

`roster hello`（メンバーの名乗り）と `roster start` が、つながらない時に「⚠ 警告: MCP の server につながりません: openmetadata」の枠を出す。`roster mcp check` で同じ確かめができる（0 ならつながる）。

| 枠に出る訳 | 直し方 | 誰が |
|---|---|---|
| `om-mcp-headers: token の file が読めない` | `~/.config/glossary/openmetadata-reader-token` を置く（[立て方](run.md)の「秘密の置き場」。mode 600） | DevOps Engineer メンバー |
| `token の形が合わない` | file に JWT だけを 1 行で書き直す（空白・改行の `\r` を入れない） | DevOps Engineer メンバー |
| `… が 401 を返しました` | token が違う・取り消された。bot `glossary-reader` の token を作り直して file に置く | DevOps Engineer メンバー |
| `… に届きません`・`答えません` | OpenMetadata が止まっている（[立て方](run.md)の「8808 が応えない時」） | DevOps Engineer メンバー（TPM に相談） |
| `headersHelper の file がありません` | この repo の clone が ai の config の `folders` の場所に無い | HUMAN |
| `om-mcp-write-headers: 書く利用者で login できない` | 書く利用者が無効にされているか、password が違う | DevOps Engineer メンバー |
| `om-mcp-write-headers: PAT を作れない` | 書く利用者の役か OpenMetadata の設定 | DevOps Engineer メンバー |

メンバーは自分では直さず、TPM メンバーに伝える。直ったら、メンバーを起こし直す（動いているメンバーは Claude Code の `/mcp` でつなぎ直せる）。MCP が使えない間も、メンバーのほかの道具は動く。用語は curl と jq で REST を読める。
