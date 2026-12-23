require "test_helper"

class CronMonitorTest < ActiveSupport::TestCase
  test "runs the job in production and off Railway" do
    [ "production", nil ].each do |environment|
      with_railway_environment(environment) do
        assert_equal "done", CronMonitor.new("bandsintown-sync").run { "done" }
      end
    end
  end

  test "skips the job in a PR preview environment" do
    ran = false

    with_railway_environment("blitzentrapper-pr-468") do
      result = CronMonitor.new("bandsintown-sync").run { ran = true }

      assert_equal "Skipped bandsintown-sync: the blitzentrapper-pr-468 environment isn't production", result
    end
    assert_not ran
  end

  private

  def with_railway_environment(name)
    old = ENV["RAILWAY_ENVIRONMENT_NAME"]
    name.nil? ? ENV.delete("RAILWAY_ENVIRONMENT_NAME") : ENV["RAILWAY_ENVIRONMENT_NAME"] = name
    yield
  ensure
    old.nil? ? ENV.delete("RAILWAY_ENVIRONMENT_NAME") : ENV["RAILWAY_ENVIRONMENT_NAME"] = old
  end
end
