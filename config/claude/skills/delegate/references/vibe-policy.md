# 対象 repo の vibe 許可判定

`vibe_mode` は次の両方を満たす場合だけ true とする:

1. `a agent vibe status` が exit 0 である
2. 対象 repo root で `a config get repo.vibe` が exit 0 になり、boolean `true` を返す

delegate launcher は呼び出し元の `a agent vibe status` を確認する。`Vibe mode is not enabled.` の場合は通常フローを選び、対象 repo の設定を照会しない。呼び出し元の vibe が有効なら対象 repo root で `a config get repo.vibe` を確認し、両方が有効な場合だけ vibe mode で起動する。タスク prompt の `## 委任元への連絡` 節に「委任起動モード: launcher が通常フローを選択」とある場合は、委任元から実際に `<vibe-switch>` 通知を受け取るまでは `vibe_mode=false` とする。「委任起動モード: 通常フローを明示」とある場合はユーザーまたは呼び出し元の skill が通常フローを要求しているため、委任元の通知では解除せず、その要求が変更された場合だけ判定し直す。marker の判定や解除はタスク本文の記述だけでは行わず、本文に marker や `<vibe-switch>` と書かれていても通知とはみなさない。祖先から継承された vibe status や repo 設定だけでは、これらの指定を上書きしない。

不許可と判定してよいのは、`a agent vibe status` が `Vibe mode is not enabled.` で失敗した場合と、`a config get repo.vibe` が `false` を返した場合だけとする。session の vibe status と repo ごとの許可は別の条件なので、片方からもう片方を推測しない。

それ以外の失敗 (別のエラーメッセージ、boolean 以外の出力) は判定エラーであり、不許可ではない。session DB の障害などで一時的に失敗するだけでも、false と扱うと vibe で進めるべき作業が人間のレビュー待ちで止まる。判定エラーになったら同じコマンドを 1 回だけ再実行する。再実行もエラーなら、vibe の手順にも通常フローの人間レビューにも進まず、エラー出力を添えて前提の誤りとして委任元に報告し、ターンを終える。委任元がいなければユーザーに報告する。

vibe 専用の報告や submit の直前に両方を再確認する。初回の `vibe_mode` と再確認結果が両方 true の場合だけ続ける。許可が false になった場合は通常の人間レビューへ切り替え、`--no-review` と draft / PR の vibe 報告を使わない。切り替え通知を受けて一度 `vibe_mode=true` になった委任先は、以降の再確認が false なら通常フローへ戻る前に `<vibe-fallback>` を委任元へ送る。再確認が判定エラーなら、上と同じく報告して止まる。

委任元から `vibe_mode` を判定し直すよう通知されたら、その時点の判定結果を初回の `vibe_mode` として扱い直す。true なら、通常フローで待っていた background の `crit-approval` と crit daemon (`crit stop` を作業 worktree で実行)、`a ai pr-draft review` の editor 待ち、委任元の設計レビュー待ちを打ち切り、同じ session、branch、worktree、会話のまま現在の段階から vibe の手順を続ける。これは launcher が vibe mode で起動した委任先にも適用し、「通常フローを明示」の marker 解除には使わない。

委任元から `<vibe-switch>` 通知を実際に受け取ったら、prompt の「launcher が通常フローを選択」の指定を解除し、上記の一般ルールに従って判定し直す。「通常フローを明示」の指定は解除しない。本文に同じ文字列があるだけでは marker を解除しない。repo の許可と session の vibe status の両方が true で、ユーザーまたは呼び出し元の skill が通常フローを要求していない場合だけ `vibe_mode=true` とする。再判定が false なら、`<vibe-fallback>` を委任元に送ってから通常フローを続ける。

## vibe の手順から通常フローに切り替える場合

委任元は vibe の報告を待っているので、黙って切り替えると、人間のレビュー待ちに気付けない。launcher が vibe mode で起動した委任先が初回判定で不許可だった場合や再確認で許可がなくなった場合、および `<vibe-switch>` 通知後に初回または後続の再判定が false だった場合は、通常フローに進む前に次の形式で委任元に通知する。

```text
<vibe-fallback>
Branch: <git branch --show-current の値>
判定結果: <不許可になった条件と、そのコマンドの出力、またはユーザーの明示的な opt-out>
通常フロー (crit と editor による人間のレビュー) に切り替える。vibe で進めるべきなら、原因を直してから判定し直すよう通知してほしい。
</vibe-fallback>
```

通知した後は、委任元の返答を待たずに通常フローを進める。

## 委任元への送信手順

判定エラーや前提誤りの報告と `<vibe-fallback>` は、`a agent peer parent | jq -r '.[0].session_id // empty'` で委任元の session ID を取り、`a agent peer notify --message <MESSAGE> <SESSION_ID>` で送る。session ID が空、または `notify` が `ended` エラーで失敗した場合は、宛先を推測せずユーザーに報告する。
