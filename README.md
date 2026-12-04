# cl-skills

Common Lisp を使う AI エージェントが、ある仕事で得た手続きを別のセッションで再利用するためのプロジェクトです。手続きの用途や適用条件を、実装・仕様・検証結果・利用例とともに引き継げるようにします。 [概念設計書](docs/cl-skills-design.md)

コア機能は、版付きカタログへの保存、目的に合う候補の検索、公開関数の解決、検証・利用履歴の記録です。REPL からの利用例と独立セッションでの実証結果は、`docs/session-reuse.md` を参照してください。

## ロードとテスト

SBCL など、ASDF が使える Common Lisp でリポジトリのルートから実行します。

```lisp
(require :asdf)
(asdf:load-asd (truename "cl-skills.asd"))
(asdf:load-system "cl-skills")
```

テストには Rove が必要です。Quicklisp をロード済みの REPL では、続けて次を実行します。

```lisp
(ql:quickload "cl-skills/tests")
(asdf:test-system "cl-skills")
```

GitHub Actions でも、SBCL で同じ ASDF のテストを実行します。cl-mcp を使った開発手順は [AGENTS.md](AGENTS.md) を参照してください。
