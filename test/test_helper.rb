ENV["RAILS_ENV"] ||= "test"
require File.expand_path("../../config/environment", __FILE__)
require "rails/test_help"

class ActiveSupport::TestCase
  # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
  fixtures :all

  # Add more helper methods to be used by all tests here...
end

class ActionDispatch::IntegrationTest
  # The controller payload of the request the block makes: what Lograge logs.
  def logged_payload
    payload = nil
    callback = ->(_name, _start, _finish, _id, data) { payload = data }
    ActiveSupport::Notifications.subscribed(callback, "process_action.action_controller") { yield }
    payload
  end
end
