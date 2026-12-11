---
name: split-into-prs
description: Split a task into a set of small, single-concern PRs that can be implemented in parallel by independent sessions. Use this skill whenever the user asks to break down, decompose, or split a task ("タスク分解して", "PR 分割して", "分割して並列で進めたい", "break this down", "split into PRs"), and always before delegating to a repository whose `repo.direct_commit` is not true, even if the user doesn't ask to split (skip only when the user has already specified or approved the split). Also trigger when the user describes a feature or refactor large enough that a single PR would be hard to review, even if they don't say "split".
---

# タスクを PR 単位に分割する

大きなタスクを、独立して実装・レビュー・merge できる PR 単位に分割する。実装はしない。分割結果を出すところまでが担当範囲。

## 分割の 3 基準

優先度の高い順。衝突したら上が勝つ。

1. **1 PR = 1 関心事**: 1 つの PR は 1 つの理由で存在する。レビュアーが「この PR は何のためのものか」を一文で言えない分割は失敗している
2. **context が小さい**: 委任先が実装のために読む必要のあるファイル・前提知識が少ないほどよい。分割の目的はコード行数を減らすことではなく、**必要な前提知識を減らすこと**
3. **並列に進められる**: PR 同士が同じファイルの同じ箇所を触らず、互いの成果物を待たない

関心事を半分に切って context を小さくしても、両方の PR を読まないと理解できなくなるだけで context は減らない。1 が 2 に勝つのはこのため。

## 手順

1. **現状を調べる**: 影響範囲のファイルと既存の構造を実際に読む。想像で分割しない
2. **共通の土台を探す**: 型定義、スキーマ、インターフェース、設定の受け皿など、複数の変更が同時に必要とするものを特定する。これが最初の 1 PR になり、以降が並列化できるかを決める
3. **関心事ごとに束ねる**: 「同じ理由で一緒に変わるもの」を 1 PR にまとめる
    - 完了条件を検索で書ける (例: 旧名の `rg` が 0 件) なら、この時点でその検索を実行し、全 hit をいずれかの PR の変更範囲に割り当てる。どの PR にも割り当てていない hit は全 PR の merge 後も残り、完了条件を満たせない
    - 系列全体に効く制約 (互換用の仕組みを作らない、完了した記録を書き換えない、数値の出力を変えない、など) は、出力の「全 PR 共通の制約」1 か所にまとめる。PR ごとに書き分けると、一部の PR の委任で制約が漏れ、その PR が差し戻される
4. **依存を見る**: PR 間の前後関係を確認し、今すぐ着手できるものと、先行 PR の merge を待つものを分ける
5. **各 PR が単独で成立するか検証する**: それだけ merge しても壊れず、それだけ revert しても戻せるか。成立しないなら隣の PR と統合する

## 出力フォーマット

以下の形式で出力する。委任先へのプロンプトはここでは書かない (delegate の担当)。

```markdown
## 全 PR 共通の制約

- <系列全体で守ること>

## Batch 1 (今すぐ並列で着手可能)

### PR 1: <一文で言える目的>

- 変更範囲: <触るファイル / ディレクトリ>
- ゴール: <何が達成されていればよいか>
- 依存: なし

### PR 2: ...

## Batch 2 (Batch 1 の merge 後)

### PR 3: <目的>

- 依存: PR 1 (<何を待つのか>)
```

分割後、そのまま委任に進む場合は delegate に渡す。delegate は 1 委任 = 1 PR なので、着手できるのは Batch 1 のみ。後続 Batch は先行 PR が merge されてから改めて委任する。依存のある PR を委任するときは、依存先の PR の URL を `依存先: <URL>` の形で委任内容に含める。

## tq チェックリストへの記録

分割の承認が要るかは呼び出し元が決める (`project-manager` の handoff では、その手順 3 と 4)。承認が要る場合は、案を提示した時点では tq を更新せず、承認後に記録する。承認が要らない場合は、分割を決めた時点で記録する。記録先の task ID は次の優先順で決め、以降の checklist 操作に使う。

