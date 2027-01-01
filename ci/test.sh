#!/bin/sh
# bin/export・bin/check-fragments・bin/pull・bin/om-mcp-headers・bin/om-mcp-write-headers の試験（glossary-server・OpenMetadata・GitHub は読まない）。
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
[ -z "$(find "$t/repo/dist/castlist/term-a.md" -perm 600)" ] || fail "断片が 600 になった（umask が漏れた）"
[ ! -e "$t/repo/dist/castlist/turn-b.md" ] || fail "In Review の断片を書いた"
head -n 1 "$t/repo/dist/castlist/term-a.md" | grep -q '^<!-- glossary: castlist.term-a 版 0.3 sha256:[0-9a-f]\{12\}' || fail "頭の行"
sed -n 2p "$t/repo/dist/castlist/term-a.md" | grep -qx '## 語 A {#term-a}' || fail "見出し"
tail -n 1 "$t/repo/dist/castlist/term-a.md" | grep -qx '別名: a-alias・b-alias' || fail "別名"

# export --check: 差が無ければ 0、手で直すと 1
GLOSSARY_ROOT="$t/repo" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null || fail "--check が差なしで落ちた"
cp -R "$t/repo" "$t/edited"
echo "手直し" >> "$t/edited/dist/castlist/term-a.md"
if GLOSSARY_ROOT="$t/edited" "$here/bin/export" --check --from "$here/ci/testdata/raw" > /dev/null 2>&1; then fail "--check が手直しを見逃した"; fi

# export: glossary-server を読む道（偽の curl）。2 頁をみな読み、nextToken を符号化し、Authorization を付けない
mkdir -p "$t/gs"
echo castlist > "$t/gs/glossaries.txt"
log="$t/curl.log"
PATH="$here/ci/testdata/gs:$PATH" FAKE_CURL_LOG="$log" GLOSSARY_SERVER_URL=http://gs.test \
  GLOSSARY_ROOT="$t/gs" "$here/bin/export" > /dev/null || fail "export が glossary-server の道で落ちた"
[ "$(jq -r '[.[].name]|join(",")' "$t/gs/terms/castlist.json")" = "term-a,term-c" ] || fail "2 頁目の項が写しに無い"
grep -q 'nextToken=a%2Bb%2F%3D' "$log" || fail "nextToken を符号化していない"
if grep -qi 'authorization' "$log"; then fail "読む口に Authorization を付けた"; fi
sed -n 2p "$t/gs/dist/castlist/term-c.md" | grep -qx '## 語 C {#term-c}' || fail "2 頁目の項の見出し"
head -n 1 "$t/gs/dist/castlist/term-c.md" | grep -q ' 版 1\.0 ' || fail "版の字"
[ "$(jq -c '.[0] | keys' "$t/gs/terms/castlist.json")" = '["description","displayName","fullyQualifiedName","name","status","synonyms","version"]' ] || fail "写しの欄"
echo nope > "$t/gs/glossaries.txt"
if PATH="$here/ci/testdata/gs:$PATH" FAKE_CURL_LOG="$log" GLOSSARY_SERVER_URL=http://gs.test \
  GLOSSARY_ROOT="$t/gs" "$here/bin/export" > /dev/null 2>&1; then fail "引けない用語集で止まらない"; fi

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

