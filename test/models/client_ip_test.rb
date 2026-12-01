require "test_helper"

class ClientIpTest < ActiveSupport::TestCase
  def request(headers = {})
    env = Rack::MockRequest.env_for("https://forum.blitzentrapper.net/", "REMOTE_ADDR" => "10.0.0.1")
    headers.each { |name, value| env["HTTP_#{name.upcase.tr('-', '_')}"] = value }
    ActionDispatch::Request.new(env)
  end

  test "uses Railway's X-Real-IP when the request didn't come through Cloudflare" do
    assert_equal "203.0.113.7", ClientIp.for(request("X-Real-IP" => "203.0.113.7"))
  end

  test "uses CF-Connecting-IP when Cloudflare connected to Railway" do
    assert_equal "203.0.113.7",
      ClientIp.for(request("X-Real-IP" => "172.69.22.5", "CF-Connecting-IP" => "203.0.113.7"))
    assert_equal "2001:db8::1",
      ClientIp.for(request("X-Real-IP" => "2a06:98c1:3120::3", "CF-Connecting-IP" => "2001:db8::1"))
  end

  test "ignores a CF-Connecting-IP sent straight to Railway" do
    assert_equal "198.51.100.4",
      ClientIp.for(request("X-Real-IP" => "198.51.100.4", "CF-Connecting-IP" => "203.0.113.7"))
  end

  test "falls back to remote_ip without X-Real-IP" do
    assert_equal "10.0.0.1", ClientIp.for(request)
    assert_equal "10.0.0.1", ClientIp.for(request("CF-Connecting-IP" => "203.0.113.7"))
  end
end
