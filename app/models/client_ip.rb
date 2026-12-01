# frozen_string_literal: true

require "ipaddr"

# The visitor's real IP address. Railway's edge puts the address that
# connected to it in X-Real-IP. Once the domain is proxied through Cloudflare
# (orange cloud), that address is a Cloudflare server, and the visitor's own
# address arrives in CF-Connecting-IP instead. CF-Connecting-IP is only
# believed when the connection really came from Cloudflare, so a client that
# reaches Railway directly can't pick its own address by sending the header.
module ClientIp
  # https://www.cloudflare.com/ips/ (checked 2026-12-01)
  CLOUDFLARE_RANGES = %w[
    173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22
    141.101.64.0/18 108.162.192.0/18 190.93.240.0/20 188.114.96.0/20
    197.234.240.0/22 198.41.128.0/17 162.158.0.0/15 104.16.0.0/13
    104.24.0.0/14 172.64.0.0/13 131.0.72.0/22
    2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32
    2405:8100::/32 2a06:98c0::/29 2c0f:f248::/32
  ].map { |range| IPAddr.new(range) }.freeze

  def self.for(request)
    connecting = request.headers["X-Real-IP"].presence || request.remote_ip
    visitor = request.headers["CF-Connecting-IP"].presence
    visitor && cloudflare?(connecting) ? visitor : connecting
  end

  def self.cloudflare?(ip)
    address = IPAddr.new(ip.to_s)
    CLOUDFLARE_RANGES.any? { |range| range.family == address.family && range.include?(address) }
  rescue IPAddr::Error
    false
  end
end