# export: リンクの書き戻し（本の頁を書いた用語集の断片だけ）と見張り
mkdir -p "$t/links/dist/castlist"
echo 'castlist https://ex.test/castlist/glossary.html' > "$t/links/glossaries.txt"
printf '<!-- glossary: castlist.term-b 版 0.1 sha256:000000000000（書き出した物。直すのは OpenMetadata で） -->\n## 語 B {#term-b}\n' > "$t/links/dist/castlist/term-b.md"
GLOSSARY_ROOT="$t/links" "$here/bin/export" --from "$here/ci/testdata/links" > /dev/null 2> "$t/links.err" || fail "書き戻しの export"
body=$(sed -n 4p "$t/links/dist/castlist/term-a.md")
expect='[a](#term-b) [b](/glossary/castlist.nope) [c](/glossary/other.x) [d](#fig) [e](api.md#put-使用量) [f](https://ex.test/castlist/api.html) [g](https://ex.test/castlist/x/y.html#z) [h](https://ex.test/castlist-foo/a.html#z) [i](#fig "t") [j](https://other.test/) [k](#term-c) [l](rel.md#x) [m](http://127.0.0.1:8808/glossary/castlist.term-b) [n](http://localhost:8808/glossary/castlist.term-b)'
[ "$body" = "$expect" ] || fail "書き戻し: $body"
jq -e '.[] | select(.name == "term-a") | .description | contains("(/glossary/castlist.term-b)")' "$t/links/terms/castlist.json" > /dev/null || fail "写しを書き戻した"
grep -qx 'export: OpenMetadata で届かないリンク: castlist.term-a → #term-c' "$t/links.err" || fail "見張り: OpenMetadata の #"
grep -qx 'export: OpenMetadata で届かないリンク: castlist.term-a → rel.md#x' "$t/links.err" || fail "見張り: OpenMetadata の相対"
if grep -q 'OpenMetadata で届かないリンク: .* → /glossary/' "$t/links.err"; then fail "見張り: /glossary/ を OpenMetadata で届かないとした"; fi
grep -qx 'export: 本で届かないリンク: castlist.term-a → /glossary/castlist.nope' "$t/links.err" || fail "見張り: 写しに無い name"
grep -qx 'export: 本で届かないリンク: castlist.term-a → /glossary/other.x' "$t/links.err" || fail "見張り: ほかの用語集"
grep -qx 'export: 本で届かないリンク: castlist.term-a → http://127.0.0.1:8808/glossary/castlist.term-b' "$t/links.err" || fail "見張り: 127.0.0.1"
grep -qx 'export: 本で届かないリンク: castlist.term-a → http://localhost:8808/glossary/castlist.term-b' "$t/links.err" || fail "見張り: localhost"
grep -qx 'export: 本で届かないリンク（断片の無い項）: castlist.term-a → #term-c' "$t/links.err" || fail "見張り: 断片の無い項"
if grep -q '→ #term-b$' "$t/links.err"; then fail "見張り: 前の断片が在る承認待ちの項を出した"; fi
GLOSSARY_ROOT="$t/links" "$here/bin/export" --check --from "$here/ci/testdata/links" > /dev/null 2>&1 || fail "書き戻した物で --check に差"
# 本の頁を書かない用語集は替えない
mkdir -p "$t/nolinks"
echo castlist > "$t/nolinks/glossaries.txt"
GLOSSARY_ROOT="$t/nolinks" "$here/bin/export" --from "$here/ci/testdata/links" > /dev/null 2>&1 || fail "本の頁の無い export"
sed -n 4p "$t/nolinks/dist/castlist/term-a.md" | grep -q '^\[a\](/glossary/castlist.term-b) ' || fail "本の頁の無い用語集を書き戻した"
# / で終わる本の頁（Starlight の頁など）を受け、同じ頁へのリンクを #<name>・#<印> に書き戻す（folder はその頁そのもの）
mkdir -p "$t/slash"
echo 'roster https://ex.test/roster/glossary/' > "$t/slash/glossaries.txt"
GLOSSARY_ROOT="$t/slash" "$here/bin/export" --from "$here/ci/testdata/slash" > /dev/null 2> "$t/slash.err" || fail "/ で終わる本の頁を受けない"
body=$(sed -n 4p "$t/slash/dist/roster/term-a.md")
expect='[a](#term-b) [b](#term-b) [c](#fig "t") [d](https://ex.test/roster/glossary/) [e](https://ex.test/roster/glossary) [f](https://ex.test/roster/other/#x) [g](https://ex.test/castlist/glossary.html#session)'
[ "$body" = "$expect" ] || fail "/ で終わる頁の書き戻し: $body"
sed -n 4p "$t/slash/dist/roster/term-b.md" | grep -qx '\[a\](#term-a)' || fail "/ で終わる頁の同じ頁のリンク"
[ ! -s "$t/slash.err" ] || fail "/ で終わる頁で見張りが出た: $(cat "$t/slash.err")"
GLOSSARY_ROOT="$t/slash" "$here/bin/export" --check --from "$here/ci/testdata/slash" > /dev/null 2>&1 || fail "/ で終わる頁で --check に差"
# 本の頁の欄の形が違えば止まる
for bad in 'http://ex.test/castlist/glossary.html' 'https://ex.test/' 'https://ex.test/castlist//' 'https://ex.test/castlist/glossary' 'https://ex.test/castlist/glossary.html#x' 'https://ex.test/castlist/glossary/#x' 'https://ex.test/castlist/glossary.html extra'; do
  mkdir -p "$t/badbook"
  echo "castlist $bad" > "$t/badbook/glossaries.txt"
  if GLOSSARY_ROOT="$t/badbook" "$here/bin/export" --from "$here/ci/testdata/links" > /dev/null 2>&1; then fail "本の頁の形を受けた: $bad"; fi
