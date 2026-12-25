---
name: create-pr
description: Use this skill when creating or updating a Pull Request. This skill provides the workflow for drafting, reviewing, and submitting PRs using a ai pr-draft command. Also use when updating an existing PR's title and body.
---

# Create PR

以下の手順で PR を作成する。

**重要:** diff は「Base branch の解決」で定めた base ref と比較すること。default branch の ref は必ず remote (`origin/<default_branch>`) を使う。ローカルの default branch は古い可能性がある。

## Conditions

Resolve these before anything else. Values come from the `## Repository facts` list injected at session start. If the list is absent, or a value used below is `unset`, run `gen-claude-template context repo-facts` from the repo directory to print it. If a value is still `unset`, ask the user instead of continuing. Do not infer a value from anywhere else.

`references/` and `scripts/` below are relative to this skill's directory, `~/.agents/skills/create-pr/`.

Derived value:

- `english_output`: true when `repo.visibility` is `PUBLIC` **and** `repo.language` is not `ja`, otherwise false. `repo.visibility: PUBLIC` alone does not make it true.
- `vibe_mode`: resolve with `~/.agents/skills/delegate/references/vibe-policy.md`. Before each vibe-only report or submit, repeat both checks and continue only if the initial `vibe_mode` is still permitted.
- `body_only_update`: for a metadata-only update, identify the target PR with `gh pr list --head <branch> --state all --json url,baseRefName` and use that PR's `baseRefName`. Set this true only when the target PR matches the resolved base and the `git log` result captured before push in Step 0 is empty. A new PR, including a `--no-stack` flow, keeps this false even if a past PR exists for the branch. If a later step creates a commit (for example a code fix requested during the editor review), set it back to false and return to Step 0, because that diff has not been reviewed. Do not recalculate this value from the post-push log. Commits pushed earlier are deliberately not checked for approval, so a body fix after review-fix commits does not ask for approval again.

If the task directs a commit to an existing PR branch, use the direct-commit exception below and skip the PR-drafting flow. This prevents `submit` from changing that PR's title or body.

Read `references/draft-manual.md` before starting Step 1. It covers Steps 1, 2 and 4.

Apply every row below whose condition holds. The rows are independent of each other.

| Condition                                                      | Effect                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| -------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Task directs commits to an existing PR branch                  | Skip all PR drafting and submit steps; follow `既存 PR branch への直接 commit`. This takes precedence over the other rows.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| Repository instructions tell delegatees not to run self-review | Skip self-review in both normal and vibe flows, including its reviewer-result gates in Step 0. Follow the `commit` skill's instructions.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| `vibe_mode` is true                                            | Skip crit review, notify the delegator with the draft and wait for explicit approval before submitting with `--no-review`; report PR ready after Step 8 has checked feedback and drafted replies and the Step 7 CI condition is met (CI passes or only `vrt` fails). Keep self-review unless repository instructions tell delegatees not to run it, and keep CI monitoring. Even when `is_master_push_repo` is true, create a PR from the current branch and never push to the default branch. The section `Checkout していない branch の PR を更新する` overrides the draft notification, approval wait and PR ready report. |
| `body_only_update` is true                                     | Skip the diff crit review in Step 0: the PR already carries this diff, so there is nothing new to approve. The editor review in Step 3 still applies, unless `vibe_mode` is true in the section `Checkout していない branch の PR を更新する`.                                                                                                                                                                                                                                                                                                                                                                                |
| `english_output` is true                                       | Translation to English is required. The reference covers it in Step 4; Step 5 requires a Japanese-free title and body.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| `english_output` is false                                      | No translation happens.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `has_release_please` is `true`                                 | Rule 1 uses Conventional Commits; otherwise `<scope>: <description>`. `scripts/render-rules` already applies it when it prints the rules.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `scripts/find-pr-template` prints a template                   | The rules embed it as the PR structure; otherwise they use the default Why/What structure. `scripts/render-rules` already applies it.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| ... and the template contains `Design decisions`               | The rules include Rule 9; otherwise there is no Rule 9. `scripts/render-rules` already applies it.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |

