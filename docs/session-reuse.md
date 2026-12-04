# セッションを越えたスキルの再利用

cl-skills 本体は Common Lisp と ASDF で動く。カタログの各更新は新しい世代のテキストファイルに保存する。書き込み側は `.pending` を閉じてから `.dat` に改名し、読み込み側は公開済みの世代を開く。実証では同じディレクトリへの書き込みを順に行う。用途、代表例、必須チェック、実装参照はスキル版に固定し、検証と利用の履歴は版に追記する。

## REPL で登録・検索・呼び出し

リポジトリのルートから Common Lisp を起動する。例では Quicklisp から Alexandria を利用する。

```lisp
(require :asdf)
(asdf:load-asd (truename "cl-skills.asd"))
(asdf:load-system "cl-skills")
(ql:quickload "alexandria")

(defparameter *catalog* #p"/tmp/my-cl-skills-catalog/")

(cl-skills:register-skill
 *catalog*
 (cl-skills:make-skill
  :id "hash-keys" :revision "1" :purpose "ハッシュ表に登録されたキーの一覧"
  :keywords '("表" "キー" "一覧")
  :inputs '("ハッシュ表") :output "キーのリスト"
  :preconditions '("ハッシュ表であること")
  :boundary-behavior "空の表では空リスト" :side-effects "表は変更されない"
  :examples '((:name "one-key" :input "alpha → 7" :output "alpha"))
  :origin "Quicklisp Alexandria"
  :implementation-revision "example-local-release"
  :system "alexandria" :package "ALEXANDRIA" :symbol "HASH-TABLE-KEYS"
  :checks '((:kind :example :name "one-key"))))

(let ((table (make-hash-table :test #'equal))
      (skill (first (cl-skills:search-skills *catalog* '("表" "一覧")))))
  (setf (gethash "alpha" table) 7)
  (assert (equal '("alpha") (funcall (cl-skills:resolve-skill-function skill) table))))
```

別 REPL ではシステムをロードし直し、同じディレクトリを検索する。候補の `skill-purpose`、`skill-preconditions`、`skill-examples` と `skill-checks` を参照できる。上の `example-local-release` は作例の版名である。実証のように固定ソースを確認する場合は、実際のリリースを記録し、`tests/support/demo-loader.lisp` の `make-demo-lock` と `load-demo-skill` を使う。後者は ASDF の実行計画にある依存システムもロックされていることを確かめ、関数、照合した実装版、環境 ID を返す。

## 検証履歴の記録

`record-verification` に渡すレポートの `run-id` は、同じ実装と環境で必須チェック一式を確認した単位である。各 `:calls` 要素はツール名・版、実行状態、個々の結果、`:selection` に実行対象のチェック名のリストを含む。中断前に観測した不合格も、対象チェック名と一致する場合は不合格として扱う。例チェックの成功を保存する最小例を示す。

```lisp
(cl-skills:record-verification
 *catalog* "hash-keys" "1"
 '(:run-id "example-1" :implementation-revision "example-local-release"
   :environment-id "example-repl"
   :calls ((:tool "repl" :tool-version "example" :selection ("one-key")
            :execution-status :completed
            :results ((:kind :example :name "one-key" :outcome :passed))))))

(cl-skills:verification-status *catalog* "hash-keys" "1" "example-repl")
;; => :VERIFIED
```

関数契約とプロパティは別々に実行し、両結果を同じ `:calls` に格納する。`tests/support/spec-evidence.lisp` の `cl-spec-call` は実証用の `cl-spec:result-data` 変換を提供する。対応する実装・環境の合格範囲は `list-verifications` で確認できる。採用や棄却、入力変換は `record-skill-use` に別途記録し、`list-skill-uses` で読む。

## 実証結果

- **先行対話試験**　新しいエージェントにキー `"alpha"`、`"beta"` と値 `7`、`9` の表を渡した。「名前を列挙」という依頼を `("表" "一覧" "キー")` で検索し、同じ入力で戻り値が異なる二候補の例を比較した。選んだ `hash-keys` 版 `"1"` は、固定した Alexandria の `HASH-TABLE-KEYS` を呼び、`("beta" "alpha")` を返した。
- **ASDF の影響先**　別のエージェントが `("依存関係" "影響" "波及" "ASDF")` で `affected-nodes` 版 `"1"` を見つけ、環境を照合後に `:verified` を取得した。未知の `.asd` を `(依存する側 前提)` の辺へ変換し、`held-out-demo/db` の影響先を `admin`、`cache`、`site` と確認した。
- **ジョブ表への適応**　同じエージェントは `("後続" "波及" "前提" "ジョブ")` で同じ版を選び、ハッシュ表から辺を作り、`ingest` の影響先として `("normalize" "serve")` を得た。
- **依存先を求める依頼**　`held-out-demo/site` の直接の依存先を求める場面では、影響先をたどる候補を棄却し、`asdf:system-depends-on` で `("held-out-demo/cache")` を得た。
- **観測した問題**　英語の言い換えだけでは候補が見つからなかった。上の対話では保存ロックと等しい値を再生成して環境 ID の差を解消した。ロックの読み戻しで文字列の表現型が変わっても同じ ID になるよう修正し、回帰試験を追加した。

`cl-skills/tests` の `fresh-session-reuses-unknown-asdf-input` は二つの別 Lisp プロセスで、実行した例の記録と、未知の `.asd` からの再利用を確認する。`cl-skills/example-specs` は cl-spec で別にロードする。固定ソースの実証では関数契約とプロパティがそれぞれ 100 試行通過し、Rove の例とともに同じ `run-id` へ保存した。構造化結果の往復テストには、実行時の公開 `cl-spec:result-data` から採取したフィールドを使う。
