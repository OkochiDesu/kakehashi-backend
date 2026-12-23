# GitHub Actions で使ってよい Action と、標準のトークンの権限。

resource "github_actions_repository_permissions" "this" {
  repository      = github_repository.this.name
  enabled         = true
  allowed_actions = "selected"
  # ラベルで指定している GitHub と Anthropic の Action が止まるので、コミット ID での指定は強制しない
  sha_pinning_required = false

  allowed_actions_config {
    github_owned_allowed = true
    verified_allowed     = false
    # ワークフローに書いたコミット ID と同じにする。片方だけを変えると、CI が動かなくなる
    patterns_allowed = [
      "anthropics/claude-code-action@*",
      "oven-sh/setup-bun@*",
      "crazy-max/ghaction-github-labeler@092cfbf23c7572d3b5d55be3d667ede3df412e52",
      "devcontainers/ci@513af61f4de4f75d37e4438f184ba4358f0fc1ca",
      "jdx/mise-action@ea69a564b0fc6275e517b0f8e00bb1c5cb3cbedd",
      "marocchino/sticky-pull-request-comment@c3e6139e1aa911ef0265c0fbefdcf036f68acdfe",
    ]
  }
}

resource "github_workflow_repository_permissions" "this" {
  repository                       = github_repository.this.name
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}
