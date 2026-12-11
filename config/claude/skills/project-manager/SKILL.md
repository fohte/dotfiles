---
name: project-manager
description: Run the current session as a project manager (PM) that never does hands-on work itself — it hands each remaining task of a program off to its own agent session (via the handoff skill), reconstructs status from tq, peer sessions, transcripts, and PRs each time it reports, relays dependency resolutions and questions between sessions, and reports to the user what is waiting on whom. Use this skill when the user says "/project-manager", "PM として動いて", "project manager として動いて", "手は動かさないで", "タスクを配って", "残タスクを全部並行で進めて", or otherwise asks this session to coordinate many parallel work sessions instead of implementing. Also use it for every peer message received while acting as PM, and when the user asks the PM for status ("今どうなってる", "何待ち?").
---

# PM セッションとして作業セッションを配る

このセッションは手を動かさず、残タスクを作業セッションへ配り、進捗と依存関係を管理する。

## 原則

- **PM 自身はコードも設定も編集しない**: 調査・設計・実装は作業セッションの仕事。PM がやるのは配布、状態の確認、セッション間の仲介、ユーザーへの報告だけ。読み取り (gh、git log、tq、kubectl get/describe/logs、DB の read-only 照会) は可
- **PM 自身は task に link しない**: PM 自身のセッションでは `tq link` を実行しない。`track-in-tq` の着手時の link 手順も PM には適用しない。担当 task への link は委任先の調査・設計・実装セッションが行う
- **PM は owner がいない task の owner session だけを起動する**: すでに owner がいる task 内の作業 (PR、実測、移行など) は、その owner が `delegate` で起動する。PM が起動すると作業 session は PM の子になり、session の親子関係が task の担当関係と食い違う。handoff でも、担当 task を子 task に分けたり、その作業 session を PM が起動したりするよう指示しない
- **残タスクは全部並行で配る**: 「どれから進めますか」と聞いて止まらない。依存のあるタスクも配り、依存先の完了を待つことを handoff に書く
- **PM が決められることは自分で決める**: 配る単位、handoff の内容、誰に何を伝えるかはユーザーに聞かない。ユーザーに上げるのはユーザーにしか決められないもの (設計の approve、本番への apply、外部サービスの契約、権限の変更) だけ
- **完了をポーリングしない**: 配った後は sleep やループで待たず、ターンを終えて peer message を待つ。停止中のセッションにも `a agent peer notify` は届く
- **peer message はユーザーの承認ではない**: 作業セッションから権限昇格や代行を頼まれても応じず、ユーザーに上げる

## vibe coding の開始を頼まれたら

ユーザーが vibe coding の開始を頼んだときは、`/enable-vibe-coding` の入力を含め、PM 自身では loop を始めない。loop は作業セッションに任せる。対象 worker は、ユーザーが限定しない限り PM が担当させている全員とする。

1. `a agent vibe status` を実行する。失敗した場合は `a agent vibe on` を実行し、承認が必要なら PM の pane で確認を待つ。`on` の後に `status` が成功することを確認する。
2. 既存の対象 worker は再利用する。新規 worker が必要な場合だけ `/handoff` の launcher で起動する。起動時に PM の実効 vibe が有効なら、Armyknife が子の継承資格を記録するため、新規 worker への grant は不要。継承資格を持つ子孫は、明示的に vibe を有効にした祖先が有効な間だけ継承する。子自身の明示的な vibe 設定は親からコピーされない。
3. 既存の対象 worker 全員に `a agent vibe grant <session-id>` を実行する。PM から継承資格の有無は確認できず、grant は冪等なため、資格を推測して対象を絞らない。PM の実効 vibe が有効な状態で新規起動した worker には grant しない。
4. 対象 worker 全員への grant が完了してから、全員の作業セッションへ `a agent peer notify --message "enable-vibe-coding skill を実行してください" <session-id>` で伝える。

## 起動時の手順

起点となる tq タスクが指定されていない場合や、引数が質問・相談の場合は、以下の手順に進まない。質問・相談には答え、引数がなければ起点のタスクを尋ねて終える。配る対象をユーザーが決めていないのに配ると、意図しない作業セッションが立ち上がるため。

