# Stands in for api.github.com: no test makes a real request.
module GithubStub
  # Answers each request with what the block returns for it, and answers the list of requests made.
  def stub_github(responder)
    requests = []
    http = Object.new
    http.define_singleton_method(:request) do |request|
      requests << request
      responder.respond_to?(:call) ? responder.call(request) : responder
    end

    original = Net::HTTP.method(:start)
    Net::HTTP.define_singleton_method(:start) { |_host, _port, **, &block| block.call(http) }
    begin
      yield
    ensure
      Net::HTTP.define_singleton_method(:start, original)
    end
    requests
  end

  def github_response(status, body: nil, headers: {})
    response = Net::HTTPResponse::CODE_TO_OBJ.fetch(status.to_s).new("1.1", status.to_s, "")
    headers.each { |name, value| response[name] = value }
    response.instance_variable_set(:@read, true)
    response.instance_variable_set(:@body, body.is_a?(Hash) ? body.to_json.b : body&.b)
    response
  end
end