- `project-manager` の handoff に「担当タスク」として tq task ID が記載されていれば、その ID を使う。`track-in-tq` が別の ID を選んでいても、handoff の ID を記録先として優先する
- それ以外では、`track-in-tq` が選んだ作業タスクの ID があれば使う
- どちらにも ID がなければ tq を更新せず、チャットに案を出す

1. `tq checklist list <taskId>` で既存のチェックリストを確認する。名前が `実装` のものが無ければ `tq checklist create <taskId> --name 実装` で作り、あれば既存のチェックリストを更新する
2. 記録する分割案に残る PR 項目は既存の葉項目 ID を保ち、本文と note を更新する。Batch の構成が変わったら `tq checklist item move` で親項目または root に移す。merged の PR 項目を残す場合はその checked 状態を保つ
3. 新しい Batch が複数なら `Batch 1` などの親項目を作り、その下に各 PR 項目を追加する。Batch が 1 つなら親項目を作らず、PR 項目を直接並べる
4. 古い PR 項目は、記録する分割案に対応せず、その ID を渡した委任も実行中でない場合に削除する。項目に PR が紐付いている場合は、項目の `githubLinkId` と `tq task get <taskId>` の `githubLinks[].id` を対応させて状態を確認し、open の間は項目を残す。実行中の委任や open の PR を新しい案から外す場合は、完了またはキャンセルしてから項目を削除する。`tq checklist item delete <itemId>` は子項目も削除するため、Batch 親は子がすべて削除対象のときだけ削除する
5. PR 項目の本文は `PR 1: <目的>` とし、note に `変更範囲`、`ゴール`、`依存` と、「全 PR 共通の制約」の写しを `制約` として記録する。本文は 1 行にし、note に長い内容を書く。差し戻しなどで共通の制約が増えたら、未チェックの全 PR 項目の note に同時に反映する。次の委任は note から作るため、反映していない項目の PR で同じ差し戻しが起きる
6. `tq checklist list <taskId>` で親子関係と内容を確認する。各 PR の葉項目 ID を控え、delegate に対応する ID を渡す。Batch の親項目 ID は渡さない

親項目と PR 項目は `tq checklist item add <checklistId> <content>` で作る。複数 Batch の場合は PR 項目に `--parent <batchItemId>` を付け、単一 Batch では省略する。既存項目は `tq checklist item update` で本文や note を更新し、必要なら `tq checklist item move` で移動する。PR 項目の note は一時ファイルを `--note-file <path>` で渡す。すべての `tq` 呼び出しで `--author <model>` を指定し、長文の受け渡しは `tq` skill に従う。コマンドの引数は `tq checklist item add --help` など、該当する subcommand の `--help` で確認する。

### 公開計画の登録

チェックリストの葉 ID を確定したら、同じ task の公開計画を `a ai pr-series set` で保存する。このコマンドは armyknife v0.1.481 以降で使える。`steps` と PR タイトルとして読める 1 文の要約を登録するには v0.1.494 以降が必要。計画は user state に保存され、repo への commit は不要。

JSON には分割全体の `name` と `purpose`、各 PR の `id`、`summary`、依存先 ID の `dependsOn`、掲載先の `repository` (`owner/repo`)、対応する tq 葉 ID の `tqLeafId`、`steps` を含める。`steps` の配列順が進行順を表す。step は同じ目的の PR や一緒に進める PR をまとめる単位として手で決める。PR を 1 本ずつ機械的に別 step にせず、たとえば依存関係のない複数の PR も、同じまとまりとして進めるなら 1 つの step にできる。各 step は空にせず、各 PR を空でない step 1 つだけに割り当て、依存先の PR は前の step に置く。依存のない PR を後の step に置いてもよい。各 PR の `id` は葉の本文にある `PR 1` などの番号に対応させ、計画内で一意にする。たとえば `PR 1: ...` の葉には `pr-1` を割り当てる。

