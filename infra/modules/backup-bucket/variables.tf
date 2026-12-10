variable "name" {
  type = string
}

variable "expiration_days" {
  description = "Delete backup objects after this many days"
  type        = number
  default     = 7
}

variable "force_destroy" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