## 既存 PR branch への直接 commit

タスクが既存 PR の branch に直接変更を commit し、その PR を継続して使うよう指定している場合は、この skill の PR 作成・更新手順を実行しない。指定された既存 branch で変更を commit・push し、依頼元 skill の review/report 手順に従う。`a ai pr-draft submit` は既存 PR の title と body を更新するため実行しない。

## Step 0 より前の upstream 同期

同期または Base branch の解決で作業を止める場合、`vibe_mode` では前提の誤りとして委任元に報告する。

GitHub は下段 PR の merge 後に上段 PR の remote branch を rebase して base を付け替えるため、upstream が `origin/<現在の branch>` の場合だけ、diff、crit review、push の前にローカル branch を同期する ([GitHub docs](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/merging-stacked-pull-requests))。

```bash
branch=$(git branch --show-current)
upstream_remote=$(git config --get "branch.$branch.remote" || true)
upstream_merge=$(git config --get "branch.$branch.merge" || true)
if [[ "$upstream_remote" == "origin" && "$upstream_merge" == "refs/heads/$branch" ]]; then
  git pull --rebase=merges
fi
```

`--rebase=merges` にするのは、base を取り込んだマージコミット (`sync-base-branch` skill が作る) を残すため。upstream が HEAD の祖先なら、マージコミットは書き直されずにそのまま残る。素の `--rebase` はマージコミットを捨て、merge で入った base 側のコミットを 1 つずつ積み直すので、取り込む変更がなくても merge 時に解消した競合が再び起きる。

upstream がない場合、別の branch、または別 remote を指す場合は同期しない。`git pull --rebase=merges` が失敗したら作業を止め、エラー内容を報告する。作業ツリーの変更が原因なら、変更を commit または stash してから再実行する。

## Base branch の解決

下段 PR の branch はユーザーまたは委任元が指定した場合だけ、`~/.agents/skills/create-pr/scripts/resolve-base --parent-branch <branch>` に渡す。次項に該当する場合を除き、それ以外は option なしで script を実行する。

open PR branch から別の修正 branch を作り、default branch 向けに新しい PR を作成する場合は、ancestry による stack 自動検出を避けるため `~/.agents/skills/create-pr/scripts/resolve-base --no-stack` を使う。`--no-stack` は default branch を選び、`stack_parent_branch` と `stack_parent_pr_number` を `null` にする。`--parent-branch` と同時には指定しない。既存 PR branch へ直接 commit する作業にはこの手順を使わない。

成功時は stdout の JSON から次の値を使う。判定を git / gh コマンドで組み直さない。

- `base_branch`: diff、crit review、`review-draft`、submit で使う PR の base branch
- `base_ref`: diff と crit review で使う `origin/<base_branch>`
- `stack_parent_branch` / `stack_parent_pr_number`: 新しい PR を open PR に積む場合の branch と PR 番号。stack しない場合は両方 `null`

script が非 0 で終了したら作業を止め、stderr の理由を報告する。

各 step では次の値を使う。

| 用途                | 指定                                                                                                                                 |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| diff と crit review | default branch では crit の自動検出を使い、それ以外では `base_ref` を `crit-approval-review` に明示して渡す                          |
| `review-draft`      | default branch 以外なら `base_branch` を引数に渡す                                                                                   |
| `review` と submit  | `stack_parent_branch` がある新規 PR だけ `--base <stack_parent_branch>` を渡す。既存 PR の更新と default branch 向け PR では省略する |

## Checkout していない branch の PR を更新する

checkout していない branch の既存 PR の title / body だけを更新し、target branch に commit する変更がない場合に使う。自分の作業 branch の PR は、本文だけの更新でも対象外。コード変更を push する場合は target branch の worktree で通常の手順を使う。