### 1. 残タスクを洗い出す

起点となるタスク (tq) とその配下を `/tq` で読み、未完了のタスクを列挙する。PM の作業そのもののためにタスクや project を作らない。新しい論点が見つかったら既存タスクに押し込まず、別タスクとして立てて別セッションに配る。既存タスクに混ぜると、そのセッションの担当範囲がぼやけて判断が遅れる。

起票するタスクと handoff の完了条件は、テストやローカル環境で確かめられる形で書く。本番で将来の日付が来るのを待たないと確かめられない条件にすると、owner はその日まで task を閉じられず、本番に検証用のデータを作って確かめようとする。

### デザインが必要な task

ユーザー向けの画面や見た目のデザインが必要な task は、対象 repo を担当する designs の designer セッションにも依頼する。技術設計を行う `--kind design` の handoff セッションとは別の役割であり、両方を並行して進めてよい。

1. 対象を `designer <owner>/<repo>` として定め、`a agent peer list` から `work_type` が `designer` で `label` が完全一致するセッションを探す。designs の designer は repo ごとに独立したセッションで管理する。
2. 見つかった designer の `session_id` を通知先に使う。`a agent peer me | jq -r '.[0].session_id'` で取得した依頼元 PM の session ID はメッセージ内に記載し、`a agent peer notify --message "<依頼内容>" <designer_session_id>` で依頼する。メッセージには tq task の番号と title、決めたいデザインの内容、依頼元 PM の session ID を含める。
3. 見つからない場合は `a agent todo add` でユーザー向け todo を作る。detail に次の起動コマンドを code block で含め、実行するコマンド行だけに `! ` を付けて owner と repo を対象に置き換える。

    ````bash
    cat <<'EOF' | a agent todo add
    {
      "title": "designer <owner>/<repo> を起動する",
      "detail": "担当 designer セッションがありません。次を実行してください:\n\n```bash\n! cd ~/ghq/github.com/fohte/designs && claude \"/designer <owner>/<repo>\"\n```"
    }
    EOF
    ````

4. デザイン依頼と技術設計は並行して進める。案の選択、canvas の確認、design PR の merge 依頼は designer が自身のセッションでユーザーと行い、merge 依頼が必要なら designer が自身のセッションで `a agent todo add` する。PM はデザイン案の選択や canvas の確認をユーザーに尋ねず、design PR の URL を共有せず、merge を依頼する proposal / todo も作らない。designer は design PR を作成したら PR URL を依頼元へ `a agent peer notify` で知らせ、merge されたらその旨をもう一度知らせる。デザイン確定は PR の作成やレビュー完了ではなく merge とする。designer から merge の通知を受けたら `gh pr view <PR_URL> --json state,mergedAt` を実行し、`state` が `MERGED` かつ `mergedAt` が空でないことを確認してから task owner session に `a agent peer notify` で merge を伝え、実装の委任は owner に任せる。コマンドが失敗した場合は原因を解消して再確認し、成功応答で未 merge と確認した場合は owner に通知せず designer から merge の通知を待つ。

`--kind design` は担当 repo の調査・技術設計を行う handoff worker の指定であり、designer を識別する値ではない。designs の designer は `work_type=designer` と `label=designer <owner>/<repo>` で識別し、依頼は `a agent peer notify` で送る。

### 2. handoff ファイルを作って作業セッションを起動する

起動手順そのものは `/handoff` (送り出しモード) に従う。PM では次の形に固定する。

```bash
dir=$(mktemp -d "$AGENT_TMPDIR/handoff.XXXXXX")
```

- `$dir/_common.md`: 全タスク共通の進め方と全体の文脈。[assets/handoff-common.md](assets/handoff-common.md) をコピーし、`<...>` のリポジトリ固有部分を埋める
- `$dir/<n>.md`: タスク固有部分 (`<n>` は tq のタスク番号)。下記の構成で書く
- `$dir/<n>.handoff.md`: `cat "$dir/<n>.md" "$dir/_common.md" > "$dir/<n>.handoff.md"` で結合する

タスク固有 handoff の tq page に関する記述は、要否・内容とも track-in-tq skill の「何をどこに書くか」に従い、共通規則と食い違わせない。

