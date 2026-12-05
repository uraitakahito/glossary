#!/bin/sh
# bin/export・bin/check-fragments・bin/pull の試験（OpenMetadata と GitHub は読まない）。
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT INT TERM
fail() { echo "test: 落ちた: $1" >&2; exit 1; }

# export: 承認済みの項だけ断片になり、写しにはみな入る（名の順・同義語は並べ替え）
mkdir -p "$t/repo"
echo castlist > "$t/repo/glossaries.txt"
GLOSSARY_ROOT="$t/repo" "$here/bin/export" --from "$here/ci/testdata/raw" > /dev/null
[ "$(jq -r '[.[].name]|join(",")' "$t/repo/terms/castlist.json")" = "term-a,turn-b" ] || fail "写しの並び"
[ "$(jq -r '.[0].synonyms|join(",")' "$t/repo/terms/castlist.json")" = "a-alias,b-alias" ] || fail "同義語の並び"
[ -e "$t/repo/dist/castlist/term-a.md" ] || fail "承認済みの断片が無い"
[ ! -e "$t/repo/dist/castlist/turn-b.md" ] || fail "In Review の断片を書いた"
head -n 1 "$t/repo/dist/castlist/term-a.md" | grep -q '^<!-- glossary: castlist.term-a 版 0.3 sha256:[0-9a-f]\{12\}' || fail "頭の行"
sed -n 2p "$t/repo/dist/castlist/term-a.md" | grep -qx '## 語 A {#term-a}' || fail "見出し"
tail -n 1 "$t/repo/dist/castlist/term-a.md" | grep -qx '別名: a-alias・b-alias' || fail "別名"

# export --check: 差が無ければ 0、手で直すと 1
GLOSSARY_ROOT="$t/repo" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null || fail "--check が差なしで落ちた"
cp -R "$t/repo" "$t/edited"
echo "手直し" >> "$t/edited/dist/castlist/term-a.md"
if GLOSSARY_ROOT="$t/edited" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null 2>&1; then fail "--check が手直しを見逃した"; fi

# check-fragments: 合う・手直し・dist との違い
"$here/bin/check-fragments" "$t/repo/dist/castlist" > /dev/null || fail "check-fragments が合う物で落ちた"
if "$here/bin/check-fragments" "$t/edited/dist/castlist" > /dev/null 2>&1; then fail "check-fragments が手直しを見逃した"; fi

# pull: 版の dist から引き、一覧に無い断片を消す
mkdir -p "$t/raw/v1" "$t/use/docs/src/glossary"
cp -R "$t/repo/dist" "$t/raw/v1/dist"
printf '<!-- glossary: castlist.old 版 0.1 sha256:000000000000（書き出した物。直すのは OpenMetadata で） -->\n## old\n' > "$t/use/docs/src/glossary/castlist.old.md"
echo "手で書いた頁" > "$t/use/docs/src/glossary/README.md"
printf '{"version": "v1", "dir": "docs/src/glossary", "terms": ["castlist.term-a"]}\n' > "$t/use/docs/glossary.json"
(cd "$t/use" && GLOSSARY_RAW_BASE="file://$t/raw" "$here/bin/pull" > /dev/null) || fail "pull"
cmp -s "$t/use/docs/src/glossary/castlist.term-a.md" "$t/repo/dist/castlist/term-a.md" || fail "pull の中身"
[ ! -e "$t/use/docs/src/glossary/castlist.old.md" ] || fail "一覧に無い断片を消していない"
[ -e "$t/use/docs/src/glossary/README.md" ] || fail "断片でない file を消した"
"$here/bin/check-fragments" "$t/use/docs/src/glossary" "$t/raw/v1/dist" > /dev/null || fail "引いた断片が dist と合わない"
printf '{"version": "main", "dir": "d", "terms": []}\n' > "$t/use/bad.json"
if (cd "$t/use" && "$here/bin/pull" bad.json > /dev/null 2>&1); then fail "pull が tag でない version を受けた"; fi

echo "test: みな通った"
