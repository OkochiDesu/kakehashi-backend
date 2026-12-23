# 変えたファイルの一覧（[{filename, status}]）から、人間が確かめるファイルの名前だけを出す。
# list-files-to-review.sh（PR の判定）と、daily-improve/create-issue.sh（毎日の改善で頼んでよい範囲の確認）が使う。
# 任せてよい範囲と理由は docs/workflows/pr-impact.md
.[] | select(
    ((.filename | test("^(docs/.+\\.md|README\\.md|SECURITY\\.md)$") and (test("^docs/(rules|adr)/|(^|/)CLAUDE\\.md$") | not))
      and (.status | IN("added", "modified")))
    or ((.filename | test("^src/test/.+\\.kt$")) and .status == "added")
    | not) | .filename
