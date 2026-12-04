# cl-skills 開発ガイド

最初に [概念設計書](docs/cl-skills-design.md) を読み、担当範囲とその変更で確認すべき振る舞いを把握する。

## 構成

- `cl-skills.asd` のコアシステムは ASDF の `package-inferred-system`。実装を追加するときは `src/` に置き、たとえば `src/registry.lisp` のパッケージは `cl-skills/src/registry` とする。依存は `:import-from` に記述する。
- `main.lisp` の `cl-skills/main` が公開 API の入口。`cl-skills` はそのニックネーム。公開するシンボルをここで再エクスポートする。
- Rove テストは対応する実装と同じ階層の `tests/` に置き、`cl-skills/tests` の `:components` に加える。将来 cl-spec で記述する契約やプロパティは `specs/` に置く。

## cl-mcp での開発

1. `fs-set-project-root` にこのチェックアウトの絶対パスを渡す。
2. `load-system` で `cl-skills` をロードする。既存の定義は `clgrep-search` や `lisp-read-file` で調べ、`repl-eval` で小さく試す。
3. Lisp の定義を変更するときは `lisp-edit-form` または `lisp-patch-form` でファイルに反映する。
4. `run-tests` に `{"system":"cl-skills/tests"}` を渡し、実行されたテストと結果を確認する。独立した REPL での実行は [README.md](README.md) の手順を使う。

Common Lisp の名前は小文字の lisp-case で書き、インデントは 2 スペースとする。パッケージは `:use` に `cl` を指定し、他のパッケージから使うシンボルは明示的にインポートする。公開する関数、マクロ、クラスには docstring を付ける。