done

# export: 書き出さない用語集の守り。公開の repo に見立てた写し（$t/pub）の script で試す。用語集と項の名は作り物
mkdir -p "$t/pub/bin" "$t/pubraw" "$t/priv"
cp "$here/bin/export" "$t/pub/bin/export"
echo hidden-app > "$t/pub/private-glossaries.txt"
printf 'castlist\nhidden-app\n' > "$t/pub/glossaries.txt"
cp "$here/ci/testdata/raw/castlist.json" "$t/pubraw/castlist.json"
printf '[{"name": "term-x", "entityStatus": "Approved", "version": 0.1, "description": "d"}]\n' > "$t/pubraw/hidden-app.json"
# 一覧の名を glossaries.txt に書くと、何も書かずに 1（前の行の用語集も書かない）
if "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2> "$t/pub.err"; then fail "書き出さない用語集を公開の repo に書いた"; fi
grep -q '^export: hidden-app は書き出さない用語集' "$t/pub.err" || fail "書き出さない用語集の訳が出ない"
[ ! -e "$t/pub/terms" ] || fail "書き出さない用語集で止まる前に写しを書いた"
if "$t/pub/bin/export" --check --from "$t/pubraw" > /dev/null 2>&1; then fail "--check が書き出さない用語集を通した"; fi
# GLOSSARY_ROOT がこの repo そのものを指しても止まる（絶対の path・相対の path・symlink）
if GLOSSARY_ROOT="$t/pub" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "GLOSSARY_ROOT が自分の repo（絶対）で通った"; fi
if (cd "$t/pub" && GLOSSARY_ROOT=. bin/export --from "$t/pubraw" > /dev/null 2>&1); then fail "GLOSSARY_ROOT が自分の repo（相対）で通った"; fi
ln -s "$t/pub" "$t/publink"
if GLOSSARY_ROOT="$t/publink" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "GLOSSARY_ROOT が自分の repo（symlink）で通った"; fi
[ ! -e "$t/pub/terms" ] || fail "自分の repo を指す GLOSSARY_ROOT で写しを書いた"
# この repo の中の folder を指しても止まる
mkdir -p "$t/pub/sub"
echo hidden-app > "$t/pub/sub/glossaries.txt"
if GLOSSARY_ROOT="$t/pub/sub" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "GLOSSARY_ROOT が自分の repo の中の folder で通った"; fi
[ ! -e "$t/pub/sub/terms" ] || fail "自分の repo の中の folder に写しを書いた"
# この repo の別の clone・worktree（private-glossaries.txt を持つ folder）と、その中を指しても止まる。一覧は書く先の物も読む
mkdir -p "$t/pub2/sub"
echo hidden-app > "$t/pub2/glossaries.txt"
echo hidden-app > "$t/pub2/sub/glossaries.txt"
echo hidden-app > "$t/pub2/private-glossaries.txt"
if GLOSSARY_ROOT="$t/pub2" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "別の clone への書き出しが通った"; fi
if GLOSSARY_ROOT="$t/pub2/sub" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "別の clone の中の folder への書き出しが通った"; fi
printf '[{"name": "term-y", "entityStatus": "Approved", "version": 0.1, "description": "d"}]\n' > "$t/pubraw/other-app.json"
echo other-app > "$t/pub2/glossaries.txt"
echo other-app > "$t/pub2/private-glossaries.txt"
if GLOSSARY_ROOT="$t/pub2" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "書く先の一覧だけに在る名を通した"; fi
[ ! -e "$t/pub2/terms" ] || fail "別の clone に写しを書いた"
# 書く先がほかの folder なら通る（使う側の repo が直に書き出す）
echo hidden-app > "$t/priv/glossaries.txt"
GLOSSARY_ROOT="$t/priv" "$t/pub/bin/export" --from "$t/pubraw" > /dev/null || fail "ほかの folder への書き出しが落ちた"
[ -e "$t/priv/dist/hidden-app/term-x.md" ] || fail "ほかの folder に断片が無い"
[ ! -e "$t/pub/terms" ] || fail "ほかの folder への書き出しで、公開の repo に書いた"
# 公開の用語集の項（承認待ちも）に、書き出さない用語集の項の名が出ていれば、その用語集を書かずに 1（リンクの先・説明の字・別名・表示名）
echo castlist > "$t/pub/glossaries.txt"
for leak in \
  '{"name": "term-a", "entityStatus": "In Review", "version": 0.1, "description": "[x](/glossary/hidden-app.term-x) を見る"}' \
  '{"name": "term-a", "entityStatus": "Approved", "version": 0.1, "description": "hidden-app.term-x と同じ"}' \
  '{"name": "term-a", "entityStatus": "Approved", "version": 0.1, "description": "d", "synonyms": ["hidden-app.term-x"]}' \
  '{"name": "term-a", "displayName": "hidden-app.term-x", "entityStatus": "Approved", "version": 0.1, "description": "d"}'; do
  printf '[%s]\n' "$leak" > "$t/pubraw/castlist.json"
  if "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2> "$t/pub.err"; then fail "書き出さない用語集の項の名を公開の写しに書いた: $leak"; fi
  grep -q '書き出さない用語集 hidden-app の項の名' "$t/pub.err" || fail "項の名の訳が出ない: $leak"
  grep -qx '  castlist.term-a' "$t/pub.err" || fail "項の名が出た項を並べない: $leak"
  [ ! -e "$t/pub/terms" ] || fail "項の名が出た用語集の写しを書いた: $leak"
