# glossary

サービス（castlist・heptascope など）とその docs が使う用語集を持つ repo。

- **正本は OpenMetadata**（手元の `127.0.0.1:8808`）。用語を足す・直す時は OpenMetadata で書き、reviewer（Product Manager）が承認する。
- この repo が持つ物:
  - OpenMetadata の立て方と、共有の環境の宣言（`.claude/roles/config.jsonc` の `openmetadata`）。立てて保つのは DevOps Engineer 担当（[OpenMetadata を立てる](run.md)）。
  - 用語の写し（`terms/`。承認待ちの項も含む。git の差でレビューできる。DB を失った時に戻す元になるが、取り込む命令は無いので、戻すのは手でする）。
  - 用語の断片（`dist/`）と版の tag。各サービスの repo は版を決めて断片を引き、docs の頁から mdBook の `\{{#include}}` で並べる（[用語を書き出す・引く](terms.md)）。
- この repo が持たない物: 項目と用語の結び。結びは、データを出す源が `heptascope/1` の frame の列の `term`（用語の項の URL）に書く。
- 秘密（OpenMetadata の admin の password・bot の token・鍵）は repo に入れない。
- **この repo は公開。**公開しない repo の用語集は、この repo に書き出さない（`private-glossaries.txt` に名を書くと `bin/export` が止める。[用語を書き出す・引く](terms.md)の「公開しない用語集」）。

書き出す用語集の一覧は `glossaries.txt`（1 行に用語集の名と、書けばその項を並べた本の頁の URL。[用語を書き出す・引く](terms.md)の「説明の中のリンク」）。書き出し・引く・検査の script は `bin/`。