まず PR の URL と base branch を取得する。

```bash
pr_url=$(gh pr view "$target_branch" --json url --jq .url)
base_branch=$(gh pr view "$target_branch" --json baseRefName --jq .baseRefName)
```

各 Step では target branch を明示する。

| Step | target branch を指定する方法                                                                                                                                                    |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0    | 実施しない (`body_only_update` は常に true)。push する commit もない                                                                                                            |
| 1    | `render-rules --branch "$target_branch"` の出力に従って `a ai pr-draft new --branch "$target_branch"` で作成し、`draft-path --branch "$target_branch"` で draft path を取得する |
| 2    | `lint-draft.ts "$draft_path"` と `review-draft --branch "$target_branch" "$base_branch"` を実行する                                                                             |
| 3    | `a ai pr-draft review "$draft_path"` で editor review を行う                                                                                                                    |
| 4    | `references/draft-manual.md` の指示どおりに指摘を draft へ反映する                                                                                                              |
| 5    | `a ai pr-draft submit "$draft_path"` で既存 PR の title / body を更新する                                                                                                       |
| 6    | `link-tq-task --author <自分のモデル名> --branch "$target_branch"` を使う                                                                                                       |
| 7    | `gh pr checks "$target_branch" --watch` で CI を監視する                                                                                                                        |
| 8    | 通常の条件に従う                                                                                                                                                                |

`vibe_mode` が true なら、委任元の有無にかかわらず、この節では委任元への draft の通知、承認待ち、PR ready の報告をせず、次の Step を置き換える。

- Step 3: 実施しない (editor を開かない)
- Step 4: `english_output` が true の場合だけ、`steps.ready-for-translation` を true にして `references/draft-manual.md` の Step 4 の翻訳を行う
- Step 5: 直前に共通 policy を再確認し、`a ai pr-draft submit "$draft_path" --no-review` で更新する。許可がなくなっていた場合は、表の Step 3-5 を通常どおり実施する (`--no-review` は付けない)
- Step 8: 返信や resolve が必要なスレッドがある場合は、委任元がいても `check-pr-review` skill の委任元がいない場合の手順 (ユーザー確認と editor) を使う。PR ready を報告しないので、委任元向けの下書きは投稿されないまま残るため

## 開始時の宣言 (必須・最初の応答で実行)

create-pr skill を起動したら、**最初の応答で**適用される必須ステップを列挙し、これから実行する旨を宣言すること。宣言なしに Step 1 以降に進むのは禁止。

- Step 0: 未 push コミットの push (`commit` skill の push 手順に従う) と、branch の diff の crit レビュー (`crit-approval-review` skill)。`vibe_mode` と `body_only_update` では crit レビューを省く (`vibe_mode` では push のみ実施)
- Step 2: `lint-draft.ts` による機械的な検査と、文脈を持たないレビュアーによる PR body のレビュー
- Step 3-4: editor によるレビューと指示への対応。通常フローで実施し、`vibe_mode` では draft を添えて委任元へ通知し、明示的な承認を受けるまで submit しない (「Checkout していない branch の PR を更新する」節では同節に従う)

「小さい PR だから」「変更が単純だから」「明らかに問題ないから」「効率を優先したい」を理由としたスキップは禁止。これらは典型的な自己判断スキップシグナルで、検出したら必ず実行する。skill のテキストに「必須」「スキップ禁止」と書かれているステップを Claude 側の判断で省略しない。スキップしてよいのは、ユーザーが該当ステップを名指しで明示的に skip 指示した場合、Conditions の表や「Checkout していない branch の PR を更新する」節が省略を定めている場合 (`vibe_mode`、`body_only_update`、既存 PR branch への直接 commit)、またはリポジトリの指示が委任先に self-review を禁じている場合のみ。

## 0. push と diff の crit レビュー