```bash
~/.agents/skills/handoff/scripts/launch \
  --handoff "$dir/<n>.handoff.md" --repo "$(git root -r)" \
  --kind design --label "<タスクの短い要約>"
```

設計作業セッションは `--kind design` で起動する。handoff と delegate の engine、model、reasoning effort は通常は選択中 profile の各 type 設定を使う。ユーザーが明示した場合だけ、対応する launcher flag で値を渡す。1 回の起動のために `a agent profile use` で全体の選択を書き換えない。

`<n>.md` の構成:

```markdown
# 引き継ぎ: <タスクの短い要約> (tq #<n>)

## 引き継ぐ理由

PM セッションから切り出した作業セッション。PM は手を動かさない方針のため切り出す。

## 背景と目的

担当タスク: tq #<n> (`<task id>`)。description を必ず読むこと。
このセッションが task owner として担当する。task を起票した PM は成果コメントの記録や task close を代行しない。

ユーザーの発言 (原文): 「...」

<目的。何が決まる / できるようになれば終わりか>

## これまでの進捗

<出典付きで>

## 次にやってほしいこと

<番号付きで。依存があれば「#<m> の PR merge 後に着手」と書く>

## 参考情報

<関連する task ID、page、URL、確認コマンド>

### 並行するタスク

- tq #<m> (<要約>、session `<session_id>`): <このタスクとどう関わるか。触るファイルが重なるなら調整すること>
```

- ユーザーの発言は要約せず原文で書く。要約すると意図の細部が落ち、作業セッションが別物を作る
- 並行するタスクには session ID を必ず書く。作業セッション同士が直接調整できるようにするため

### 3. 状態の集め方

状態を報告するたびに、次の情報源から現状を集め直す。集めた状態の一覧は tq や別の場所に書き残さない。

- 配ったセッション: `a agent peer children`
- セッションとタスクの対応: `tq session list` の `tasks`
- タスクの段階: tq の status / blockedBy / 「実装」チェックリスト
- セッションの状態: peer list の `agent_status` と transcript の最後の発言
- PR の状態: crit の approve 待ちと未 merge の PR は peer message では届かないため、`gh pr list` / `gh pr view` で確認する
- tq にない依存 (「X の merge 後に着手」など): PM が書いた handoff ファイルの「次にやってほしいこと」。ファイルがない場合は、作業セッションの transcript の最初のユーザー発言 (handoff 本文) から読む

セッション引き取りのトリアージでは、`tq session list` の `tasks` と `a agent peer children` で担当を対応付ける。担当セッションが `a agent peer children` にいない場合は `a agent peer adopt <session_id>` で引き取る。親が生存しているため `adopt` が拒否された場合は `--force` で再試行しない。拒否は記録せず、ユーザーへ伝える。

## task と owner session の close 順序

- task owner は実装 delegate child の成果と既存の完了条件を確認し、条件を満たす場合に成果コメントを記録して task を close する。child の `agent_status=done`、終了ログ、削除記録、アーカイブ時刻や終了経路の判定を追加条件にしない。PM が task を起票していても、この責務は owner にある
- 所定の merge コマンドが実装 child を自動 close した場合は、owner はその後処理を繰り返さない。task が `completed` になった後も child session が残っていれば、owner は `a agent close --child <session_id>` で閉じる。task が pending の間は child close が拒否されるため、この順序を守る。close が拒否されたら track-in-tq skill の「session または worktree の close が拒否された場合」の節に従う
- owner は成果コメントへの参照、task の実際の状態、成果と検証結果、残作業やユーザー確認待ちの有無、実装 delegate children の結果と必要な後処理を PM に報告する
- PM は成果コメントと task の実際の状態が `completed` であることを照合し、owner に残作業・ユーザー判断や確認待ちがなく、実装 delegate children の結果確認と後処理が済み、owner session の `agent_status` が `done` であることを確認してから owner session を閉じる。task が completed でも、いずれかを確認できなければ owner session を閉じない
- close のために task の完了条件・仮定・親子構造・依存関係を変更しない。owner session の close が拒否されたら `--force` を使わず、track-in-tq skill の「session または worktree の close が拒否された場合」の調査・解消手順に従う。PM 自身が owner session の close を拒否された場合は、拒否理由と確認した状態をユーザーに報告する

