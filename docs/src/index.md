# glossary

サービス（castlist・hexascope など）とその docs が使う用語集を持つ repo。

- **正本は OpenMetadata**（手元の `127.0.0.1:8808`）。用語を足す・直す時は OpenMetadata で書き、reviewer（Product Manager）が承認する。
- この repo が持つ物:
  - OpenMetadata の立て方と、共有の環境の宣言（`.claude/roles/config.jsonc` の `openmetadata`）。立てて保つのは DevOps Engineer 担当（[OpenMetadata を立てる](run.md)）。
  - 承認済みの用語の写し（`terms/`。git の差でレビューでき、DB を失った時に取り込み直せる）。
  - 用語の断片（`dist/`）と版の tag。各サービスの repo は版を決めて断片を引き、docs の頁から mdBook の `{{#include}}` で並べる。
- この repo が持たない物: 欄と用語の結び。結びは、データを出す源が `hexascope/1` の frame の列の `term`（用語の項の URL）に書く。
- 秘密（OpenMetadata の admin の password・bot の token・鍵）は repo に入れない。

`terms/`・`dist/`・書き出しの script は、用語を移す段（t-4c67 の段 C・E）で足す。