self-review reviewer の完了状態による停止条件は、self-review を実行する場合に限り適用する。必須 reviewer が同じ engine で 1 回 retry した後も未評価、または結果が `invalid` / `partial` / `empty` なら、`push` / draft 作成 / `submit` のいずれにも進まない。

まず以下の `git log` を実行し、push 前の結果を Step 0 の判定に使う。
`vibe_mode` では `crit-approval-review` を実行しない。push と self-review は commit skill の手順に従う。
`self-review` はこの skill から直接呼び出さない。呼び出しは `commit` skill 側の責務とし、二重実行を避ける。

```bash
git log @{u}..HEAD --oneline
# upstream 未設定なら
# $base_branch は「Base branch の解決」で確定した branch 名に置き換えてから実行する
git log "origin/$base_branch..HEAD" --oneline
```

未 push のコミットがなければ push は不要。

上の `git log` に未 push のコミットがあれば `commit` skill の push 手順に従って push する。self-review は、commit skill に定める省略条件に該当する場合を除き、実行する。`body_only_update` は push 前の結果で判定し、push 後に確認し直したログで値を変えない。

`vibe_mode` でも `body_only_update` でもない場合は、push の要否にかかわらず `crit-approval-review` skill で base branch との diff をユーザーにレビューしてもらい、承認されるまで Step 1 に進まない。base ref は「Base branch の解決」の crit review の指定に従う。

通常フローでは承認後に `commit` skill の push 手順に従って loop 中の修正をまとめてコミット・push し、Step 1 に進む。`vibe_mode` と `body_only_update` では crit 承認を待たずに Step 1 に進む。

## 1. PR body のドラフトを作成する

ドラフトは **常に日本語で書くこと**。日本語の文体・表現については `yomiyasu` skill の規範に従う (非生物主語の解体、比喩動詞の具体化など)。

`references/draft-manual.md` の Step 1 に従う。

## 2. ドラフトのレビュー (必須・スキップ禁止)

`references/draft-manual.md` の Step 2 に従う。
`review-draft` の base は「Base branch の解決」の指定に従う。

## 3. レビュー

「Checkout していない branch の PR を更新する」節を `vibe_mode` で実行する場合は、この Step 以降にある委任元への draft の通知、承認待ち、PR ready の報告をせず、同節に従う。

`vibe_mode` では editor を開かず、draft を作成した後に委任元のレビューを待つ。`<vibe-draft-ready>` を送る直前に共通 policy を再確認し、初回判定時から許可が続いている場合だけ通知する。許可がなくなっていた場合は通常フローに戻り、crit review の承認を得て editor review を完了する。vibe 報告は送らない。委任元に `notify` してよいのは draft ready、PR ready、この指示の前提が誤っていると判明した場合、または vibe-policy が判定エラーの報告や通常フローへの切り替えの通知を指示する場合だけとする。進捗、質問、待ち状態は通知しない。通知後はターンを終えて委任元の返答を待つ。ただし `<vibe-fallback>` の後は vibe-policy に従い、返答を待たずに通常フローを進める。

draft ready は `~/.agents/skills/create-pr/scripts/notify-vibe draft-ready`、PR ready は `~/.agents/skills/create-pr/scripts/notify-vibe pr-ready <PR_URL>` で通知する。script が draft path、ブランチ名、HEAD SHA、チェックリスト項目 ID、委任元の session ID を取得して既定の形式を組み立て、通知する。チェックリスト項目 ID が無い場合は `none` を使う。親 session を解決できない場合や通知に失敗した場合は、script が非 0 で終了する。宛先を推測せずユーザーに報告する。前提誤りの報告は引き続き `vibe-policy.md` の手順で通知する。

通知後は `a agent status set wait "<repo-name> の PR draft をレビュー"` を実行して turn を止める (`<repo-name>` は `repo.name`)。`sleep` ツールやコマンドで turn 内に留まって待たない。委任元の返答は新しい turn として届く。返答で再開するまで待ち、再開後も承認なしに Step 5 へ進まない。

