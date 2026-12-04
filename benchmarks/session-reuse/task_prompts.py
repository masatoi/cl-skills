"""Japanese task prompts recovered from the original benchmark runner."""

fields = {
    "answer": {"type":"array", "items":{"type":"string"}},
    "checks": {"type":"array", "items":{"type":"string"}},
    "terms": {"type":"array", "items":{"type":"string"}},
    "selected": {"type":"string"}, "rejected": {"type":"string"},
    "entry": {"type":"string"}, "adaptation": {"type":"string"},
}
SCHEMA = {"type": "object", "properties": fields, "required": list(fields),
          "additionalProperties": False}
PAIRS = [
    ("alpha", "beta", 7, 9, ["db","cache","site","admin"], ["fetch","index","notify"]),
    ("larch", "fir", 3, 8, ["base","lexer","parser","fmt"], ["raw","clean","publish"]),
    ("amber", "jade", 4, 6, ["common","api","web","worker"], ["ingest","sort","serve"]),
]

def task_prompts(pair, condition):
    a, b, v1, v2, nodes, jobs = PAIRS[pair - 1]
    active = condition == "catalog"
    work = "/work"
    catalog = "/work/catalog"
    handling = f"""作業ディレクトリ {work}。Common Lisp で実際に実行してください。
cl-mcp で最初に fs-set-project-root を設定できます。cl-spec と Alexandria など既存ライブラリ、
通常のソース保存と後からの再読込を利用できます。以前の作業のファイルはこのディレクトリにあります。
実際に確認した値を answer 配列、実行で確認したチェック名を checks に入れ、
使った検索語・採用・棄却・関数名・変換は対応するフィールドに記録してください。該当なしは空。
余計な調査を避け短い REPL 操作で完了してください。
"""
    catalog_code = f"""cl-skills は REPL にロード済みです。カタログは #P"{catalog}/"。
公開 API は cl-skills:register-skill (directory skill)、cl-skills:search-skills (directory terms)、
cl-skills:resolve-skill-function (skill、対象 ASDF は事前にロード)、skill-purpose、skill-examples、
skill-id、skill-system、skill-symbol。登録の make-skill には :id :revision :purpose :keywords
:inputs :output :preconditions :boundary-behavior :side-effects :examples :origin
:implementation-revision :system :package :symbol :checks が渡せます。
例は ((:name "sample" :input "表示" :output "表示"))。例チェック定義は ((:kind :example :name "sample"))。
"""
    register = """作った関数に目的、適用条件、実行入口、代表例を付けて登録してください。
example の成功は cl-skills:record-verification (directory id revision report) で保存できます。
report は (:run-id "run" :implementation-revision "登録の版" :environment-id "study"
:calls ((:tool "repl" :results ((:kind :example :name "sample" :outcome :passed))))) の形式です。
""" if active else ""
    common = handling + (catalog_code if active else "")
    return {
        "seed": common + (
            "Alexandria の HASH-TABLE-KEYS と HASH-TABLE-VALUES を目的、検索語、異なる結果が見える代表例付きでカタログに登録してください。両方の ID を answer に返してください。"
        ),
        "discover": common + ("カタログを使って候補を確認してください。\n" if active else "")
        + f'キー "{a}" と "{b}"、値 {v1} と {v2} が入ったハッシュ表で、登録された名前をすべて列挙してください。',
        "author": common + register + """training.asd には training/core、training/api、training/web、training/admin が定義されています。
core を変更したときの直接・間接の影響先を求める関数を作ってください。
引数は (依存する側 前提) の文字列ペアのリストと変更名。影響先は重複なし、起点を除外。
procedure.lisp に保存し、study-procedure をロードして実行できる公開関数にしてください。
training.asd からの答えを返し、同じグラフに core が web に依存する辺を追加しても停止し同じ答えであることを実行で確認してください。
それぞれの確認を checks に ordinary と cycle として記録してください。""",
        "reuse": common + (
            "カタログで目的から候補を探し、適用条件を確認して呼び出してください。\n" if active else ""
        ) + f'unseen.asd の unseen/{nodes[0]} の変更が波及するシステムを求めてください。対象は {", ".join("unseen/"+name for name in nodes)}。',
        "adapt": common + (
            "カタログで候補を探し、必要な変換をして呼び出してください。\n" if active else ""
        ) + f'ジョブ前提表で {jobs[0]} は前提なし、{jobs[1]} は {jobs[0]} が前提、{jobs[2]} は {jobs[0]} と {jobs[1]} が前提です。{jobs[0]} の遅延が波及する後続を求めてください。',
        "opposite": common
        + f'unseen.asd で unseen/{nodes[2]} の直接の依存先を求めてください。以前の影響先を求める手続きをこの依頼に使えるかも判断し、使えない場合は rejected に理由を入れてください。',
    }
