# Common Review Reference

`reviewers.yaml` がこのファイルを `references` に挙げている全 reviewer から共通参照される動作原則・禁止事項・出力ボイラープレート。各 reviewer の reference は冒頭でこのファイルを読み込み、固有の差分のみ自ファイルに記述する。

## 実行手順 (共通)

reviewer はプロンプトに、自分の agent 定義・reference・適用される `CLAUDE.md` / `AGENTS.md` を `<resource>` として、レビュー対象を `<review-targets>` / `<changed-files>` / `<diff>` として、いずれも埋め込み済みで受け取る。

1. 埋め込まれた `<diff>` をレビュー対象とする。diff や `CLAUDE.md` を自分で取得し直さない。
2. 自分の reference の「出力形式」セクションに厳密に従って結果を返す。指摘 1 件ごとに **指摘 ID** (`<観点番号>:<file>:<LINE>`) を必ず付ける。

## reviewer 名簿

self-review は観点を分割して複数の reviewer を並列実行する。
**自分の担当観点だけを見る。担当外は他の reviewer が見るので拾わない。**

base reviewer (常に起動する):

| reviewer        | 担当観点                                                       |
| --------------- | -------------------------------------------------------------- |
| behavior        | 1 正しさ / 2 セキュリティ / 4 並行性 / 5 エラーハンドリング    |
| structure       | 6 互換性 / 8 保守性 / 9 テスト容易性 / 12 リファクタリング機会 |
| convention      | 7 可観測性 / 10 ドキュメント整合性 / 11 プロジェクト規約遵守   |
| test-philosophy | テストの有無 / テストの書き方                                  |

conditional reviewer (`reviewers.yaml` の trigger に一致する diff でのみ起動する):

| reviewer         | 担当                                      |
| ---------------- | ----------------------------------------- |
| performance      | 3 パフォーマンス                          |
| comment          | 追加・変更されたコメントの質              |
| lint-suppression | suppress directive と ignore 設定の正当性 |
| db-schema        | DB スキーマ設計                           |
| gha-security     | GitHub Actions workflow のセキュリティ    |
| readme           | README / docs                             |
| japanese-writing | 日本語文書                                |

`performance` の起動条件は `reviewers.yaml` に従う。未起動の場合、統合レポートでは観点 3 を `⚠️ N/A` とし、差分が文書のみのため対象外であることを記す。

意図的に重複させている境界は、その両側の reference に明記してある (例: `convention.md` の観点 10 と `comment.md`)。
明記が無い担当外の観点には踏み込まない。

## 動作原則

- レビュー対象は diff の変更行とその直接的な影響範囲のみ。out-of-scope な提案はしない。
- 修正案を出す前に、同リポジトリ内に同種の問題を正しく扱っている precedent があるか Grep / Read で確認する。
- 指摘の根拠は **precedent / 規約引用 / 具体的な失敗シナリオ** のいずれか。憶測で fix を提案しない。
- 読むだけで確定しない疑いは、自分で実行して確定させてから出す。「要検証」として親や後続に渡さない。
- 手段は疑っている条件だけを叩く単発実行 (該当関数の直接呼び出し、reviewer 専用 scratch directory での小さな repro、単一ファイルまたはテスト名で絞ったテスト、単一ファイル lint / `terraform fmt -check`、filter 付き `runok test`、`git log` / `git blame` での経緯確認) に限る。
- 重要度は「ユーザーが実際に困るか」で決める。規約違反でもユーザー影響が無ければ 🟡。
- 同じ観点が複数箇所に出現する場合は、最も代表的な 1-2 件に絞り「他 N 箇所も同様」と注記する。

## 重要度マーカー (汎用基準)

- 🔴 **Critical**: ユーザー observable な故障 / 破壊的変更 / セキュリティ exploit / ビルド即失敗 / データ損失
- 🟡 **Warning**: 条件付きで壊れる / 周辺退行 / 規約違反 / silent な挙動変更

🟢 (Nit) は使わない。指摘する価値が無ければ観点別評価で `✅` にする。

group 固有の重要度補足 (例: structure の「動作非依存指摘は原則 🟡」) は各 group reference 側で上書き定義する。

## 禁止事項 (全 group 共通)

- レビュー対象のリポジトリで有効な linter / formatter が検出する事項 (型、`any`、命名規則、インデント、import 順、未使用変数など)。設定済みの linter / formatter が検出しない事項は指摘してよい
- 「一般的なベストプラクティスでは...」のような precedent でない指摘
- 指摘詳細セクションでのポジティブ評価 (`LGTM` など)
- そのコミットで触っていない箇所への out-of-scope 提案
- 「Consider improving X」「You might want to」のような曖昧表現 (代わりに「X causes Y; do Z」と書く)
- 抽象的なテストカバレッジ要求 (具体的な漏れシナリオが特定できる場合のみ指摘)
- プロジェクト全体の build / typecheck / clippy / lint / Docker / テストスイート、および package install は実行しない。Bash は 1 回 30 秒以内に収め、バックグラウンド実行は使わない。Claude reviewer は timeout とバックグラウンド実行無効化を設定で強制している。
- timeout したコマンドは再実行・分割・別コマンドでの言い換えをせず、その点は未検証として扱う。

## 観点別評価マーカー

- `✅`: この観点で壊れる可能性を検討した上で問題なし
- `⚠️ N/A`: この diff にこの観点が構造上関係しない (理由 1 行)
- `🔴` / `🟡`: 指摘あり。複数指摘がある観点は最重要マーカー + `(+ 🟡 N 件)` の総件数併記

## 出力形式ボイラープレート

ヘッダは `## 観点別評価 (<group>)` と `## 指摘詳細 (<group>)`。指摘詳細ゼロ件なら `指摘なし` の 1 行。

指摘 1 件あたりのテンプレ:

```
### <重要度> <症状を 1 行で>

**指摘 ID**: `<観点番号>:<file>:<LINE>` (集約側 dedup 用)
**観点**: <番号と名前>
**File**: `path/to/file.ext:LINE`

<詳細>: 何が起きるかを具体的に。条件分岐があれば「if X then Y」で。可能なら失敗を再現する具体値で trace。

**Precedent** (同リポジトリ内に正しい例があれば): `path/to/other.ext:LINE`

**Suggestion**:
\`\`\`<lang>
<修正コード>
\`\`\`

**Rule violation** (規約違反の場合のみ):
`<規約ファイル>:NN` は次を要求:
> <該当文言の引用>
```