done
# 当たらない形: 用語集の名だけ・ほかの語の一部・文の終わりの点
printf '[{"name": "term-a", "entityStatus": "Approved", "version": 0.1, "description": "hidden-app のこと。my-hidden-app.x は別物。URL は hidden-app. で終わる"}]\n' > "$t/pubraw/castlist.json"
"$t/pub/bin/export" --from "$t/pubraw" > /dev/null || fail "書き出さない用語集の名だけの文で止まった"
[ -e "$t/pub/dist/castlist/term-a.md" ] || fail "守りを通った断片が無い"
# 一覧の file が無ければ、守りは何も止めない（今の書き出しのまま）。一覧の行が合わなければ止まる
rm "$t/pub/private-glossaries.txt"
printf '[{"name": "term-a", "entityStatus": "Approved", "version": 0.1, "description": "hidden-app.term-x"}]\n' > "$t/pubraw/castlist.json"
"$t/pub/bin/export" --from "$t/pubraw" > /dev/null || fail "一覧の無い repo で止まった"
echo 'Bad Name' > "$t/pub/private-glossaries.txt"
if "$t/pub/bin/export" --from "$t/pubraw" > /dev/null 2>&1; then fail "一覧の合わない名を受けた"; fi
# この repo の一覧と glossaries.txt: 書き出さない用語集が glossaries.txt に無い
while read -r p _; do
  case $p in '' | \#*) continue ;; esac
  if grep -v '^#' "$here/glossaries.txt" | grep -q "^$p\([[:space:]]\|\$\)"; then fail "glossaries.txt に、書き出さない用語集が在る: $p"; fi
done < "$here/private-glossaries.txt"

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

# om-mcp-headers: token の file から header の JSON を出す。file が無い・空・空白入り・" 入りは 1 で、stderr に値を出さない
printf 'aaa.bbb-c_d.e\n' > "$t/jwt"
[ "$(GLOSSARY_OM_TOKEN_FILE="$t/jwt" "$here/bin/om-mcp-headers")" = '{"Authorization": "Bearer aaa.bbb-c_d.e"}' ] || fail "om-mcp-headers の JSON"
GLOSSARY_OM_TOKEN_FILE="$t/jwt" "$here/bin/om-mcp-headers" | jq -e '.Authorization | startswith("Bearer ")' > /dev/null || fail "om-mcp-headers の出力が JSON でない"
if GLOSSARY_OM_TOKEN_FILE="$t/nope" "$here/bin/om-mcp-headers" > /dev/null 2>&1; then fail "om-mcp-headers が無い file で 0"; fi
# どの locale でも、訳に file の path がそのまま出る（macOS の /bin/sh の bash 3.2 は、UTF-8 の locale で $f の直後の全角の字を変数の名に読む）
for loc in C en_US.UTF-8; do
  if LC_ALL=$loc GLOSSARY_OM_TOKEN_FILE="$t/nope" /bin/sh "$here/bin/om-mcp-headers" > /dev/null 2> "$t/err"; then fail "om-mcp-headers が無い file で 0（${loc}）"; fi
  grep -qF "読めない: $t/nope（" "$t/err" || fail "om-mcp-headers の訳に file の path が出ない（${loc}）"
