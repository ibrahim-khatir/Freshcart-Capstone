terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }
  # Local state is fine for a laptop. In prod this is an S3 backend with locking
  # (see infra/prod/README.md). State files are git-ignored either way.
}

# The ONLY thing that makes this "local" is this provider block.
# The modules underneath are exactly what you would use against real AWS.
provider "aws" {
  region     = var.region
  access_key = "test" # dummy credentials: Floci ignores them. Never put real keys here.
  secret_key = "test"

  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    ecr = var.floci_endpoint
    s3  = var.floci_endpoint
    sts = var.floci_endpoint
    iam = var.floci_endpoint
  }

  # Tag everything, always. In real AWS this is how you find (and pay for) your stuff.
  default_tags {
    tags = {
      Project     = "freshcart"
      Environment = "local"
      ManagedBy   = "terraform"
    }
  }
}