`vibe_mode` でない通常フローでは、次の `a ai pr-draft review` 手順で editor を開く。

`a ai pr-draft review [--base <stack_parent_branch>]` を **バックグラウンドで** (`run_in_background: true`) 実行。完了を待ち、exit code で判断する。

`--base` の指定は「Base branch の解決」に従い、再実行でも毎回渡す。watch-web から作る PR の base と stack には、`review` が下書きに記録したこの値だけが使われる。`review --base` には armyknife v0.1.1249 以降が必要で、古い `a` ではレビューが開かない。

- exit code 0 / 1: エディタが閉じた。0 は `steps` のいずれかが変わったこと、1 は変わらなかったことしか意味せず、**どちらも承認を意味しない**。次に進んでよいかは stdout を読んで Step 4 で判断する
- exit code 1 で stdout に `Watch-web ... failed` がある: watch-web の操作が失敗している。diff に `submit: true` があっても submit せず、失敗の理由をユーザーに伝えて watch-web のレビュー画面から再実行してもらう
- exit code 2: エディタが既に開いている。**追加アクションは不要**。ユーザーにエディタ上でファイルを読み込み直すよう伝える (例: Neovim なら `:e`)。再度 review コマンドを実行したり、エディタを閉じるよう促してはならない。ただし stderr が `--base` を未知の引数として拒否している場合は、エディタは開いていないので、`a` の更新が必要だとユーザーに伝える
- exit code 3: ターミナルエミュレータが起動できなかった (macOS スリープ中などで 10s 内に起動失敗)。ロックファイルは残らないので、ユーザーにターミナルが利用可能になってから再実行を依頼する。自動でリトライしてはならない (スリープ状態が解消されない限り再失敗するため)
- exit code 4: review pane がレビュー完了前に消えた (pane のプロセスが外部から kill されたなど)。ユーザーはまだレビューしていないので、承認の有無を判断せず同じコマンドをバックグラウンドで再実行する。再実行も exit code 4 で終わったら、それ以上は再実行せずユーザーに報告する
- exit code 5: submit するものが残っていない (watch-web から PR を作成した場合など)。diff に `submit: true` があっても Step 5 を実行せず、stdout の結果 (PR の URL など) を使って、作成済みの PR について Step 6 以降を続ける
    - `review` に `--base` を渡していた場合は、stack に入れられなかった警告が出力されないので、Step 6 の前に `gh api "repos/<owner>/<repo>/pulls/<番号>" --jq '{base: .base.ref, stack}'` で確認する。base が `stack_parent_branch` で `stack` があるか、下段 PR が merge 済みで base が default branch なら正常。それ以外は base と stack の状態を最終報告でユーザーに伝える。復旧 command は作らない

**polling 禁止**: バックグラウンドで起動した後は `<task-notification>` の完了通知が届くまで何もしない。`while`/`sleep` ループや出力ファイルの繰り返し読み取りで進捗確認してはならない。これは `a ai pr-draft review` だけでなく `a ai review wait` や `gh pr checks --watch` など本スキル内のすべてのバックグラウンドコマンドに共通。

## 4. ユーザーの指示に応じた対応

`vibe_mode` では Step 3 の委任元の返答に応じて対応する。

- 「draft にコメントを書いた」: 委任元が draft に直接コメントを書いている。コメントを重ねて追加せず、`references/draft-manual.md` の Step 4 で反映する。更新した draft を確認し、Step 3 に戻って `<vibe-draft-ready>` を再度送る。
- 「コードを直して」: 指摘に合わせてコードを修正し、`commit` skill の手順で commit と push を行う。Step 1 から draft を作り直す。
- 「承認」: `english_output` が true の場合は `references/draft-manual.md` の Step 4 で翻訳する。翻訳後は flag を false に戻し、title と body が英語であることを確認して Step 5 に進む。`english_output` が false の場合は翻訳せず Step 5 に進む。

