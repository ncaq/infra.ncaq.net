output "tunnel_seminar_credentials" {
  value = jsonencode({
    AccountTag   = cloudflare_account.ncaq.id
    TunnelSecret = cloudflare_zero_trust_tunnel_cloudflared.seminar.tunnel_secret
    TunnelID     = cloudflare_zero_trust_tunnel_cloudflared.seminar.id
    Endpoint     = ""
  })
  sensitive   = true
  description = "サーバ側にコピーするための認証情報"
}
