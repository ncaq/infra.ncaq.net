output "dkim_record" {
  description = "DNS record that Resend requires for DKIM verification"
  value       = one(resend_domain.ncaq_net.dkim_records)
}

output "spf_mx_record" {
  description = "MX record that Resend requires for the Return-Path of SES"
  value       = resend_domain.ncaq_net.spf_mx_record
}
