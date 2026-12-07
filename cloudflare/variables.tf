variable "seminar_tailscale_ipv4" {
  description = "Tailscale IPv4 address of the seminar device"
  type        = string
}

variable "seminar_tailscale_ipv6" {
  description = "Tailscale IPv6 address of the seminar device"
  type        = string
}

variable "resend_dkim_record" {
  description = "DNS record that Resend requires for DKIM verification"
  type = object({
    name  = string
    value = string
  })
}

variable "resend_spf_mx_record" {
  description = "MX record that Resend requires for the Return-Path of SES"
  type = object({
    name     = string
    value    = string
    priority = string
  })
}
