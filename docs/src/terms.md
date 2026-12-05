# 用語を書き出す・引く

用語の正本は OpenMetadata（[立て方](run.md)）。この repo は、承認済みの用語を書き出して版の tag で出し、使う側の repo は版を決めて引く。

```text
OpenMetadata（承認済みの項）
   │ bin/export（手元で。読むだけの bot の token）
   ▼
この repo: terms/<用語集>.json（写し）・dist/<用語集>/<name>.md（断片） → PR → merge → tag v<数>
   │ bin/pull（使う側の repo で。版を決めて）
   ▼
使う側の repo: docs/src/glossary/<用語集>.<name>.md → 頁から \{{#include glossary/<用語集>.<name>.md}}
```

## 書き出す（この repo）

用語を OpenMetadata で足す・直して、reviewer（Product Manager）が承認した後に:

1. `bin/export` を打つ（OpenMetadata を読み、`terms/` と `dist/` を書き直す）。書き出す用語集は `glossaries.txt`。
2. 差を見て PR を出す。写し `terms/<用語集>.json` の差が、OpenMetadata で変わった物。
3. merge したら、版の tag を打つ（[release を出す](release.md)）。

- 断片を書くのは状態が Approved の項だけ。In Review・Draft の項は写しにだけ入り、断片は前の版のまま残る。写しに無い項（OpenMetadata で消した・名を替えた）の断片は消す（`--check` は残っていれば差にする）。
- 項の name は `^[a-z0-9][a-z0-9-]*$`（docs の見出しの id と同じ字）だけを受け、親を持つ項（子の項）も受けない。合わない項があれば、何も書かずに 1 で終わる。
- token は curl の設定の file（mode 600）にだけ書いて `-K` で渡す（process の引数に載せない）。
- 断片の頭の行に、項の FQN・OpenMetadata の版・中身の写し（SHA-256 の頭 12 字）を書く。**断片を手で直さない**（直すのは OpenMetadata で）。CI（`test.yml`）と使う側の検査が、頭の行と中身が合わない断片を見つける。
- `bin/export --check` は、書かずに OpenMetadata と repo の差を見る（差があれば 1）。GitHub の CI は手元の OpenMetadata を読めないので、手元で打つ。
- 写しは OpenMetadata の JSON の一覧から作る（OpenMetadata の CSV の書き出しの道 `…/export` は、2.1.1 の手元の構えで答えが返らなかった）。

断片の形:

```markdown
<!-- glossary: castlist.api-request 版 0.3 sha256:0123456789ab（書き出した物。直すのは OpenMetadata で） -->
## API リクエスト {#api-request}

（OpenMetadata の項の説明。Markdown）

別名: API request・request・リクエスト・回
```

- 見出しの id は項の name。使う側の頁の link（`#api-request`）と、hexascope の欄の `term`（項の URL）の両方が、この name を指す。
- 説明に HTML を入れない。OpenMetadata は HTML の入った説明を消毒し、全角の括弧や backtick まで文字参照に替える。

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
   引いた断片が版の `dist` と同じか・手で直していないか・一覧の項がみな在るかを見る。新しい版があれば警告を出す（落とさない）。版を上げるのは、その repo の都合で（一覧の `version` を替えて `bin/pull`）。