以下の editor review の stdout 判定は `vibe_mode` でない通常フローに適用する。

**バックグラウンド実行の stdout を必ず読んでから分岐する。** stdout はエディタ編集前後の unified diff (無編集なら `(no edits)`) で、frontmatter の `steps` の変化とユーザーが本文に書き込んだコメントの両方が出る。review はエディタを開く前に `steps` を全て false に戻すので、exit code が 5 でなく、stdout に `Watch-web ... failed` もなければ、この diff だけで今どの段階かが確定する。submit は exit code を確かめた後に別のコマンドとして実行する。review の出力の確認と 1 つのコマンドにまとめると、結果を読む前に submit してしまう。

- diff に `submit: true` がある: Step 5 へ
- ない (`ready-for-translation: true` のみ、本文へのコメント、`(no edits)`): まだ途中段階。`references/draft-manual.md` の Step 4 の対応をして Step 3 に戻る。`submit: true` が出るまで何周でも回す

## 5. Submit

stack を作成するには armyknife v0.1.497 以降が必要。古い `a` は `--base` を受け付けても stack を作らず、警告も出さない。

```bash
a ai pr-draft submit [--base <stack_parent_branch>]
```

通常の submit は既存 PR がある場合に title と body を更新する。既存 PR branch への直接 commit が指定された作業では、前述の例外に従い submit しない。通常フローではユーザー承認済みの場合のみ submit する。
submit 直前に共通 policy を再確認する。初回判定時から許可が続いている場合だけ、Step 3 で委任元の明示的な承認を受けた後に `a ai pr-draft submit [--base <stack_parent_branch>] --no-review` を使う。それ以外は通常フローに切り替え、未実施の crit と editor review を終えて人間の承認を受けてから `--no-review` なしで submit する。
`english_output` が true のときは、title と body に日本語が含まれていないこと。

`--base` の指定は「Base branch の解決」に従う。
submit の `stderr` に stack 作成の警告が出た場合、submit 自体は成功しても PR は stack に入っていない。警告の内容と出力された command を確認し、条件に合う復旧方法だけを使う。

- 下段 PR が既存 stack の途中にある警告は復旧 command を出さない。この場合は command を作らず、stack に入らなかったことを報告する。
- stack の読み取りに失敗した警告では、まず出力された状態確認 command を実行する。下段 PR の状態は `gh api "repos/<owner>/<repo>/pulls/<下段 PR の番号>" --jq .stack` で確認し、`.position` と `.size` が等しければ最上段と判断する。stack がなければ作成 command、最上段なら追加 command のどちらか一方だけをユーザーに渡し、実行してもらう。agent が実行すると runok が deny する。最上段でなければ追加しない。
- `<stack_number>` などは実際の値に置き換える。command が出力されなかった場合は作らず、placeholder が残る command はユーザーに渡さない。

ユーザーから復旧 command の失敗が報告された場合は、推測した command で再試行せず、警告と出力された command を最終報告に含める。

公開計画が保存され、branch config に `x-tq-task-id` と `x-tq-checklist-item-id` の両方がある場合、submit が tq の葉への PR リンクと分割 PR の全体像の同期を行う。どれかの条件がない場合は自動処理を行わない。submit は同期に失敗しても成功扱いになるため、`stderr` に復旧コマンドが出た場合は表示どおりに実行する。

## 6. tq タスクへのリンク登録

公開計画があり、branch config に `x-tq-task-id` と `x-tq-checklist-item-id` の両方がある場合は submit が葉にリンクする。それ以外の場合はこの Step の手動リンクで補う。同じ PR を同じ葉に再度紐付けても既存の task link が使われるため、submit の自動リンク後も以下の手順を実行できる。

