# 画像と動画の添付

Issue、PR、コメントには、ファイルだけを先に GitHub に上げ、返ってきた URL を下書きに書いて貼る。下書きは、いつもの手順 (`github-issue` / `create-pr` skill) でレビューに出して投稿する。

`gh issue` / `gh pr` の `--attach` は使わない。ユーザーのレビューを通さずに本文やコメントを書き換えるため。

## 手順

1. ファイルを開いて、見せてよい内容かを確認する。ユーザーのレビューより先に GitHub に上がる
2. 投稿先の repo を `<owner>/<repo>` に指定して上げる

    ```bash
    repo_id=$(gh api repos/<owner>/<repo> --jq .id)
    gh api -X POST "https://uploads.github.com/user-attachments/assets?name=<name>.png&content_type=image%2Fpng&repository_id=$repo_id" \
        -H 'Content-Type: application/octet-stream' \
        --input <path> --jq .url
    ```

3. 返ってきた URL を下書きに書く
    - 画像: `![<alt>](<URL>)`
    - 動画: URL だけを段落に単独で書く
4. 投稿後に、投稿先で画像と動画が表示されているかを確認する

## 条件

- 投稿先の repo への write 権限が必要。権限がないと 404 が返る
- 画像は PNG、JPEG、GIF、WebP、SVG で 10 MiB まで
- 動画は MP4、MOV、WebM で 100 MiB まで。アカウントの plan によっては上限がより小さい
- `name` の拡張子と `content_type` はファイルに合わせる。`content_type` は URL エンコードする (`image%2Fjpeg`、`image%2Fsvg%2Bxml`、`video%2Fquicktime` など)

## 失敗したとき

REST API のドキュメントにない endpoint で、`gh` の `--attach` が内部で使っている。呼び方が変わっていないかを `gh` の最新のソースで確認する。

- [要求の形と応答](https://github.com/cli/cli/blob/trunk/internal/attachments/client.go)
- [使える種類と上限](https://github.com/cli/cli/blob/trunk/internal/attachments/userasset.go)
