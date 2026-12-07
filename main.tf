module "cloudflare" {
  source                 = "./cloudflare"
  seminar_tailscale_ipv4 = module.tailscale.seminar_ipv4
  seminar_tailscale_ipv6 = module.tailscale.seminar_ipv6
  resend_dkim_record     = module.resend.dkim_record
  resend_spf_mx_record   = module.resend.spf_mx_record
}

module "tailscale" {
  source = "./tailscale"
}

module "mackerel" {
  source    = "./mackerel"
  slack_url = var.mackerel_slack_url
}

module "resend" {
  source = "./resend"
}