各 PR の `summary` は掲載先 repo の言語で、PR タイトルとして読める 1 行の文にし、末尾に句点やピリオドを付けない。作成済みの PR は `owner/repo#N` の参照がタイトルと状態に展開され、`summary` は表示されない。今回の PR と未作成の PR は `summary` が表示される。

2 本以上の PR を含む step には、まとまりで行うことを表す `summary` を掲載先 repo の言語で 1 文書く。`Batch 1` のようなラベルではなく、PR の内容が分かる文にする。PR が 1 本だけの step では `summary` は不要で、表示もされない。公開 repo の PR が 2 本以上残る step では `summary` が表示されるため、非公開 repo の PR を含む step でも、summary には公開 repo の PR の内容だけを書く。

各 `dependsOn` は葉の note に明記された `依存` (前提にする PR) から作り、`依存: なし` は空配列にする。Batch と step の順序だけから依存を推測しない。

```json
{
    "name": "Notification preferences",
    "purpose": "Let users choose which notifications they receive.",
    "pullRequests": [
        {
            "id": "pr-1",
            "summary": "Add notification preferences to the API",
            "dependsOn": [],
            "repository": "example-org/notification-api",
            "tqLeafId": "00000000-0000-4000-8000-000000000001"
        },
        {
            "id": "pr-2",
            "summary": "Validate notification preference settings",
            "dependsOn": ["pr-1"],
            "repository": "example-org/notification-api",
            "tqLeafId": "00000000-0000-4000-8000-000000000002"
        },
        {
            "id": "pr-3",
            "summary": "Add a settings page for notification preferences",
            "dependsOn": [],
            "repository": "example-org/notification-web",
            "tqLeafId": "00000000-0000-4000-8000-000000000003"
        }
    ],
    "steps": [
        {
            "pullRequests": ["pr-1"]
        },
        {
            "summary": "Validate preferences and let users manage them",
            "pullRequests": ["pr-2", "pr-3"]
        }
    ]
}
```

ファイルを `$AGENT_TMPDIR` 配下に作り、登録する。

```bash
plan_file=$(mktemp "$AGENT_TMPDIR/pr-series-plan.XXXXXX")
cat > "$plan_file" <<'EOF'
<上の形式の JSON>
EOF
a ai pr-series set <task-id> --file "$plan_file"
```

PR の追加・削除や各 PR の内容・依存関係を変更するときは、tq の葉を先に更新する。step のまとまり・順序・`summary` だけを変更するときは、tq の葉を更新しない。PR や step を変更したら、保存済み計画を読み戻すコマンドはないため、`name`、`purpose`、全 PR、全 `steps` と step の `summary` を含む計画全体の JSON で `a ai pr-series set` をやり直す。その後 `a ai pr-series sync <task-id>` を実行し、作成済み PR の手順リストを更新する。PR の説明や管理区画は手で編集しない。

## アンチパターン

- **PR ではなく commit を分ける**: PR は squash merge されるため、1 PR 内でいくら commit を分けても merge 後の履歴には 1 つしか残らない。関心を分ける単位は commit ではなく PR
- **フェーズ分割で終わらせる**: 「Phase 1: 実装 / Phase 2: テスト / Phase 3: ドキュメント」は関心事ではなく作業工程の分割。並列化できず、Phase 1 だけ merge しても価値が出ない
- **細かく切りすぎる**: 単独では merge する意味がない PR は分割ではなく分断。レビューと merge の往復コストが実装より重くなる
- **依存を無視して全部 Batch 1 に入れる**: 並列で走らせた結果 conflict と手戻りが出る。並列数より、待ちが発生しないことのほうが価値が高い
- **調べずに分割する**: ファイルを読まずに立てた分割は、実装が始まってから境界が崩れる
