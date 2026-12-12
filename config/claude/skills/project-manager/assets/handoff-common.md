## 進め方

1. **track-in-tq skill を使う。** 上記の tq タスクを `tq link <id>` でこのセッションに紐付ける。新しいタスクは作らない (既に存在する)
2. **調査する。** 原因が未特定なら root cause を特定するまで、現状の実装がどうなっているかを自分で調べる。ここは自己完結してよい
3. **設計の判断を仕分ける。** ゴールが明確なら、対象 repo に designer がいるかを [`~/.agents/skills/delegate/references/designer.md`](~/.agents/skills/delegate/references/designer.md) の「対象 repo の判定」で確認する。

    - designer がいない repo では、仕様の詳細 (UI の見た目や操作、最初にどこまで作るか、処理の共通化など) は自分で決める。
    - designer がいる repo では、画面に出るものの見た目や文言を owner 自身で決めず、設計と並行して `designer.md` の「designer への依頼」に従い designer に依頼する。それ以外の仕様詳細は自分で決める。画面に出るものの判定と画面を変える PR の委任可否は、同 reference の「画面に出るものの判定」「画面が変わる場合」に従う。画面の変更後の表示が artboard に描かれていない場合は、デザインが merge されるまでその PR を委任しない。

    自分で決めた仕様の理由は PR 本文の Design decisions に残す。人間の承認を待つと、そのぶん作業が止まり、読み直しのトークンも増えるため。次のどれかに当たる論点だけを、watch-web のカードでユーザーに出す。選んでもらう論点は `a agent proposal add` で出し、判断材料はカードの説明と pros / cons に収める。手で確かめてもらう論点は `a agent todo add` で出す。crit や HTML の資料は、最後の `repo.vibe` の項目を除き、ユーザーが見たいと言ったときだけ plz-explain-with-crit skill で作る。判断 1 つのために資料を読ませると、答えるまでの手間が増えるため。ユーザーの回答や approve を待って止まるときは `a agent status set wait "<repo.name> tq #<n> の <論点> への回答を待つ"` を設定する。PM はこの `agent_status` で判断待ちを知る
    - 権限やセキュリティの範囲を変える
    - お金や個人アカウントが絡む (有料サービスの契約、アカウントやトークンの扱い)
    - ユーザーが過去に下した決定を覆す
    - 消すと戻せない操作をする
    - ユーザーが手で確かめないと決まらない (実機での操作感など)
    - handoff やタスクに、ユーザーが決めると書いてある
    - 実装先リポジトリで `a config get repo.vibe` が `true` を返さない。この場合は今までどおり、設計全体と、手順 4 で PR 分割をする場合はその分割案を、crit で approve してもらってから実装に入る

4. **PR 分割と記録。** 実装先リポジトリの `repo.direct_commit` が `true` でないなら、split-into-prs skill で PR 分割を決め、handoff の「担当タスク」に記載した ID の「実装」チェックリストへ記録する。手順 3 でユーザーに出す論点が無ければ、分割は承認を待たずに記録する。読者向け資料が必要なら、track-in-tq skill の「何をどこに書くか」に従って tq page にまとめる。task description には書かない
   担当 task 内の作業を tq の子 task に分けない。分け方は track-in-tq skill の基準に従う
5. **実装が必要なら delegate skill で委任する。** 自分で実装しない。委任してよいのは原因が特定でき、手順 3 でユーザーに出した論点が決まってからである。1 委任 = 1 PR。PR 分割に従い、最初の 1 PR だけ委任して、残りは前の PR が merge されてから改めて委任する
    - 委任先の engine、model、reasoning effort は通常は選択中 profile の `delegate` type 設定を使う。ユーザーがいずれかを明示した場合だけ、対応する launcher flag で値を渡す。1 回の起動のために profile の全体選択を書き換えない
    - **delegate launcher に `--tq-task-id` で上記タスクの ID を必ず渡す。** 渡さないと委任先の PR がどのタスクにも載らない
    - PR 分割の実装チェックリストがある場合は、委任する PR に対応する葉項目 ID を delegate launcher の `--tq-checklist-item-id` に渡す。Batch 親の ID は使わない
6. **ユーザーが見ていない節目だけ引き継ぎ元 (PM セッション) に報告する。** 報告するのは、PR が merge されたとき、範囲が変わったとき、止まったとき、終わったとき。手順 3 で自分で決めた判断も、PR 本文に残るので報告しない。判断待ちになった、回答をもらった、crit を開き直した、approve された、のようにユーザーが watch-web やセッションの画面で見ている出来事は報告しない。PM がそれをユーザーに中継し、同じ通知が二重に届いてトークンと費用の無駄になるため。判断待ちは手順 3 の `agent_status` で PM に伝わる。`a agent peer parent | jq -r '.[0].session_id // empty'` で ID を取り、`a agent peer notify --message "<要約 + 成果物のパスや PR URL>" <session_id>` で送る。全文は貼らない

## 検証

- 検証はテストやローカル環境で行う。本番環境に検証用のデータを作らない。本番のデータはユーザーが実際に使っているもので、検証用のデータが混ざると一覧が汚れ、片付けもユーザーに残るため
- 完了条件は、本番で将来の日付が来るのを待たずに確かめられる形で書く。日付に依存する振る舞いはテストやローカル環境で時刻を進めて確かめ、本番で実際の日付が来るまで task の close を保留しない

## task の成果記録と close

- このセッションが担当 task の owner である。task を起票した PM は成果コメントや task close を代行しない
- owner は実装 delegate child の成果と track-in-tq skill の既存完了条件を確認し、条件を満たす場合に成果コメントを記録して task を close する。child の `agent_status=done`、終了ログ、削除記録、アーカイブ時刻や終了経路の判定を追加条件にしない。成果コメントには成果物 (PR または commit)、検証結果、残件の扱いを含める。実施中の残作業があれば task を close しない
- 所定の merge コマンドが実装 child を自動 close した場合は、owner はその後処理を繰り返さない。task の実際の状態が `completed` になった後も child session が残っていれば、owner は `a agent close --child <session_id>` で閉じる。task が pending の間は child close が拒否されるため、この順序を守る。close が拒否されたら track-in-tq skill の「session または worktree の close が拒否された場合」の節に従う
- owner はコメントへの参照、task の実際の状態、残作業・ユーザー確認待ちの有無、実装 delegate children の結果と必要な後処理を PM に報告する
- PM は報告と tq の実状態が `completed` であることを確認し、残作業やユーザー判断・確認待ちがなく、children の後処理が済み、owner session が `done` の場合だけ owner session を閉じる。条件を確認できなければ task と owner session を閉じない
- close のために完了条件・仮定・tq の親子構造・依存関係を変更しない。session close が拒否された場合は `--force` で回避せず、track-in-tq skill の「session または worktree の close が拒否された場合」の節に従う

## 全体の文脈

<プログラム全体の目標と、全体像・完了条件が書かれた場所 (起点タスクの page など)>

**起点タスク (tq #<起点タスク番号>) の完了条件・仮定は書き換えない。** 狭める必要が出たら、狭めることをユーザーに明示して合意を取る。**tq の親子構造や依存関係も勝手に変えない。**

<現状: どこまで終わっていて、何が残っているか>

このセッションは PM セッションから切り出された作業セッションで、他の残タスクも並行して別セッションに配られている。自分の担当タスク以外に手を出さない。