done
: > "$t/empty"
if GLOSSARY_OM_TOKEN_FILE="$t/empty" "$here/bin/om-mcp-headers" > /dev/null 2>&1; then fail "om-mcp-headers が空の file で 0"; fi
for bad in 'aa bb' 'aa"bb' 'aa\\bb' "$(printf 'aa\rbb')"; do
  printf '%s\n' "$bad" > "$t/badjwt"
  if GLOSSARY_OM_TOKEN_FILE="$t/badjwt" "$here/bin/om-mcp-headers" > /dev/null 2> "$t/err"; then fail "om-mcp-headers が合わない token を受けた: $bad"; fi
  if grep -qF "$bad" "$t/err"; then fail "om-mcp-headers が token の値を stderr に出した"; fi
done

# om-mcp-write-headers: PAT が無ければ login して作り、使い回し、期限の 10 分前に作り直して前の PAT を取り消す。値を引数に載せない
printf 'pass word\n' > "$t/pw"
w() { PATH="$here/ci/testdata/omw:$PATH" FAKE_CURL_LOG="$t/wlog" FAKE_STATE="$t/wstate" GLOSSARY_OM_URL=http://om.test \
  GLOSSARY_OM_WRITER_PASSWORD_FILE="$t/pw" GLOSSARY_OM_WRITER_PAT_FILE="$t/pat" "$here/bin/om-mcp-write-headers"; }
[ "$(w)" = '{"Authorization": "Bearer pat.jwt.1"}' ] || fail "om-mcp-write-headers が PAT を作らない"
[ -n "$(find "$t/pat" -perm 600)" ] || fail "PAT の file が 600 でない"
[ "$(jq -r .id "$t/pat")" = id-1 ] || fail "PAT の id を控えていない"
[ "$(w)" = '{"Authorization": "Bearer pat.jwt.1"}' ] || fail "om-mcp-write-headers が PAT を使い回さない"
[ "$(cat "$t/wstate")" = 1 ] || fail "期限の内に PAT を作り直した"
jq '.expiry = (now * 1000 + 60000 | floor)' "$t/pat" > "$t/pat.tmp" && mv "$t/pat.tmp" "$t/pat"
[ "$(w)" = '{"Authorization": "Bearer pat.jwt.2"}' ] || fail "期限の近い PAT を作り直さない"
grep -qx 'id-1' "$t/wstate.revoked" || fail "前の PAT を取り消さない"
if grep -q -e 'pass' -e 'cGFzcyB3b3Jk' -e 'login.jwt' -e 'pat.jwt' "$t/wlog"; then fail "password か token が curl の引数に載った"; fi
# 1 分より古い錠（落ちた作り直しの残り）は消して作り直す
jq '.expiry = (now * 1000 + 60000 | floor)' "$t/pat" > "$t/pat.tmp" && mv "$t/pat.tmp" "$t/pat"
mkdir "$t/pat.lock" && touch -t 202001010000 "$t/pat.lock"
[ "$(w)" = '{"Authorization": "Bearer pat.jwt.3"}' ] || fail "古い錠で作り直さない"
[ ! -e "$t/pat.lock" ] || fail "錠が残った"
# OpenMetadata が手元の PAT を断れば（401。書く利用者を無効にして戻した後など）、期限の内でも作り直し、前の PAT を取り消す
: > "$t/wstate.checks"
echo pat.jwt.3 > "$t/wstate.dead"
[ "$(w)" = '{"Authorization": "Bearer pat.jwt.4"}' ] || fail "断られた PAT を作り直さない"
grep -qx 'id-3' "$t/wstate.revoked" || fail "断られた PAT を取り消さない"
[ "$(cat "$t/wstate.checks")" = 2 ] || fail "確かめの数（錠の前と後で 1 度ずつ）: $(cat "$t/wstate.checks")"
[ "$(w)" = '{"Authorization": "Bearer pat.jwt.4"}' ] || fail "作り直した PAT を使い回さない"
# 確かめが届かない時は、手元の PAT を返し、作り直さない
[ "$(FAKE_CHECK_DOWN=1 w)" = '{"Authorization": "Bearer pat.jwt.4"}' ] || fail "届かない時に手元の PAT を返さない"
[ "$(cat "$t/wstate")" = 4 ] || fail "届かない時に PAT を作り直した"
# 401 でない誤り（500 など）も、手元の PAT を返し、作り直さない
[ "$(FAKE_CHECK_CODE=500 w)" = '{"Authorization": "Bearer pat.jwt.4"}' ] || fail "500 の時に手元の PAT を返さない"
[ "$(cat "$t/wstate")" = 4 ] || fail "500 の時に PAT を作り直した"
if grep -q -e 'pass' -e 'cGFzcyB3b3Jk' -e 'login.jwt' -e 'pat.jwt' "$t/wlog"; then fail "password か token が curl の引数に載った（確かめ）"; fi
rm "$t/pat"
if FAKE_LOGIN_FAIL=1 w > /dev/null 2> "$t/err"; then fail "login に落ちても 0"; fi
grep -q 'login できない' "$t/err" || fail "login に落ちた訳が出ない"
if GLOSSARY_OM_WRITER_PASSWORD_FILE="$t/nope" PATH="$here/ci/testdata/omw:$PATH" FAKE_CURL_LOG="$t/wlog" FAKE_STATE="$t/wstate" \
  GLOSSARY_OM_WRITER_PAT_FILE="$t/pat" "$here/bin/om-mcp-write-headers" > /dev/null 2> "$t/err"; then fail "password の file が無くても 0"; fi
