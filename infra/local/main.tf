# One private registry per image.
module "ecr" {
  source   = "../modules/ecr-repository"
  for_each = toset(["freshcart/api", "freshcart/web"])

  name      = each.value
  keep_last = 5
  # Mutable tags locally so you can rebuild the same version while learning.
  # In prod: immutable, so "1.0.0" can never silently change underneath you.
  immutable_tags = false
  force_delete   = true
}

# Off-cluster backup storage (used in the optional exercise in docs/learning-path.md).
module "backups" {
  source          = "../modules/backup-bucket"
  name            = "freshcart-backups-local"
  expiration_days = 1
  force_destroy   = true
}
