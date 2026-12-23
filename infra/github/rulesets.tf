# main の保護。自動マージの App が承認だけを飛ばせるように、2つに分ける（docs/adr/infra-0026-auto-merge.md）。

locals {
  # GitHub が決めている番号
  admin_role_id      = 5
  github_actions_app = 15368
  # GitHub App「kakehashi-merger」の App ID（秘密ではない）
  merger_app_id = 6361403
}

resource "github_repository_ruleset" "main_protection" {
  repository  = github_repository.this.name
  name        = "main の保護"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  # kakehashi-merger は入れない。入れると、CI が失敗していても自動でマージできてしまう
  bypass_actors {
    actor_type  = "RepositoryRole"
    actor_id    = local.admin_role_id
    bypass_mode = "pull_request"
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count   = 0
      required_review_thread_resolution = true
      allowed_merge_methods             = ["merge", "squash", "rebase"]
    }

    required_status_checks {
      required_check {
        context        = "check"
        integration_id = local.github_actions_app
      }
      required_check {
        context        = "human-tasks"
        integration_id = local.github_actions_app
      }
    }
  }
}

resource "github_repository_ruleset" "human_approval" {
  repository  = github_repository.this.name
  name        = "人間の承認"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  bypass_actors {
    actor_type  = "RepositoryRole"
    actor_id    = local.admin_role_id
    bypass_mode = "pull_request"
  }
  bypass_actors {
    actor_type  = "Integration"
    actor_id    = local.merger_app_id
    bypass_mode = "pull_request"
  }

  rules {
    pull_request {
      required_approving_review_count   = 1
      required_review_thread_resolution = false
      allowed_merge_methods             = ["merge", "squash", "rebase"]
    }
  }
}