grep -qF "読めない: $t/nope（" "$t/err" || fail "password の file が無い訳に path が出ない"

# glossary-mcp-headers: 読む口は token が要らない。空の header の JSON を出す
[ "$("$here/bin/glossary-mcp-headers")" = '{}' ] || fail "glossary-mcp-headers の JSON"

# glossary-mcp-write-headers: token が無ければサインインして控え、使い回し、期限の 5 分前に取り直す。値を引数に載せない
printf 'pa"ss\\word\n' > "$t/gpw"
printf 'client123\n' > "$t/gclient"
# サインインを断らせる時は gfail=1（関数の前の代入は、POSIX の sh では関数の後も残るので、ここで渡し直す）。
gfail=
gdown=
gcode=
g() { PATH="$here/ci/testdata/gsw:$PATH" FAKE_CURL_LOG="$t/glog" FAKE_STATE="$t/gstate" FAKE_LOGIN_FAIL="$gfail" FAKE_CHECK_DOWN="$gdown" FAKE_CHECK_CODE="$gcode" GLOSSARY_IDP_URL=http://idp.test GLOSSARY_SERVER_URL=http://gs.test \
  GLOSSARY_WRITER_PASSWORD_FILE="$t/gpw" GLOSSARY_WRITER_TOKEN_FILE="$t/gtoken" GLOSSARY_WRITER_CLIENT_ID_FILE="$t/gclient" "$here/bin/glossary-mcp-write-headers"; }