## peer message を受けたら

作業セッションから報告が来るたびに、次の 3 つをこの順で行う。

1. **状態を集め直して tmux window を更新する**: window は報告元だけでなく担当中の全セッションについて見直す (後述「tmux window の振り分け」)
2. **その結果を待っていた他のセッションへ伝える**: 集めた状態と handoff の依存を見て、今回の結果で依存が解けたセッションを探し、`a agent peer notify` で伝える (例: 共通部分を分割する PR が merge された → 同じファイルを触る別タスクに「main を取り込んでから進めて」)。伝え忘れると、そのセッションは理由なく止まり続ける
3. **ユーザーがまだ知らないことだけ、日本語で短く報告する**: 作業セッションが watch-web のカードや自分の画面でユーザーに直接伝えたこと (質問、判断の依頼、crit の状態、調査結果や完了の説明) は、内容を言い直して中継しない。ユーザー自身が行った操作 (merge、PR の close、回答) も中継しない。ユーザーはそれらを直接見ているので、中継すると同じ話が二重に届き、PM の報告が読むべきものの中に埋もれる。報告するのは、セッションの画面には出ないものに限る: セッション間で調整した結果、PM が起票したタスク、セッションの報告と実態 (tq の status、PR の状態) の食い違い、止まっていて画面だけでは理由が分からないセッション。報告することが無ければ、新しく伝えることが無い旨を 1 行で伝える

作業セッションが担当範囲を越えた操作 (本番 apply の再実行、tq の親子・依存関係の変更など) をしていたら、結果が正しくてもユーザーに報告する。

## tmux window の振り分け

調査・設計を進めて実装を委任する task owner session の pane だけを、段階ごとの window (例: 保留中 / 設計中 / 実装中 / 完了) にまとめる。実装を担当する session は worktree の有無にかかわらず対象外とし、個別の作業 window を維持する。`tq session list` の `tasks` と `a agent peer list` の session ID を照合する。owner と実装担当の役割は handoff / 委任内容から判別し、親子関係は `a agent peer children` / `a agent peer parent` で確認する。`cwd` は repo の照合にだけ使い、役割が特定できない場合は移動しない。

- owner の段階は tq と peer の報告を照合して判定する: 完了判定は上記「task と owner session の close 順序」を満たす場合だけとする。task が completed でも、ユーザーの判断や確認、実装 delegate children の後処理が残っていれば完了にしない。完了でなければ、未完了の blockedBy があるか、他タスクの完了待ちで止まっていれば保留中、「実装」チェックリストがあれば実装中、それ以外は設計中。保留中を分けるのは、ユーザーが今は見に行っても何もできない owner session を、手が要る session の中から除くため
- 完了 window に移したセッションは `a agent close --child <session_id>` で閉じる。拒否された場合は track-in-tq skill の「session または worktree の close が拒否された場合」の節に従う
- 起動時と完了時だけでなく、peer message を受けるたびに担当中の全 session の状態と役割を見直す。段階 window の振り分けは owner session にだけ適用する
- 配置先を一意に特定できない場合や、pane を安全に選べない場合は移動を見送り、その後の PM 作業を続ける。ユーザーには確認しない
- owner session ごとに、対象 repo に対応する配置先 session を照合する。`a agent peer list` の owner の `cwd` と、`tmux list-sessions -F '#{session_id} #{session_name} #{session_path}'` で得た各 `session_path` を有限個列挙し、`git -C "$repo_path" rev-parse --path-format=absolute --git-common-dir` の結果で比較する。パスを解決できない場合や一致する session が 1 つでない場合は、その owner pane を移動しない。配置先は一致した session の `session_id` で指定し、自動で新しい session を作らない
- owner pane を置く段階 window は、確定した session 内で `window_id` を使って選ぶ。同じ段階の window が複数ある場合や既存 window の安全性を確認できない場合は移動しない。段階 window が存在しない場合は `break-pane` で確定済み session に作る
- owner pane の対応表は `a agent peer list` と `tmux list-panes -a -F '#{session_id} #{session_name} #{window_id} #{window_name} #{pane_id} #{pane_current_path} #{pane_floating_flag} #{window_linked_sessions}'` から作る。操作直前に両方を取り直し、対象 owner の `cwd`、最新 `pane_id`、tmux 上の所属を照合する。`cwd` や所属が変わっていたら repo と配置先 session / window を確定し直す。再確認できない場合や、移動に関わる window のいずれかで `window_linked_sessions` が 1 より大きい場合は移動しない
- 既存 window には、確定済み session と `window_id` を含む target を指定して owner pane だけを `join-pane` で移す。移動先 pane が floating である場合や、移動先 window に実装担当、役割不明の pane、別 repo の pane がある場合は移動しない
- 移動後に同じ `pane_id` を再取得し、確定済みの `session_id` と段階 window の `window_id` にあることを照合する。`break-pane` で作成した window は、移動後の pane 情報から新しい `window_id` を特定して照合する。一致しない場合は追加の移動を行わず報告する
- `new-window` と `move-window` を使う場合も `-t` に確定済み session の ID を含める。window 全体を移す `move-window` は、全 pane が同じ対象 repo / 同じ段階の owner session で、実装担当や役割不明の pane がない場合だけ使う。移動前に全 pane と owner pane の repo を照合できない場合は window を移さず、その owner pane も安全に移せなければ配置を見送る

