variable "region" {
  type    = string
  default = "us-east-2"
}

variable "server_count" {
  type    = number
  default = 3
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "patch_group" {
  type    = string
  default = "lakeview-linux"
}

variable "maintenance_window_schedule" {
  description = "Sundays 3 AM Central."
  type        = string
  default     = "cron(0 3 ? * SUN *)"
}

variable "windows_instance_type" {
  type    = string
  default = "t3.medium"
}

variable "windows_patch_group" {
  type    = string
  default = "lakeview-windows"
}