委任元が `branch.<name>.x-tq-checklist-item-id` に PR 項目 ID を残していれば、`tq checklist item update <itemId> --github <pr_url>` でその項目にリンクする。これにより tq task にも GitHub link が作られる。項目 ID が無い場合は、`branch.<name>.x-tq-task-id` に ID があればそれをタスクのリンク先にし、セッション側の結果で上書きしない。
branch の task ID は worktree 専用で、session は複数作業にまたがることがあるため、branch の task ID を `TQ_SESSION_ID` からの推定より優先する。

task ID の branch config が無いときは、このセッション (`$TQ_SESSION_ID`) にリンクされている tq タスクから決める。
複数件リンクされていても、そこに親子関係があるなら子が作業対象なので一意に決まる。
`tasks[]` の `parentId` が別の linked task の `id` を指していれば親子で、親は捨てて子 (葉) を残す。

```bash
~/.agents/skills/create-pr/scripts/link-tq-task --author <自分のモデル名>
```

リンクも branch config も無いなら何もしない。
葉が複数件残る (兄弟タスクが並んでいる) ときは、script が候補を表示して終了する。候補の title と PR の内容を突き合わせて自分で決め、`tq_task_id=<選んだ task ID>` を設定して同じ script を再実行する。
ユーザーに聞かない。
選んだ task と根拠は最後の報告に 1 行で書き、後から誤リンクを見つけられるようにする。
**黙って飛ばして PR 作成を完了扱いにしない。**

`--author` には自分のモデル名を渡す (`tq` skill 参照)。同じ PR をチェックリスト項目に再度紐付けても、tq は既存の task link を使って項目を更新する。別タスクにリンク済みの PR などで紐付けに失敗した場合は、script がエラーを返すので調査する。

## 7. CI 実行を監視

`gh pr checks --watch` で CI を監視。失敗したら調査・修正して再 push。
`vibe_mode` では CI が green になるか、`vrt` 以外の check がすべて green で `vrt` だけが失敗している状態になり、Step 8 も済ませた後に共通 policy を再確認する。初回判定時から許可が続いている場合だけ委任元へ報告する。許可がなくなっていた場合は vibe 報告を送らず、通常の人間レビューに委ねる。

`vrt` commit status 以外がすべて green で、`vrt` だけが失敗しているときも報告する。GitHub Actions の check 結果をすべて確認し、残る pending status がマージをブロックしない外部 commit status (例: informational な Codecov status) だけなら、`gh pr checks --watch` を止めて報告する。failed required check はブロックとして扱う。VRT 差分の確認と承認ラベルの付与は委任元が担うため、委任先はユーザーに VRT レビューを頼まず、`vrt-approved` を待たず、自分でも付けない。リポジトリの規約が「VRT 差分はユーザーにレビューを頼む」としていても、vibe ではこの報告がその依頼の代わりになる。

`~/.agents/skills/create-pr/scripts/notify-vibe pr-ready <PR_URL>` を実行する。script が PR URL、HEAD SHA、チェックリスト項目 ID、委任元の session ID を取得・組み立てて既定の形式で通知する。チェックリスト項目 ID が無い場合は `none` を使う。親 session を解決できない場合や通知に失敗した場合は、script が非 0 で終了する。宛先を推測せずユーザーに報告する。

通知後は `a agent status set wait "<owner>/<repo>#<number> をマージ"` を実行 (`<owner>`=`repo.owner`、`<repo>`=`repo.name`、`<number>`=PR URL 末尾の番号) して turn を止める。draft ready のときと同じく turn 内に留まって待たない。turn が続いている session は merge 後に `a agent close` で閉じられない。

差し戻しを反映して再 submit した場合も、同じ条件で同じ形式で再報告する。

## 8. レビューコメントを確認して対応する

**CI や bot のチェックが `pass` でもレビューコメントは付く。CI pass = レビュー指摘なし ではない。** submit 後は必ず `/check-pr-review` skill を実行し、CodeRabbit / Devin 等の自動レビューと人間のコメントを確認して対応する。

`check-pr-review` skill の中断・省略は禁止。
