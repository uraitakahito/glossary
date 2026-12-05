#!/bin/sh
# bin/export・bin/check-fragments・bin/pull の試験（OpenMetadata と GitHub は読まない）。
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
trap 'exit 1' INT TERM
fail() { echo "test: 落ちた: $1" >&2; exit 1; }

# export: 承認済みの項だけ断片になり、写しにはみな入る（名の順・同義語は並べ替え）
mkdir -p "$t/repo"
echo castlist > "$t/repo/glossaries.txt"
GLOSSARY_ROOT="$t/repo" "$here/bin/export" --from "$here/ci/testdata/raw" > /dev/null
[ "$(jq -r '[.[].name]|join(",")' "$t/repo/terms/castlist.json")" = "term-a,turn-b" ] || fail "写しの並び"
[ "$(jq -r '.[0].synonyms|join(",")' "$t/repo/terms/castlist.json")" = "a-alias,b-alias" ] || fail "同義語の並び"
[ -e "$t/repo/dist/castlist/term-a.md" ] || fail "承認済みの断片が無い"
[ "$(stat -f %Lp "$t/repo/dist/castlist/term-a.md" 2>/dev/null || stat -c %a "$t/repo/dist/castlist/term-a.md")" != 600 ] || fail "断片が 600 になった（umask が漏れた）"
[ ! -e "$t/repo/dist/castlist/turn-b.md" ] || fail "In Review の断片を書いた"
head -n 1 "$t/repo/dist/castlist/term-a.md" | grep -q '^<!-- glossary: castlist.term-a 版 0.3 sha256:[0-9a-f]\{12\}' || fail "頭の行"
sed -n 2p "$t/repo/dist/castlist/term-a.md" | grep -qx '## 語 A {#term-a}' || fail "見出し"
tail -n 1 "$t/repo/dist/castlist/term-a.md" | grep -qx '別名: a-alias・b-alias' || fail "別名"

# export --check: 差が無ければ 0、手で直すと 1
GLOSSARY_ROOT="$t/repo" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null || fail "--check が差なしで落ちた"
cp -R "$t/repo" "$t/edited"
echo "手直し" >> "$t/edited/dist/castlist/term-a.md"
if GLOSSARY_ROOT="$t/edited" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null 2>&1; then fail "--check が手直しを見逃した"; fi

# export: OpenMetadata を読む道（偽の curl）。2 頁をみな読み、after を符号化し、token を引数に載せない
mkdir -p "$t/om"
echo castlist > "$t/om/glossaries.txt"
printf 'SECRET-TOKEN-123\n' > "$t/token"
log="$t/curl.log"
PATH="$here/ci/testdata/om:$PATH" FAKE_CURL_LOG="$log" GLOSSARY_OM_URL=http://om.test GLOSSARY_OM_TOKEN_FILE="$t/token" \
  GLOSSARY_ROOT="$t/om" "$here/bin/export" > /dev/null || fail "export が OpenMetadata の道で落ちた"
[ "$(jq -r '[.[].name]|join(",")' "$t/om/terms/castlist.json")" = "term-a,term-c" ] || fail "2 頁目の項が写しに無い"
grep -q 'after=a%2Bb%2F%3D' "$log" || fail "after を符号化していない"
if grep -q 'SECRET-TOKEN-123' "$log"; then fail "token が curl の引数に載った"; fi
sed -n 2p "$t/om/dist/castlist/term-c.md" | grep -qx '## term-c {#term-c}' || fail "displayName の無い項の見出し"
head -n 1 "$t/om/dist/castlist/term-c.md" | grep -q ' 版 1\.0\? ' || fail "版の字"
echo nope > "$t/om/glossaries.txt"
if PATH="$here/ci/testdata/om:$PATH" FAKE_CURL_LOG="$log" GLOSSARY_OM_URL=http://om.test GLOSSARY_OM_TOKEN_FILE="$t/token" \
  GLOSSARY_ROOT="$t/om" "$here/bin/export" > /dev/null 2>&1; then fail "引けない用語集で止まらない"; fi

# export: 受けない項（name の字・子の項）があれば何も書かずに 1
mkdir -p "$t/badraw" "$t/bad"
echo castlist > "$t/bad/glossaries.txt"
printf '[{"name": "../x", "entityStatus": "Approved", "version": 0.1, "description": "d"}]\n' > "$t/badraw/castlist.json"
if GLOSSARY_ROOT="$t/bad" "$here/bin/export" --from "$t/badraw" > /dev/null 2>&1; then fail "name の字を受けた"; fi
printf '[{"name": "child", "fullyQualifiedName": "castlist.parent.child", "parent": {"name": "parent"}, "entityStatus": "Approved", "version": 0.1, "description": "d"}]\n' > "$t/badraw/castlist.json"
if GLOSSARY_ROOT="$t/bad" "$here/bin/export" --from "$t/badraw" > /dev/null 2>&1; then fail "子の項を受けた"; fi
[ ! -e "$t/bad/terms" ] || fail "受けない項で写しを書いた"

# export: 写しに無い項の断片は消す。--check は残った断片で 1
cp -R "$t/repo" "$t/gone"
cp "$t/gone/dist/castlist/term-a.md" "$t/gone/dist/castlist/removed.md"
if GLOSSARY_ROOT="$t/gone" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null 2>&1; then fail "--check が残った断片を見逃した"; fi
GLOSSARY_ROOT="$t/gone" "$here/bin/export" --from "$here/ci/testdata/raw" > /dev/null
[ ! -e "$t/gone/dist/castlist/removed.md" ] || fail "写しに無い項の断片を消していない"
[ -e "$t/gone/dist/castlist/term-a.md" ] || fail "残す断片を消した"

# check-fragments: file の名と頭の行の項が違う・folder が無い
mkdir -p "$t/swap"
cp "$t/repo/dist/castlist/term-a.md" "$t/swap/castlist.other.md"
if "$here/bin/check-fragments" "$t/swap" > /dev/null 2>&1; then fail "file の名の取り違えを見逃した"; fi
if "$here/bin/check-fragments" "$t/nowhere" > /dev/null 2>&1; then fail "無い folder で通った"; fi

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

printf '{"version": "v1", "terms": []}\n' > "$t/use/nodir.json"
if (cd "$t/use" && "$here/bin/pull" nodir.json > /dev/null 2>&1); then fail "pull が dir の無い一覧を受けた"; fi
printf '{"version": "v1", "dir": "../out", "terms": []}\n' > "$t/use/updir.json"
if (cd "$t/use" && "$here/bin/pull" updir.json > /dev/null 2>&1); then fail "pull が .. の dir を受けた"; fi
printf '{"version": "v1", "dir": "/tmp/abs", "terms": []}\n' > "$t/use/absdir.json"
if (cd "$t/use" && "$here/bin/pull" absdir.json > /dev/null 2>&1); then fail "pull が絶対 path の dir を受けた"; fi
printf '{"version": "v1", "dir": "d", "terms": ["castlist/../x"]}\n' > "$t/use/badterm.json"
if (cd "$t/use" && "$here/bin/pull" badterm.json > /dev/null 2>&1); then fail "pull が合わない項の名を受けた"; fi

echo "test: みな通った"