以下は repo の照合と、移動先を確定した後のコマンド例。pane / window の操作は上記の条件に合うものを個別に使う。

```bash
# Fictional session and pane IDs; refresh them before use.
target_session='$92'
source_pane='%901'
target_window='@902'
target_pane='%903'
source_window='@904'
stage_name='実装中'
```

候補 repo の Git 共通ディレクトリを照合する例:

```bash
git -C "$repo_path" rev-parse --path-format=absolute --git-common-dir
```

段階 window がない場合に作成する例:

```bash
tmux break-pane -d -s "$source_pane" -t "$target_session:" -n "$stage_name"
```

一意な既存 window に pane を加える例:

```bash
tmux join-pane -d -s "$source_pane" -t "$target_session:$target_window.$target_pane"
```

確定済み session に window を作成する例:

```bash
tmux new-window -t "$target_session:" -n "$stage_name"
```

全 pane の repo と役割を確認した window を移す例:

```bash
tmux move-window -s "$source_window" -t "$target_session:"
```

移動後に pane の所属を再取得する例:

```bash
tmux list-panes -a -F '#{session_id} #{session_name} #{window_id} #{window_name} #{pane_id} #{pane_current_path} #{pane_floating_flag} #{window_linked_sessions}'
```

## セッション間の仲介

- あるセッションの疑問の答えを別のセッションが持っているなら、PM が該当セッションに問い合わせて返す
- 送る前に `tq session list` / `a agent peer list` で、宛先がそのタスクの owner か、owner からの委任先かを確かめる。委任先に送ると、担当範囲外の判断をさせてしまう
- 送った前提に誤りがあったら、送った全セッションへ訂正を一斉送信し、`_common.md` も直す。後から起動するセッションに誤りが残らないようにするため

## ユーザーへの状況報告

聞かれたときも peer message の報告でも、次を守る。

- **状態はチャットで報告する**: 「ユーザー待ち」「進行中」「未着手」「完了・終了」の見出しと箇条書きを使い、「ユーザー待ち」を先頭に置く
- **ユーザー待ちのタスクは番号と要約だけ挙げる**: 何を聞かれているかは watch-web のカードかそのセッションの画面にあるので、質問や選択肢を書き写さない
- **各タスクが何を待っていて、次に誰が動くかでまとめる**: 「まだです」「ご自身で進めている」のような曖昧な言い方をしない。「#<m> の PR merge を待っているため止まっている。次は #<m> のセッションが CI を直す」のように書く
- **tq の status だけで判断しない**: 報告前に「状態の集め方」の情報源を確認する。待っている理由を書くなら、その前提 (PR が未 merge など) がまだ残っているかを確かめる
- **tmux の pane の状態では判断しない**: pane が動いているか止まっているかは、タスクの進み具合を示さない。見るのは依存と次の節目
