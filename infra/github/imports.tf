# 今ある設定を state に取り込む指定。
# state をなくしても、plan と apply で作り直せるように、取り込んだ後も残す。取り込み済みなら何も起きない。
# 番号は GitHub が付けたもの。作り直して番号が変わったら、ここも直す。

import {
  to = github_repository.this
  id = local.repository
}

import {
  to = github_repository_vulnerability_alerts.this
  id = local.repository
}

import {
  to = github_repository_dependabot_security_updates.this
  id = local.repository
}

import {
  to = github_repository_pages.this
  id = local.repository
}

import {
  to = github_actions_repository_permissions.this
  id = local.repository
}

import {
  to = github_workflow_repository_permissions.this
  id = local.repository
}

import {
  for_each = local.environments
  to       = github_repository_environment.this[each.key]
  id       = "${local.repository}:${each.key}"
}

import {
  for_each = {
    ai-implement = 71667335
    ai-publish   = 71667336
    ai-review    = 71781805
    auto-merge   = 72293988
    github-pages = 72091533
    langfuse     = 72224444
  }
  to = github_repository_environment_deployment_policy.main[each.key]
  id = "${local.repository}:${each.key}:${each.value}"
}

import {
  to = github_repository_ruleset.main_protection
  id = "${local.repository}:29970993"
}

import {
  to = github_repository_ruleset.human_approval
  id = "${local.repository}:30320100"
}
