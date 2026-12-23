# 鍵の置き場所（Environment）。どれも main のワークフローからだけ使える。
# シークレットと変数の値はここに書かず、GitHub の画面で登録する（docs/notes/github-actions.md）。

locals {
  environments = toset([
    "ai-implement",
    "ai-publish",
    "ai-review",
    "auto-merge",
    "github-pages",
    "langfuse",
  ])
}

resource "github_repository_environment" "this" {
  for_each = local.environments

  repository  = github_repository.this.name
  environment = each.key

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }

  # 消すと、中の鍵も消える。鍵は読み出せないので、作り直しになる
  lifecycle {
    prevent_destroy = true
  }
}

resource "github_repository_environment_deployment_policy" "main" {
  for_each = local.environments

  repository     = github_repository.this.name
  environment    = github_repository_environment.this[each.key].environment
  branch_pattern = "main"
}
