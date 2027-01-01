terraform_binary = "terraform"

locals {
  repo_root = abspath("${get_parent_terragrunt_dir("root")}/..")
}

remote_state {
  backend = "local"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    path = "${local.repo_root}/.tfstate/${path_relative_to_include("root")}/terraform.tfstate"
  }
}