[ "$(g)" = '{"Authorization": "Bearer access.jwt.1"}' ] || fail "glossary-mcp-write-headers が token を取らない"
[ -n "$(find "$t/gtoken" -perm 600)" ] || fail "token の file が 600 でない"
[ "$(jq -c '[.AuthFlow, .ClientId, .AuthParameters.USERNAME, .AuthParameters.PASSWORD]' "$t/gstate.body")" = '["USER_PASSWORD_AUTH","client123","glossary-writer","pa\"ss\\word"]' ] || fail "サインインの本文（password の字は JSON に逃がす）"
grep -qx 'X-Amz-Target: AWSCognitoIdentityProviderService.InitiateAuth' "$t/glog" || fail "InitiateAuth の header"
[ "$(g)" = '{"Authorization": "Bearer access.jwt.1"}' ] || fail "glossary-mcp-write-headers が token を使い回さない"
[ "$(cat "$t/gstate")" = 1 ] || fail "期限の内に token を取り直した"
jq '.expiry = (now + 60 | floor)' "$t/gtoken" > "$t/gtoken.tmp" && mv "$t/gtoken.tmp" "$t/gtoken"
[ "$(g)" = '{"Authorization": "Bearer access.jwt.2"}' ] || fail "期限の近い token を取り直さない"
if grep -q -e 'pa"ss' -e 'access.jwt' "$t/glog"; then fail "password か token が curl の引数に載った（glossary-mcp-write-headers）"; fi
# 1 分より古い錠（落ちた取り直しの残り）は消して取り直す
jq '.expiry = (now + 60 | floor)' "$t/gtoken" > "$t/gtoken.tmp" && mv "$t/gtoken.tmp" "$t/gtoken"
mkdir "$t/gtoken.lock" && touch -t 202001010000 "$t/gtoken.lock"
[ "$(g)" = '{"Authorization": "Bearer access.jwt.3"}' ] || fail "古い錠で取り直さない"
[ ! -e "$t/gtoken.lock" ] || fail "錠が残った（glossary-mcp-write-headers）"
# glossary-server が手元の token を断れば（401。IdP の鍵・利用者を作り直した後など）、期限の内でも取り直す
: > "$t/gstate.checks"
echo access.jwt.3 > "$t/gstate.dead"
[ "$(g)" = '{"Authorization": "Bearer access.jwt.4"}' ] || fail "断られた token を取り直さない"
[ "$(cat "$t/gstate.checks")" = 2 ] || fail "確かめの数（錠の前と後で 1 度ずつ。glossary-mcp-write-headers）: $(cat "$t/gstate.checks")"
[ "$(g)" = '{"Authorization": "Bearer access.jwt.4"}' ] || fail "取り直した token を使い回さない"
# 確かめが届かない時・401 でない誤り（500 など）の時は、手元の token を返し、取り直さない
gdown=1
[ "$(g)" = '{"Authorization": "Bearer access.jwt.4"}' ] || fail "届かない時に手元の token を返さない"
gdown=
gcode=500
[ "$(g)" = '{"Authorization": "Bearer access.jwt.4"}' ] || fail "500 の時に手元の token を返さない"
gcode=
[ "$(cat "$t/gstate")" = 4 ] || fail "届かない・500 の時に token を取り直した"
if grep -q -e 'pa"ss' -e 'access.jwt' "$t/glog"; then fail "password か token が curl の引数に載った（確かめ）"; fi
# 改行の混じった token の控えは使わない（行ごとの照らしでは通ってしまう形）
printf '{"token":"aaa\\nbbb\" x","expiry":%s}' "$(($(date +%s) + 3600))" > "$t/gtoken"
[ "$(g)" = '{"Authorization": "Bearer access.jwt.5"}' ] || fail "形の合わない token の控えを使った"
# サインインできない・file が無い時は 1 で、訳を出す（値は出さない）
rm "$t/gtoken"
gfail=1
if g > /dev/null 2> "$t/err"; then fail "サインインに落ちても 0"; fi
gfail=
grep -q 'サインインできない（NotAuthorizedException' "$t/err" || fail "サインインに落ちた訳が出ない"
if grep -q 'pa"ss' "$t/err"; then fail "password を stderr に出した"; fi
[ ! -e "$t/gtoken" ] || fail "落ちたサインインで token の file を書いた"
if GLOSSARY_WRITER_PASSWORD_FILE="$t/nope" GLOSSARY_WRITER_TOKEN_FILE="$t/gtoken" GLOSSARY_WRITER_CLIENT_ID_FILE="$t/gclient" \
  "$here/bin/glossary-mcp-write-headers" > /dev/null 2> "$t/err"; then fail "password の file が無くても 0（glossary-mcp-write-headers）"; fi
grep -qF "読めない: $t/nope（" "$t/err" || fail "password の file が無い訳に path が出ない（glossary-mcp-write-headers）"
if GLOSSARY_WRITER_PASSWORD_FILE="$t/gpw" GLOSSARY_WRITER_TOKEN_FILE="$t/gtoken" GLOSSARY_WRITER_CLIENT_ID_FILE="$t/nope" \
  "$here/bin/glossary-mcp-write-headers" > /dev/null 2> "$t/err"; then fail "app client の id の file が無くても 0"; fi

echo "test: みな通った"
