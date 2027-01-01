# glossary

サービス（castlist・heptascope など）とその docs が使う用語集を持つ repo。

- **正本は glossary-server**（[本](https://uraitakahito.github.io/glossary-server/)。手元の口は `http://127.0.0.1:8815`）。用語を足す・直す時は、メンバーが glossary-server に提案を出し、HUMAN が CLI で承認する（[メンバーが MCP で用語を読む・提案する](mcp.md)）。2027-01 に OpenMetadata から切り替えた（OpenMetadata の立て方・利用者・MCP の記録は、この repo の tag `v23` までの `docs/src/run.md`）。
- **項の頁は、今は開けない**: 説明の中の項へのリンク（`/glossary/<用語集>.<name>`）と、heptascope の「用語集で読む」のリンクは、前の道具 OpenMetadata の項の頁（`127.0.0.1:8808`）を指したまま。OpenMetadata は 2027-01-01 に止めたので、用語集の画面（glossary-view）ができるまで開けない。その間、項は glossary-server の読む口・MCP の道具・各サービスの本の用語集の頁で読む。
- この repo が持つ物:
  - メンバーに渡す MCP の server の宣言（`.claude/roles/config.jsonc` の `mcp`）と、その helper（`bin/`）。
  - 用語の写し（`terms/`。承認された項。git の差でレビューできる）。
  - 用語の断片（`dist/`）とバージョンの tag。各サービスの repo はバージョンを決めて断片を引き、docs の頁から mdBook の `\{{#include}}` で並べる（[用語を書き出す・引く](terms.md)）。
- この repo が持たない物: 項目と用語の結び。結びは、データを出す源が `heptascope/1` の frame の列の `term`（用語の項の URL）に書く。
- 秘密（password・token・鍵）は repo に入れない。
- **この repo は公開。**公開しない repo の用語集は、この repo に書き出さない（`private-glossaries.txt` に名を書くと `bin/export` が止める。[用語を書き出す・引く](terms.md)の「公開しない用語集」）。

書き出す用語集の一覧は `glossaries.txt`（1 行に用語集の名と、書けばその項を並べた本の頁の URL。[用語を書き出す・引く](terms.md)の「説明の中のリンク」）。書き出し・引く・検査の script は `bin/`。
