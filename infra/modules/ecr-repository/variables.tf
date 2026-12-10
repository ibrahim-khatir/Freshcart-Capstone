variable "name" {
  description = "Repository name, e.g. freshcart/api"
  type        = string
}

variable "keep_last" {
  description = "How many images to keep before the lifecycle policy expires older ones"
  type        = number
  default     = 5
}

variable "immutable_tags" {
  description = "Prevent overwriting an existing tag (recommended for prod)"
  type        = bool
  default     = true
}

variable "force_delete" {
  description = "Allow deleting the repository even if it still contains images"
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
