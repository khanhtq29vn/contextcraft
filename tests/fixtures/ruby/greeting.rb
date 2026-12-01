require_relative "message"

class Greeting
  def self.hello(name)
    Message.hello(name)
  end
end
