# Terraform と GitHub provider の版、接続先。
# 認証は、手元の gh のログイン（管理者）を使う。鍵はどこにも書かない。使い方は docs/notes/terraform-github.md
# state は手元のこのフォルダに置き、Git には入れない（理由は docs/adr/infra-0027-terraform-github.md）

terraform {
  required_version = "~> 1.17.0"

  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.13.0"
    }
  }
}

provider "github" {
  owner = "OkochiDesu"
}

locals {
  repository = "kakehashi-backend"
}
