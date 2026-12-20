variable "environment" {
  type = string
}
variable "mode" {
  type    = string
  default = "off"
  validation {
    condition     = contains(["off", "baseline", "mesh"], var.mode)
    error_message = "Select off, baseline or mesh."
  }
}
variable "weights" {
  type    = object({ green = number, red = number, yellow = number })
  default = { green = 70, red = 20, yellow = 10 }
  validation {
    condition     = sum(values(var.weights)) == 100 && alltrue([for w in values(var.weights) : w >= 0 && floor(w) == w])
    error_message = "Weights must be nonnegative integers totaling 100."
  }
}
variable "pages" {
  type = object({ green = string, red = string, yellow = string })
}
variable "kiali" {
  type    = bool
  default = true
}
variable "monitor" {
  type    = bool
  default = false
}
