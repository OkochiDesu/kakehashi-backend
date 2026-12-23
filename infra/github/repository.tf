# リポジトリの機能、マージの方法、脆弱性の検査と通知、Pages。

resource "github_repository" "this" {
  name         = local.repository
  visibility   = "public"
  homepage_url = "https://okochidesu.github.io/kakehashi-backend/"

  has_issues      = true
  has_wiki        = false
  has_projects    = false
  has_discussions = false

  allow_merge_commit     = true
  allow_squash_merge     = true
  allow_rebase_merge     = true
  allow_auto_merge       = false
  allow_update_branch    = false
  delete_branch_on_merge = true

  security_and_analysis {
    secret_scanning {
      status = "enabled"
    }
    secret_scanning_push_protection {
      status = "enabled"
    }
  }

  # 間違えて destroy しても、リポジトリを消さない
  lifecycle {
    prevent_destroy = true
  }
}

resource "github_repository_vulnerability_alerts" "this" {
  repository = github_repository.this.name
  enabled    = true
}

resource "github_repository_dependabot_security_updates" "this" {
  repository = github_repository.this.name
  enabled    = true
}

# 構成の地図（project-map.yml）の公開先
resource "github_repository_pages" "this" {
  repository = github_repository.this.name
  build_type = "workflow"
}
