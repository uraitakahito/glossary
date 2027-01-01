# release を出す

断片を書き出した PR を merge したら、バージョンの tag（`v1`・`v2` …。数だけを 1 つずつ上げる）を打つ。使う側の repo は、この tag で断片を引く。

1. main の今の commit に tag を付け、`roster push --tag v<数>` で push する（tag の commit が origin/main に在る時だけ push する）。
2. 出した tag は打ち直さない。直す時は次の数の tag にする。
3. 使う側の repo の検査（`check-fragments.yml`）は、新しい tag があると警告を出す。使う側のメンバーが、その repo の都合でバージョンを上げる。
